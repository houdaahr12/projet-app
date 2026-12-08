import csv
import io
import json
import os
import statistics
from typing import Literal

import pandas as pd
from fastapi import APIRouter, Depends, HTTPException, Query
from fastapi.responses import StreamingResponse
from pydantic import BaseModel, Field
from sqlalchemy import text
from sqlalchemy.orm import Session

from database import get_db
from ml import features, model_service
from models import User
from security import get_current_admin, get_current_user

router = APIRouter(prefix="/alerts", tags=["Historique des alertes"])

HistoryFilter = Literal["non_consultees", "consultees", "sortie"]

# Historique "sortie" limité aux HISTORY_MAX dernières sorties avec alerte
# (simulation uniquement). Les autres alertes restent en base, simplement masquées.
HISTORY_MAX = int(os.getenv("SIM_HISTORY_MAX", "5"))

if HISTORY_MAX > 0:
    SORTIE_SQL = f"""p.statut = 'sorti' AND (
        p.source <> 'simulation' OR p.id IN (
            SELECT p2.id FROM patients p2
            WHERE p2.statut = 'sorti' AND p2.source = 'simulation'
              AND EXISTS (SELECT 1 FROM alerts a2 WHERE a2.patient_id = p2.id)
            ORDER BY p2.sorti_le DESC NULLS LAST, p2.id DESC
            LIMIT {HISTORY_MAX}
        )
    )"""
else:
    SORTIE_SQL = "p.statut = 'sorti'"

FILTER_SQL = {
    "non_consultees": "a.statut IN ('nouvelle','reactivee') AND p.statut = 'actif'",
    "consultees": "p.statut = 'actif' AND a.statut NOT IN ('nouvelle','reactivee')",
    "sortie": f"({SORTIE_SQL})",
}

MOTIFS_VRAIE = {"sepsis_confirme", "aggravation", "traite_a_temps"}
MOTIFS_FAUSSE = {"patient_stable", "autre_cause", "donnee_erronee"}

VITALS = [
    "hr", "sbp", "map", "dbp", "resp", "o2sat", "temp", "fio2", "etco2",
    "ph", "paco2", "sao2", "hco3", "baseexcess",
    "lactate", "creatinine", "bun", "glucose", "ast", "alkalinephos",
    "bilirubin_total", "bilirubin_direct", "calcium", "chloride",
    "magnesium", "phosphate", "potassium", "troponini", "fibrinogen",
    "wbc", "hgb", "hct", "platelets", "ptt",
]

# base de la variable -> (colonne, libellé, unité)
BASES = {
    "alkalinephos": ("alkalinephos", "Phosphatases alcalines", "U/L"),
    "ast": ("ast", "ASAT", "U/L"),
    "bilirubin_total": ("bilirubin_total", "Bilirubine totale", "mg/dL"),
    "bun": ("bun", "Urée (BUN)", "mg/dL"),
    "calcium": ("calcium", "Calcium", "mg/dL"),
    "creatinine": ("creatinine", "Créatinine", "mg/dL"),
    "dbp": ("dbp", "Pression diastolique", "mmHg"),
    "etco2": ("etco2", "EtCO2", "mmHg"),
    "fio2": ("fio2", "FiO2", "%"),
    "hco3": ("hco3", "Bicarbonates", "mmol/L"),
    "hr": ("hr", "Fréquence cardiaque", "bpm"),
    "lactate": ("lactate", "Lactate", "mmol/L"),
    "map": ("map", "Pression moyenne (PAM)", "mmHg"),
    "o2sat": ("o2sat", "SpO2", "%"),
    "paco2": ("paco2", "PaCO2", "mmHg"),
    "ph": ("ph", "pH", ""),
    "platelets": ("platelets", "Plaquettes", "G/L"),
    "ptt": ("ptt", "TCA (PTT)", "s"),
    "resp": ("resp", "Fréquence respiratoire", "/min"),
    "sbp": ("sbp", "Pression systolique", "mmHg"),
    "temp": ("temp", "Température", "°C"),
    "wbc": ("wbc", "Globules blancs", "G/L"),
}

