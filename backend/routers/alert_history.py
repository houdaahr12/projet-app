from typing import Literal

from fastapi import APIRouter, Depends, HTTPException, Query
from pydantic import BaseModel, Field
from sqlalchemy import text
from sqlalchemy.orm import Session

from database import get_db
from models import User
from security import get_current_user

router = APIRouter(prefix="/alerts", tags=["Historique des alertes"])

HistoryFilter = Literal["non_consultees", "consultees", "sortie"]

FILTER_SQL = {
    "non_consultees": "p.statut = 'actif' AND a.statut = 'nouvelle'",
    "consultees": "p.statut = 'actif' AND a.statut <> 'nouvelle'",
    "sortie": "p.statut = 'sorti'",
}

MOTIFS_VRAIE = {"sepsis_confirme", "aggravation", "traite_a_temps"}
MOTIFS_FAUSSE = {"patient_stable", "autre_cause", "donnee_erronee"}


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
              COUNT(*) FILTER (WHERE p.statut = 'actif' AND a.statut = 'nouvelle')  AS non_consultees,
              COUNT(*) FILTER (WHERE p.statut = 'actif' AND a.statut <> 'nouvelle') AS consultees,
              COUNT(*) FILTER (WHERE p.statut = 'sorti')                            AS sortie
            FROM alerts a
            JOIN patients p ON p.id = a.patient_id
            WHERE TRUE
        """ + access_sql),
        params,
    ).mappings().one()
    return dict(row)


@router.post("/{alert_id}/consult")
def mark_consulted(
    alert_id: int,
    db: Session = Depends(get_db),
    user: User = Depends(get_current_user),
):
    """nouvelle -> vue. Sans effet si l'alerte a déjà été consultée."""
    access_sql, params = _access_sql(user)
    params["alert_id"] = alert_id
    result = db.execute(
        text("""
            UPDATE alerts AS a
            SET statut = 'vue', vue_par = :user_id, vue_le = now()
            FROM patients p
            WHERE p.id = a.patient_id
              AND a.id = :alert_id
              AND a.statut = 'nouvelle'
        """ + access_sql),
        params,
    )
    db.commit()
    return {"updated": result.rowcount > 0}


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
    return {"message": "Évaluation enregistrée"}
VITALS = ["hr", "map", "sbp", "temp", "resp", "o2sat", "fio2",
          "lactate", "creatinine", "platelets", "wbc"]


@router.get("/{alert_id}/context")
def alert_context(
    alert_id: int,
    db: Session = Depends(get_db),
    user: User = Depends(get_current_user),
):
    """Mesure exacte du déclenchement + dernière valeur connue de chaque constante."""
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
    history = db.execute(
        text(f"""
            SELECT heure_icu, {cols}
            FROM measurements
            WHERE patient_id = :pid AND heure_icu <= :h
            ORDER BY heure_icu DESC
            LIMIT 200
        """),
        {"pid": row["patient_id"], "h": row["heure_icu"]},
    ).mappings().all()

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

    return {
        "measurement_id": row["measurement_id"],
        "heure_icu": row["heure_icu"],
        "mesure_le": row["mesure_le"],
        "score": float(row["score"]),
        "niveau": row["niveau"],
        "facteurs": row["facteurs"] or [],
        "valeurs": valeurs,
    }    