# variables calculées sans mesure brute unique
SPECIAL = {
    "iculos": "Durée de séjour en réanimation",
    "hospadm_log": "Délai hôpital → réanimation",
    "unit": "Unité de soins",
    "shock_index": "Indice de choc (FC / PAS)",
    "sirs_count": "Nombre de critères SIRS",
    "sofa_rise24": "Hausse du score SOFA sur 24 h",
}

# suffixe -> (code, texte)
SUFFIXES = [
    ("_max_since_admission", "max_adm", "maximum depuis l'admission"),
    ("_min_since_admission", "min_adm", "minimum depuis l'admission"),
    ("_hours_since", "hours_since", "dernière mesure il y a"),
    ("_mean12", "mean12", "moyenne sur 12 h"),
    ("_mean24", "mean24", "moyenne sur 24 h"),
    ("_max6", "max6", "maximum sur 6 h"),
    ("_min6", "min6", "minimum sur 6 h"),
    ("_std6", "std6", "variabilité sur 6 h"),
    ("_trend", "trend", "tendance"),
    ("_change12", "change12", "variation sur 12 h"),
    ("_count", "count", "nombre de mesures"),
    ("_obs", "obs", "indicateur de mesure"),
]
WINDOWS = {"max6": 6, "min6": 6, "mean12": 12, "mean24": 24, "std6": 6}


def _access_sql(user: User) -> tuple[str, dict]:
    """Même règle que patients.py : simulation + patients assignés au médecin."""
    params = {"user_id": user.id}
    if user.role == "admin":
        return "", params
    return (
        """ AND (
            p.source = 'simulation'
            OR EXISTS (
                SELECT 1 FROM patient_soignants ps
                WHERE ps.patient_id = p.id AND ps.user_id = :user_id
            )
        )""",
        params,
    )


class AlertFeedback(BaseModel):
    est_vraie_alerte: bool
    commentaire: str | None = Field(default=None, max_length=500)
    motif: str | None = Field(default=None, max_length=40)


# ───────────────────────── Réactivation ─────────────────────────

def reactivate_alerts(db: Session, patient_id: int) -> int:
    """
    NOUVEAU : à appeler quand un patient 'sorti' revient dans le flux de test
    (passage de 'sorti' à 'actif'). Passe ses alertes à 'reactivee' et
    trace chaque changement dans alert_history.
    Retourne le nombre d'alertes réactivées.
    """
    try:
        result = db.execute(
            text("""
                WITH old AS (
                    SELECT id, statut FROM alerts
                    WHERE patient_id = :pid AND statut <> 'reactivee'
                ),
                upd AS (
                    UPDATE alerts a
                    SET statut = 'reactivee', vue_par = NULL, vue_le = NULL
                    FROM old
                    WHERE a.id = old.id
                    RETURNING a.id, old.statut AS ancien
                )
                INSERT INTO alert_history
                    (alert_id, user_id, ancien_statut, nouveau_statut, note)
                SELECT id, NULL, ancien, 'reactivee',
                       'Alerte réactivée : patient revenu en surveillance'
                FROM upd
            """),
            {"pid": patient_id},
        )
        db.commit()
        return result.rowcount
    except Exception:
        db.rollback()
        raise


# ───────────────────────── Historique ─────────────────────────

@router.get("/history")
def alert_history(
    filter: HistoryFilter = "non_consultees",
    limit: int = Query(default=100, ge=1, le=200),
    offset: int = Query(default=0, ge=0),
    db: Session = Depends(get_db),
    user: User = Depends(get_current_user),
):
    access_sql, params = _access_sql(user)
    where = f" WHERE {FILTER_SQL[filter]}{access_sql}"

    total = db.execute(
        text("SELECT COUNT(*) FROM alerts a JOIN patients p ON p.id = a.patient_id" + where),
        params,
    ).scalar_one()

    rows = db.execute(
        text("""
            SELECT a.id, a.patient_id, a.prediction_id, a.score, a.facteurs,
                   a.statut, a.creee_le, a.vue_par, a.vue_le,
                   a.prise_en_charge_par, a.prise_en_charge_le, a.note, a.cloturee_le,
                   a.est_vraie_alerte, a.commentaire_evaluation, a.evaluee_le, a.motif,
                   p.code_patient, p.lit, p.age, p.sexe, p.service,
                   p.statut AS patient_statut, p.sorti_le
            FROM alerts a
            JOIN patients p ON p.id = a.patient_id
        """ + where + """
            ORDER BY a.creee_le DESC, a.id DESC
            LIMIT :limit OFFSET :offset
        """),
        {**params, "limit": limit, "offset": offset},
    ).mappings().all()

    return {
        "items": [dict(r) for r in rows],
        "total": int(total),
        "limit": limit,
        "offset": offset,
        "has_more": offset + len(rows) < int(total),
    }


@router.get("/history/counts")
def alert_history_counts(
    db: Session = Depends(get_db),
    user: User = Depends(get_current_user),
):
    access_sql, params = _access_sql(user)
    row = db.execute(
        text("""
            SELECT
              COUNT(*) FILTER (WHERE p.statut = 'actif'
                 AND a.statut IN ('nouvelle','reactivee'))           AS non_consultees,
              COUNT(*) FILTER (WHERE p.statut = 'actif'
                 AND a.statut NOT IN ('nouvelle','reactivee'))       AS consultees
            FROM alerts a
            JOIN patients p ON p.id = a.patient_id
            WHERE TRUE
        """ + access_sql),
        params,
    ).mappings().one()

    sortie = db.execute(
        text(
            "SELECT COUNT(*) FROM alerts a JOIN patients p ON p.id = a.patient_id "
            f"WHERE ({SORTIE_SQL})" + access_sql
        ),
        params,
    ).scalar_one()

    return {**dict(row), "sortie": int(sortie)}


@router.post("/{alert_id}/consult")
def mark_consulted(
    alert_id: int,
    db: Session = Depends(get_db),
    user: User = Depends(get_current_user),
):
    """nouvelle/reactivee -> vue, avec trace dans alert_history."""
    access_sql, params = _access_sql(user)
    params["alert_id"] = alert_id

    try:
        result = db.execute(
            text("""
                WITH old AS (
                    SELECT a.id, a.statut AS ancien
                    FROM alerts a
                    JOIN patients p ON p.id = a.patient_id
                    WHERE a.id = :alert_id
                      AND a.statut IN ('nouvelle','reactivee')
            """ + access_sql + """
                    FOR UPDATE OF a
                ),
                upd AS (
                    UPDATE alerts a
                    SET statut = 'vue', vue_par = :user_id, vue_le = now()
                    FROM old
                    WHERE a.id = old.id
                    RETURNING a.id, old.ancien
                )
                INSERT INTO alert_history
                    (alert_id, user_id, ancien_statut, nouveau_statut, note)
                SELECT id, :user_id, ancien, 'vue', 'Alerte consultée par le médecin'
                FROM upd
            """),
            params,
        )
        db.commit()
        return {"updated": result.rowcount > 0}
    except Exception:
        db.rollback()
        raise


# TEMPORAIRE : pour tester la réactivation sans la simulation. À supprimer ensuite.
@router.post("/test/reactivate/{patient_id}")
def test_reactivate(
    patient_id: int,
    db: Session = Depends(get_db),
    admin: User = Depends(get_current_admin),
):
    db.execute(
        text("UPDATE patients SET statut = 'actif', sorti_le = NULL WHERE id = :p"),
        {"p": patient_id},
    )
    db.commit()
    return {"reactivees": reactivate_alerts(db, patient_id)}


# ───────────────────────── Évaluation (feedback) ─────────────────────────

def _snapshot_feedback(db: Session, alert_id: int, vraie: bool, motif: str | None):
    """Fige les features du retour. Ne doit jamais faire échouer l'évaluation."""
    try:
        a = db.execute(text("""
            SELECT a.patient_id, pr.model_version_id, m.heure_icu
            FROM alerts a
            JOIN predictions pr ON pr.id = a.prediction_id
            JOIN measurements m ON m.id = pr.measurement_id
            WHERE a.id = :id
        """), {"id": alert_id}).mappings().first()
        feats = _exact_values(db, a["patient_id"], a["heure_icu"], model_service.feature_names())
        db.execute(text("""
            INSERT INTO feedback_samples
              (alert_id, patient_id, heure_icu, model_version_id, label, motif, exclu, features)
            VALUES (:aid, :pid, :h, :mv, :lab, :motif, :exclu, CAST(:f AS JSONB))
            ON CONFLICT (alert_id) DO UPDATE SET
              label = EXCLUDED.label, motif = EXCLUDED.motif,
              exclu = EXCLUDED.exclu, features = EXCLUDED.features
        """), {"aid": alert_id, "pid": a["patient_id"], "h": a["heure_icu"],
               "mv": a["model_version_id"], "lab": int(vraie), "motif": motif,
               "exclu": motif == "donnee_erronee", "f": json.dumps(feats)})
        db.commit()
    except Exception as exc:
        db.rollback()
        print(f"[feedback] snapshot ignoré pour l'alerte {alert_id} : {exc}")


@router.post("/{alert_id}/feedback")
def evaluate_alert(
    alert_id: int,
    data: AlertFeedback,
    db: Session = Depends(get_db),
    user: User = Depends(get_current_user),
):
    """Le médecin indique si l'alerte d'un patient sorti était réelle."""
    access_sql, params = _access_sql(user)
    params["alert_id"] = alert_id
    row = db.execute(
        text("""
            SELECT p.statut
            FROM alerts a JOIN patients p ON p.id = a.patient_id
            WHERE a.id = :alert_id
        """ + access_sql),
        params,
    ).first()

    if row is None:
        raise HTTPException(404, "Alerte introuvable")
    if row.statut != "sorti":
        raise HTTPException(409, "L'évaluation est possible une fois le patient sorti")

    # Le motif doit correspondre à la décision, sinon on l'ignore.
    valides = MOTIFS_VRAIE if data.est_vraie_alerte else MOTIFS_FAUSSE
    motif = data.motif if data.motif in valides else None

    db.execute(
        text("""
            UPDATE alerts
            SET est_vraie_alerte = :vraie,
                commentaire_evaluation = :commentaire,
                motif = :motif,
                evaluee_par = :user_id,
                evaluee_le = now()
            WHERE id = :alert_id
        """),
        {
            "vraie": data.est_vraie_alerte,
            "commentaire": (data.commentaire or "").strip() or None,
            "motif": motif,
            "user_id": user.id,
            "alert_id": alert_id,
        },
    )
    db.commit()
    _snapshot_feedback(db, alert_id, data.est_vraie_alerte, motif)
    return {"message": "Évaluation enregistrée"}


@router.post("/feedback/backfill")
def backfill_feedback(db: Session = Depends(get_db), admin: User = Depends(get_current_admin)):
    rows = db.execute(text("""
        SELECT a.id, a.est_vraie_alerte, a.motif FROM alerts a
        WHERE a.est_vraie_alerte IS NOT NULL
          AND NOT EXISTS (SELECT 1 FROM feedback_samples f WHERE f.alert_id = a.id)
    """)).all()
    for r in rows:
        _snapshot_feedback(db, r.id, r.est_vraie_alerte, r.motif)
    return {"traitees": len(rows)}


# ───────────────────────── Contexte d'une alerte ─────────────────────────

def _fmt(v):
    if v is None:
        return None
    return round(v, 1) if abs(v) < 1000 else round(v)


def _exact_values(db: Session, patient_id: int, heure: int, names: list[str]) -> dict:
    """Valeurs exactes des features du modèle, via le pipeline de production."""
    rows = db.execute(
        text("""
            SELECT * FROM measurements
            WHERE patient_id = :pid AND heure_icu <= :h
            ORDER BY heure_icu
        """),
        {"pid": patient_id, "h": heure},
    ).mappings().all()
    patient = db.execute(
        text("SELECT age, sexe, unit1, unit2, hosp_adm_time FROM patients WHERE id = :pid"),
        {"pid": patient_id},
    ).mappings().first()
    if not rows or patient is None or not names:
        return {}
    df = features.features_last(list(rows), dict(patient), names)
    return {n: (None if pd.isna(v) else float(v)) for n, v in df.iloc[0].items()}


def _signal(name: str, impact, hist: list, h: int, exact=None) -> dict:
    low = name.lower()
    out = {"variable": name, "impact": float(impact or 0), "colonne": None,
           "libelle": name, "valeur": None, "unite": "", "resume": ""}

    if low in SPECIAL:
        out["libelle"] = SPECIAL[low]
        if low == "iculos":
            out["valeur"], out["unite"] = h, "h"
            out["resume"] = f"{h} h de séjour"
        elif exact is not None:
            out["valeur"] = _fmt(exact)
            out["resume"] = f"Valeur du modèle : {out['valeur']}"
        else:
            out["resume"] = "Variable calculée par le modèle"
        return out

    kind, kind_label, base = "value", "", low
    for suf, code, lab in SUFFIXES:
        if low.endswith(suf):
            base, kind, kind_label = low[: -len(suf)], code, lab
            break

    if base not in BASES:
        out["resume"] = "Variable calculée par le modèle"
        return out

    col, label, unit = BASES[base]
    out["colonne"], out["libelle"] = col, label
    pts = [(r["heure_icu"], float(r[col])) for r in hist if r[col] is not None]

    v = None
    if kind == "value":
        v = pts[0][1] if pts else None
    elif kind == "max_adm":
        v = max((x for _, x in pts), default=None)
    elif kind == "min_adm":
        v = min((x for _, x in pts), default=None)
    elif kind == "hours_since":
        v, unit = (h - pts[0][0] if pts else None), "h"
    elif kind == "count":
        v, unit = len(pts), ""
    elif kind in WINDOWS:
        sel = [x for t, x in pts if t > h - WINDOWS[kind]]
        if sel:
            if kind == "max6":
                v = max(sel)
            elif kind == "min6":
                v = min(sel)
            elif kind == "std6":
                v = statistics.pstdev(sel) if len(sel) > 1 else 0.0
            else:
                v = sum(sel) / len(sel)

    # Valeur exacte du pipeline du modèle, si disponible
    if exact is not None:
        v = exact

    if col == "fio2" and v is not None and kind not in ("hours_since", "count") and v <= 1.5:
        v *= 100

    v = _fmt(v)
    out["valeur"], out["unite"] = v, unit
    if v is None:
        out["resume"] = f"{kind_label.capitalize() or 'Valeur'} (calculé par le modèle)"
    elif kind == "value":
        out["resume"] = f"{v} {unit}".strip()
    else:
        out["resume"] = f"{kind_label.capitalize()} : {v} {unit}".strip()
    return out


@router.get("/{alert_id}/context")
def alert_context(
    alert_id: int,
    db: Session = Depends(get_db),
    user: User = Depends(get_current_user),
):
    """Mesure exacte du déclenchement, dernières valeurs connues et signaux du modèle."""
    access_sql, params = _access_sql(user)
    params["alert_id"] = alert_id
    row = db.execute(
        text("""
            SELECT a.patient_id, a.score, pr.niveau, pr.facteurs,
                   m.id AS measurement_id, m.heure_icu, m.mesure_le
            FROM alerts a
            JOIN patients p ON p.id = a.patient_id
            JOIN predictions pr ON pr.id = a.prediction_id
            JOIN measurements m ON m.id = pr.measurement_id
            WHERE a.id = :alert_id
        """ + access_sql),
        params,
    ).mappings().first()
    if row is None:
        raise HTTPException(404, "Alerte introuvable")

    cols = ", ".join(VITALS)
    history = [
        dict(r) for r in db.execute(
            text(f"""
                SELECT heure_icu, {cols}
                FROM measurements
                WHERE patient_id = :pid AND heure_icu <= :h
                ORDER BY heure_icu DESC
                LIMIT 500
            """),
            {"pid": row["patient_id"], "h": row["heure_icu"]},
        ).mappings().all()
    ]

    valeurs = {}
    for k in VITALS:
        for r in history:
            if r[k] is not None:
                valeurs[k] = {
                    "valeur": float(r[k]),
                    "heure_icu": r["heure_icu"],
                    "ancien": r["heure_icu"] != row["heure_icu"],
                }
                break

    facteurs = row["facteurs"] or []
    noms = [f.get("variable", "") for f in facteurs[:5] if isinstance(f, dict)]
    try:
        exact = _exact_values(db, row["patient_id"], row["heure_icu"], noms)
    except Exception as exc:  # on retombe sur le calcul approché
        print(f"[context] features exactes indisponibles : {exc}")
        exact = {}

    signaux = [
        _signal(f.get("variable", ""), f.get("impact"), history,
                row["heure_icu"], exact.get(f.get("variable", "")))
        for f in facteurs[:5] if isinstance(f, dict)
    ]

    return {
        "measurement_id": row["measurement_id"],
        "heure_icu": row["heure_icu"],
        "mesure_le": row["mesure_le"],
        "score": float(row["score"]),
        "niveau": row["niveau"],
        "facteurs": facteurs,
        "signaux": signaux,
        "valeurs": valeurs,
    }


# ───────────────────────── Export des retours (admin) ─────────────────────────

@router.get("/feedback/export")
def export_feedback(
    db: Session = Depends(get_db),
    admin: User = Depends(get_current_admin),
):
    """CSV des alertes évaluées : mesure du déclenchement + décision du médecin."""
    cols = ", ".join(f"m.{c}" for c in VITALS)
    rows = db.execute(
        text(f"""
            SELECT a.id AS alert_id, a.patient_id, a.prediction_id,
                   pr.model_version_id, pr.score, m.heure_icu,
                   a.est_vraie_alerte, a.motif, a.evaluee_par, a.evaluee_le,
                   {cols}
            FROM alerts a
            JOIN predictions pr ON pr.id = a.prediction_id
            JOIN measurements m ON m.id = pr.measurement_id
            WHERE a.est_vraie_alerte IS NOT NULL
            ORDER BY a.evaluee_le
        """)
    ).mappings().all()

    buf = io.StringIO()
    if rows:
        w = csv.DictWriter(buf, fieldnames=list(rows[0].keys()))
        w.writeheader()
        for r in rows:
            w.writerow(dict(r))
    buf.seek(0)
    return StreamingResponse(
        iter([buf.getvalue()]),
        media_type="text/csv",
        headers={"Content-Disposition": "attachment; filename=feedback_medecins.csv"},
    )


@router.get("/feedback/export-features")
def export_feedback_features(
    db: Session = Depends(get_db),
    admin: User = Depends(get_current_admin),
):
    """CSV prêt pour le réentraînement : features exactes du modèle + décision du médecin."""
    if not model_service.is_loaded():
        raise HTTPException(503, "Modèle non chargé")

    names = model_service.feature_names()

    alerts = db.execute(
        text("""
            SELECT a.id AS alert_id, a.patient_id, a.prediction_id,
                pr.model_version_id, pr.score AS score_stocke, m.heure_icu,
                a.est_vraie_alerte, a.motif, a.commentaire_evaluation,
                a.evaluee_par, a.evaluee_le
            FROM alerts a
            JOIN predictions pr ON pr.id = a.prediction_id
            JOIN measurements m ON m.id = pr.measurement_id
            WHERE a.est_vraie_alerte IS NOT NULL
            ORDER BY a.evaluee_le
        """)
    ).mappings().all()

    meta = [
        "alert_id", "patient_id", "prediction_id", "model_version_id",
        "score_stocke", "heure_icu", "est_vraie_alerte", "motif",
        "commentaire_evaluation", "evaluee_par", "evaluee_le",
    ]

    buf = io.StringIO()
    w = csv.DictWriter(buf, fieldnames=meta + names, extrasaction="ignore")
    w.writeheader()

    for a in alerts:
        try:
            feats = _exact_values(db, a["patient_id"], a["heure_icu"], names)
        except Exception as exc:
            print(f"[export] alerte {a['alert_id']} ignorée : {exc}")
            continue

        w.writerow({**dict(a), **feats})

    return StreamingResponse(
        iter([buf.getvalue()]),
        media_type="text/csv",
        headers={"Content-Disposition": "attachment; filename=feedback_features.csv"},
    )


# ───────────────────────── Historique des statuts d'une alerte ─────────────────────────

@router.get("/{alert_id}/history")
def get_alert_events(
    alert_id: int,
    db: Session = Depends(get_db),
    user: User = Depends(get_current_user),
):
    access_sql, params = _access_sql(user)
    params["alert_id"] = alert_id

    rows = db.execute(
        text("""
            SELECT h.id, h.alert_id, h.user_id, h.ancien_statut,
                   h.nouveau_statut, h.note, h.cree_le
            FROM alert_history h
            JOIN alerts a ON a.id = h.alert_id
            JOIN patients p ON p.id = a.patient_id
            WHERE h.alert_id = :alert_id
        """ + access_sql + """
            ORDER BY h.cree_le, h.id
        """),
        params,
    ).mappings().all()

    return {"alert_id": alert_id, "history": [dict(r) for r in rows]}