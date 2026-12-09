import 'dart:async'; // ◀ pour le Timer

import 'package:flutter/material.dart';

import 'package:mobile/core/services/api_service.dart';
import 'package:mobile/core/theme/colors.dart';
import 'package:mobile/medecin/widgets/sepsis_bottom_nav.dart';
import 'package:mobile/models/patient_alert.dart';

// ═════════════ HISTORIQUE DES ALERTES ═════════════

class AlertHistoryPage extends StatefulWidget {
  const AlertHistoryPage({super.key});
  @override
  State<AlertHistoryPage> createState() => _AlertHistoryPageState();
}

class _AlertHistoryPageState extends State<AlertHistoryPage> {
  static const _refreshEvery = Duration(seconds: 5); // ◀

  static const _labels = {
    'non_consultees': 'Non consultés',
    'consultees': 'Consultés',
    'sortie': 'Sortie',
  };
  String _filter = 'non_consultees';
  List<Map<String, dynamic>> _items = [];
  Map<String, int> _counts = {};
  bool _loading = true;
  String? _error;

  Timer? _timer; // ◀
  bool _busy = false; // ◀ évite deux chargements simultanés
  bool _dialogOpen = false; // ◀ pas de rafraîchissement pendant l'évaluation

  @override
  void initState() {
    super.initState();
    _load();
    _timer = Timer.periodic(_refreshEvery, (_) {
      // ◀
      if (mounted &&
          !_dialogOpen &&
          (ModalRoute.of(context)?.isCurrent ?? true)) {
        _load(silent: true);
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel(); // ◀
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    if (_busy && silent) return; // ◀
    _busy = true; // ◀
    final requested = _filter;
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final items = await ApiService.getAlertHistory(requested);
      final counts = await ApiService.getAlertHistoryCounts();
      if (!mounted || requested != _filter) return;
      setState(() {
        _items = items;
        _counts = counts;
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted || requested != _filter) return;
      if (silent)
        return; // ◀ une erreur de rafraîchissement auto garde la liste
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    } finally {
      _busy = false; // ◀
    }
  }

  void _snack(String m) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  Future<void> _open(Map<String, dynamic> row) async {
    if (_filter == 'sortie') {
      _dialogOpen = true; // ◀
      final saved = await showDialog<bool>(
        // ◀ fenêtre centrée au lieu du bottom sheet
        context: context,
        builder: (_) => _EvaluationSheet(row: row),
      );
      _dialogOpen = false; // ◀
      if (saved == true && mounted) {
        _snack('Évaluation enregistrée');
      }
      if (mounted) _load(silent: true);
      return;
    }
    try {
      var data = row;
      if (_filter == 'non_consultees') {
        await ApiService.markAlertConsulted((row['id'] as num).toInt());
        data = {...row, 'statut': 'vue'};
      }
      final patient = await ApiService.getPatient(
        (row['patient_id'] as num).toInt(),
      );
      if (!mounted) return;
      await Navigator.pushNamed(
        context,
        '/alert-details',
        arguments: PatientAlert.fromJson(data, patient),
      );
    } catch (e) {
      if (mounted) _snack(e.toString());
    }
    if (mounted) _load(silent: true);
  }

  String _date(Map<String, dynamic> row) {
    final key = _filter == 'sortie' ? 'sorti_le' : 'creee_le';
    final d = DateTime.tryParse(row[key]?.toString() ?? '')?.toLocal();
    if (d == null) return 'date indisponible';
    String t(int n) => n.toString().padLeft(2, '0');
    return '${_filter == 'sortie' ? 'sorti le ' : ''}${t(d.day)}/${t(d.month)} ${t(d.hour)}:${t(d.minute)}';
  }

  // ◀ affiche le statut "Réactivée" à côté de la date
  String _statusSuffix(Map<String, dynamic> row) =>
      row['statut']?.toString() == 'reactivee' ? ' · Réactivée' : '';

  Widget _badge(Map<String, dynamic> row) {
    String label;
    Color fg;
    Color bg;
    if (_filter == 'sortie') {
      final real = row['est_vraie_alerte'];
      if (real == null) {
        label = 'À évaluer';
        fg = SepsisColors.forLevel('surveillance');
        bg = SepsisColors.softForLevel('surveillance');
      } else if (real == true) {
        label = 'Vraie alerte';
        fg = SepsisColors.high;
        bg = SepsisColors.highSoft;
      } else {
        label = 'Fausse alerte';
        fg = SepsisColors.low;
        bg = SepsisColors.lowSoft;
      }
    } else {
      // ◀ le badge suit le statut réel de l'alerte
      final st = row['statut']?.toString();
      if (st == 'reactivee') {
        label = 'Réactivée';
        fg = SepsisColors.forLevel('surveillance');
        bg = SepsisColors.softForLevel('surveillance');
      } else if (st == 'nouvelle') {
        label = 'Nouvelle';
        fg = SepsisColors.high;
        bg = SepsisColors.highSoft;
      } else {
        label = 'Consultée';
        fg = SepsisColors.low;
        bg = SepsisColors.lowSoft;
      }
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(color: fg, fontSize: 10, fontWeight: FontWeight.w800),
      ),
    );
  }

  Widget _card(Map<String, dynamic> row) {
    final score = (((row['score'] as num?) ?? 0) * 100).round();
    final sex = row['sexe'] == 'F'
        ? 'Femme'
        : (row['sexe'] == 'M' ? 'Homme' : '—');
    final age = (row['age'] as num?)?.round();
    final isFalseAlert =
        _filter == 'sortie' && row['est_vraie_alerte'] == false;
    final iconColor = isFalseAlert ? SepsisColors.low : SepsisColors.high;
    final iconBackground = isFalseAlert
        ? SepsisColors.lowSoft
        : SepsisColors.highSoft;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => _open(row),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: SepsisColors.surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: SepsisColors.border),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: iconBackground,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  isFalseAlert
                      ? Icons.check_circle_outline_rounded
                      : Icons.warning_amber_rounded,
                  color: iconColor,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Lit ${row['lit'] ?? '—'}',
                      style: const TextStyle(
                        color: SepsisColors.navy,
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      '${row['code_patient']} · ${age ?? '—'} ans · $sex',
                      style: const TextStyle(
                        color: SepsisColors.muted,
                        fontSize: 10,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Score $score% · ${_date(row)}${_statusSuffix(row)}', // ◀
                      style: const TextStyle(
                        color: SepsisColors.navy,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              _badge(row),
            ],
          ),
        ),
      ),
    );
  }

  Widget _body() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: SepsisColors.surface,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: SepsisColors.border),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.cloud_off_outlined,
                  color: SepsisColors.high,
                  size: 28,
                ),
                const SizedBox(height: 10),
                Text(
                  _error!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: SepsisColors.high,
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: () => _load(),
                  child: const Text('Réessayer'),
                ),
              ],
            ),
          ),
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: () => _load(silent: true),
      child: _items.isEmpty
          ? ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: const [
                SizedBox(height: 50),
                Center(
                  child: Padding(
                    padding: EdgeInsets.all(20),
                    child: Column(
                      children: [
                        CircleAvatar(
                          radius: 28,
                          backgroundColor: SepsisColors.blueLight,
                          child: Icon(
                            Icons.notifications_none_rounded,
                            color: SepsisColors.teal,
                            size: 28,
                          ),
                        ),
                        SizedBox(height: 12),
                        Text(
                          'Aucune alerte dans cette catégorie.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: SepsisColors.muted,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            )
          : ListView.builder(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              itemCount: _items.length,
              itemBuilder: (_, i) => _card(_items[i]),
            ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: SepsisColors.canvas,
    bottomNavigationBar: const SepsisCareBottomNav(currentIndex: 1),
    appBar: AppBar(
      automaticallyImplyLeading: false,
      title: const Text(
        'Historique des alertes',
        style: TextStyle(fontWeight: FontWeight.w800),
      ),
    ),
    body: Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _labels.entries.map((e) {
              final c = _counts[e.key];
              final sel = _filter == e.key;
              return ChoiceChip(
                label: Text(c == null ? e.value : '${e.value} ($c)'),
                selected: sel,
                selectedColor: SepsisColors.teal,
                backgroundColor: SepsisColors.surface,
                side: BorderSide(
                  color: sel ? SepsisColors.teal : SepsisColors.border,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                ),
                showCheckmark: false,
                labelStyle: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: sel ? Colors.white : SepsisColors.navy,
                ),
                onSelected: (_) {
                  if (sel) return;
                  setState(() => _filter = e.key);
                  _load();
                },
              );
            }).toList(),
          ),
        ),
        Expanded(child: _body()),
      ],
    ),
  );
}

// ═════════════ FENÊTRE D'ÉVALUATION ═════════════

class _EvaluationSheet extends StatefulWidget {
  const _EvaluationSheet({required this.row});
  final Map<String, dynamic> row;
  @override
  State<_EvaluationSheet> createState() => _EvaluationSheetState();
}

class _EvaluationSheetState extends State<_EvaluationSheet> {
  static const _motifsVraie = {
    'sepsis_confirme': 'Sepsis confirmé',
    'aggravation': 'Aggravation sans sepsis',
    'traite_a_temps': 'Traité à temps',
  };
  static const _motifsFausse = {
    'patient_stable': 'Patient stable',
    'autre_cause': 'Autre cause',
    'donnee_erronee': 'Donnée erronée',
  };
  static const _statusLabels = <String, String>{
    'nouvelle': 'Nouvelle',
    'vue': 'Consultée',
    'prise_en_charge': 'Prise en charge',
    'cloturee': 'Clôturée',
    'reactivee': 'Réactivée',
  };

  // cartes principales : clé, libellé, unité
  static const _keyVitals = [
    ['hr', 'Fréquence cardiaque', 'bpm'],
    ['map', 'PAM', 'mmHg'],
    ['sbp', 'PAS', 'mmHg'],
    ['resp', 'Fréq. respiratoire', '/min'],
    ['o2sat', 'SpO2', '%'],
    ['temp', 'Température', '°C'],
    ['lactate', 'Lactate', 'mmol/L'],
    ['fio2', 'FiO2', '%'],
  ];

  static const _groups = <String, List<List<String>>>{
    'Constantes vitales': [
      ['hr', 'Fréquence cardiaque', 'bpm'],
      ['sbp', 'Pression systolique', 'mmHg'],
      ['map', 'Pression moyenne (PAM)', 'mmHg'],
      ['dbp', 'Pression diastolique', 'mmHg'],
      ['resp', 'Fréquence respiratoire', '/min'],
      ['o2sat', 'Saturation SpO2', '%'],
      ['temp', 'Température', '°C'],
      ['fio2', 'FiO2', '%'],
      ['etco2', 'EtCO2', 'mmHg'],
    ],
    'Gaz du sang': [
      ['ph', 'pH', ''],
      ['paco2', 'PaCO2', 'mmHg'],
      ['sao2', 'SaO2', '%'],
      ['hco3', 'Bicarbonates', 'mmol/L'],
      ['baseexcess', 'Excès de base', 'mmol/L'],
    ],
    'Biologie': [
      ['lactate', 'Lactate', 'mmol/L'],
      ['creatinine', 'Créatinine', 'mg/dL'],
      ['bun', 'Urée (BUN)', 'mg/dL'],
      ['glucose', 'Glycémie', 'mg/dL'],
      ['ast', 'ASAT', 'U/L'],
      ['alkalinephos', 'Phosphatases alcalines', 'U/L'],
      ['bilirubin_total', 'Bilirubine totale', 'mg/dL'],
      ['bilirubin_direct', 'Bilirubine directe', 'mg/dL'],
      ['calcium', 'Calcium', 'mg/dL'],
      ['chloride', 'Chlore', 'mmol/L'],
      ['magnesium', 'Magnésium', 'mg/dL'],
      ['phosphate', 'Phosphate', 'mg/dL'],
      ['potassium', 'Potassium', 'mmol/L'],
      ['troponini', 'Troponine I', 'ng/mL'],
      ['fibrinogen', 'Fibrinogène', 'mg/dL'],
    ],
    'Hématologie': [
      ['wbc', 'Globules blancs', 'G/L'],
      ['hgb', 'Hémoglobine', 'g/dL'],
      ['hct', 'Hématocrite', '%'],
      ['platelets', 'Plaquettes', 'G/L'],
      ['ptt', 'TCA (PTT)', 's'],
    ],
  };

  late final _note = TextEditingController(
    text: widget.row['commentaire_evaluation']?.toString() ?? '',
  );
  String? _motif;
  Map<String, dynamic>? _ctx;
  bool _loading = true;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _motif = widget.row['motif']?.toString();
    _loadContext();
  }

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _loadContext() async {
    try {
      final ctx = await ApiService.getAlertContext(
        (widget.row['id'] as num).toInt(),
      );
      if (!mounted) return;
      setState(() => _ctx = ctx);
    } catch (_) {
      // les mesures sont un plus : l'évaluation reste possible
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  // ───────── helpers ─────────

  Map<String, dynamic>? _val(String key) {
    final vals = _ctx?['valeurs'];
    if (vals is Map && vals[key] is Map) {
      return Map<String, dynamic>.from(vals[key] as Map);
    }
    return null;
  }

  List<Map<String, dynamic>> get _signals {
    final s = _ctx?['signaux'];
    if (s is! List) return const [];
    return s.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
  }

  int get _availableCount {
    final vals = _ctx?['valeurs'];
    return vals is Map ? vals.length : 0;
  }

  String _unit(String key) {
    if (key == 'fio2') return '%';
    for (final g in _groups.values) {
      for (final d in g) {
        if (d[0] == key) return d[2];
      }
    }
    return '';
  }

  String _fmtValue(String key, dynamic v) {
    if (v is! num) return v.toString();
    var n = v.toDouble();
    if (key == 'fio2' && n <= 1.5) n = n * 100; // 0.4 -> 40 %
    if (n == n.roundToDouble()) return '${n.toInt()}';
    return n.toStringAsFixed(1);
  }

  String _dt(dynamic iso) {
    final d = DateTime.tryParse(iso?.toString() ?? '')?.toLocal();
    if (d == null) return '—';
    String t(int n) => n.toString().padLeft(2, '0');
    return '${t(d.day)}/${t(d.month)} ${t(d.hour)}:${t(d.minute)}';
  }

  /// Rend lisibles les signaux de type "dernière mesure il y a X h".
  String _signalText(Map<String, dynamic> s) {
    final name = (s['variable'] ?? '').toString().toLowerCase();
    final col = s['colonne']?.toString();
    if (name.endsWith('_hours_since') && col != null) {
      final cur = _val(col);
      final age = s['valeur'];
      if (cur != null && age is num && age < 0.5) {
        return 'mesuré à l’heure de l’alerte : '
                '${_fmtValue(col, cur['valeur'])} ${_unit(col)}'
            .trim();
      }
    }
    return s['resume']?.toString() ?? '';
  }

  Future<void> _openPatient() async {
    final nav = Navigator.of(context);
    try {
      final p = await ApiService.getPatient(
        (widget.row['patient_id'] as num).toInt(),
      );
      nav.pushNamed('/patient-details', arguments: p);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  Future<void> _save(bool real) async {
    final valid = real ? _motifsVraie : _motifsFausse;
    final motif = valid.containsKey(_motif) ? _motif : null;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ApiService.sendAlertFeedback(
        (widget.row['id'] as num).toInt(),
        isReal: real,
        note: _note.text.trim().isEmpty ? null : _note.text.trim(),
        motif: motif,
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = e.toString();
        });
      }
    }
  }

  // ───────── briques d'interface ─────────

  Widget _pill(String text) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: .16),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Text(
      text,
      style: const TextStyle(
        color: Colors.white,
        fontSize: 11,
        fontWeight: FontWeight.w700,
      ),
    ),
  );

  Widget _section(String title, IconData icon, Widget child) => Container(
    margin: const EdgeInsets.only(bottom: 14),
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: SepsisColors.surface,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: SepsisColors.border),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 18, color: SepsisColors.teal),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  color: SepsisColors.navy,
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        child,
      ],
    ),
  );

  Widget _kv(String k, String v) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 130,
          child: Text(
            k,
            style: const TextStyle(color: SepsisColors.muted, fontSize: 11),
          ),
        ),
        Expanded(
          child: Text(
            v,
            style: const TextStyle(
              color: SepsisColors.navy,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    ),
  );

  // ───────── en-tête ─────────

  Widget _header() {
    final r = widget.row;
    final score = (((r['score'] as num?) ?? 0) * 100).round();
    final age = (r['age'] as num?)?.round();
    final sex = r['sexe'] == 'F' ? 'Femme' : (r['sexe'] == 'M' ? 'Homme' : '—');
    final service = (r['service'] ?? '').toString();
    return Container(
      padding: const EdgeInsets.fromLTRB(24, 18, 10, 16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [SepsisColors.navy, SepsisColors.tealDark],
        ),
        border: Border(
          bottom: BorderSide(color: SepsisColors.teal.withValues(alpha: .35)),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Lit ${r['lit'] ?? '—'} · ${r['code_patient']}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${age ?? '—'} ans · $sex${service.isEmpty ? '' : ' · $service'}',
                  style: const TextStyle(
                    color: SepsisColors.mint,
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    _pill('Alerte à $score %'),
                    if (_ctx != null) _pill('Mesure à H${_ctx?['heure_icu']}'),
                    _pill('Sorti le ${_dt(r['sorti_le'])}'),
                  ],
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: () => Navigator.pop(context),
            icon: const Icon(Icons.close_rounded, color: Colors.white),
          ),
        ],
      ),
    );
  }

  // ───────── 1. mesures à l'alerte ─────────

  Widget _vitalCard(List<String> d, double width) {
    final v = _val(d[0]);
    final old = v != null && v['ancien'] == true;
    final bg = v == null
        ? SepsisColors.canvas
        : (old ? SepsisColors.blueLight : SepsisColors.teal);
    final fg = v == null || old ? SepsisColors.navy : Colors.white;
    final secondary = v == null || old
        ? SepsisColors.muted
        : Colors.white.withValues(alpha: .8);
    return Container(
      width: width,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  d[1],
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: secondary,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (old)
                Text(
                  'H${v['heure_icu']}',
                  style: const TextStyle(
                    color: SepsisColors.muted,
                    fontSize: 9,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Flexible(
                child: Text(
                  v == null ? '—' : _fmtValue(d[0], v['valeur']),
                  style: TextStyle(
                    color: fg,
                    fontSize: 22,
                    height: 1,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              Text(
                v == null ? '' : d[2],
                style: TextStyle(color: secondary, fontSize: 10),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _measuresSection() => _section(
    '1. Mesures au moment de l’alerte',
    Icons.monitor_heart_rounded,
    _loading
        ? const LinearProgressIndicator(minHeight: 2, color: SepsisColors.teal)
        : _ctx == null
        ? const Text(
            'Mesures indisponibles pour cette alerte.',
            style: TextStyle(color: SepsisColors.muted, fontSize: 11),
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Mesure à H${_ctx?['heure_icu']} · cartes claires = dernière valeur connue (avec son heure)',
                style: const TextStyle(color: SepsisColors.muted, fontSize: 10),
              ),
              const SizedBox(height: 10),
              LayoutBuilder(
                builder: (context, box) {
                  final cols = box.maxWidth >= 520
                      ? 4
                      : (box.maxWidth >= 340 ? 3 : 2);
                  const gap = 8.0;
                  final w = (box.maxWidth - gap * (cols - 1)) / cols;
                  return Wrap(
                    spacing: gap,
                    runSpacing: gap,
                    children: [for (final d in _keyVitals) _vitalCard(d, w)],
                  );
                },
              ),
            ],
          ),
  );

  Widget _signalsSection() {
    final sigs = _signals;
    if (_loading || sigs.isEmpty) return const SizedBox.shrink();
    return _section(
      'Ce qui a pesé dans le score du modèle',
      Icons.psychology_alt_rounded,
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final s in sigs.take(5))
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(top: 5),
                    child: Icon(
                      Icons.circle,
                      size: 6,
                      color: SepsisColors.teal,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: '${s['libelle'] ?? ''} : ',
                            style: const TextStyle(
                              color: SepsisColors.navy,
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          TextSpan(
                            text: _signalText(s),
                            style: const TextStyle(
                              color: SepsisColors.muted,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _paramRow(List<String> d, int i) {
    final v = _val(d[0]);
    final old = v != null && v['ancien'] == true;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: i.isEven ? SepsisColors.canvas : SepsisColors.surface,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Expanded(
            flex: 5,
            child: Text(
              d[1],
              style: const TextStyle(
                color: SepsisColors.navy,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Expanded(
            flex: 3,
            child: Text(
              v == null
                  ? '—'
                  : '${_fmtValue(d[0], v['valeur'])} ${_unit(d[0])}'.trim(),
              textAlign: TextAlign.right,
              style: TextStyle(
                color: v == null ? SepsisColors.muted : SepsisColors.navy,
                fontSize: 12,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          SizedBox(
            width: 72,
            child: Text(
              v == null
                  ? 'non mesuré'
                  : (old ? 'H${v['heure_icu']}' : 'à l’alerte'),
              textAlign: TextAlign.center,
              style: const TextStyle(color: SepsisColors.muted, fontSize: 9),
            ),
          ),
        ],
      ),
    );
  }

  Widget _paramsSection() {
    if (_loading || _ctx == null) return const SizedBox.shrink();
    return _section(
      'Tous les paramètres à l’instant de l’alerte',
      Icons.table_chart_rounded,
      Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          tilePadding: EdgeInsets.zero,
          childrenPadding: EdgeInsets.zero,
          title: Text(
            'Afficher le tableau ($_availableCount paramètres disponibles)',
            style: const TextStyle(
              color: SepsisColors.teal,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
          children: [
            for (final g in _groups.entries) ...[
              Container(
                margin: const EdgeInsets.only(top: 10, bottom: 6),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: SepsisColors.blueLight,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  g.key,
                  style: const TextStyle(
                    color: SepsisColors.navy,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              for (var i = 0; i < g.value.length; i++) _paramRow(g.value[i], i),
            ],
          ],
        ),
      ),
    );
  }

  // ───────── 2. dossier du patient ─────────

  Widget _dossierSection() {
    final r = widget.row;
    final score = (((r['score'] as num?) ?? 0) * 100).round();
    final age = (r['age'] as num?)?.round();
    final sex = r['sexe'] == 'F' ? 'Femme' : (r['sexe'] == 'M' ? 'Homme' : '—');
    final statut =
        _statusLabels[r['statut']?.toString()] ??
        (r['statut']?.toString() ?? '—');
    final niveau = (_ctx?['niveau'] ?? '—').toString();
    return _section(
      '2. Dossier du patient',
      Icons.folder_shared_rounded,
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _kv('Patient', '${r['code_patient']}'),
          _kv('Âge · sexe', '${age ?? '—'} ans · $sex'),
          _kv('Service · lit', '${r['service'] ?? '—'} · ${r['lit'] ?? '—'}'),
          _kv('Alerte créée le', _dt(r['creee_le'])),
          _kv('Heure de séjour', _ctx == null ? '—' : 'H${_ctx?['heure_icu']}'),
          _kv('Score à l’alerte', '$score %'),
          _kv('Niveau', niveau),
          _kv('Statut de l’alerte', statut),
          _kv('Sorti le', _dt(r['sorti_le'])),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: _openPatient,
            icon: const Icon(Icons.timeline_rounded, size: 18),
            label: const Text('Dossier complet · évolution jusqu’à la sortie'),
            style: OutlinedButton.styleFrom(
              foregroundColor: SepsisColors.teal,
              side: const BorderSide(color: SepsisColors.border),
              minimumSize: const Size.fromHeight(42),
            ),
          ),
        ],
      ),
    );
  }

  // ───────── 3. évaluation ─────────

  Widget _chips(String title, Map<String, String> motifs) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        title,
        style: const TextStyle(
          color: SepsisColors.muted,
          fontSize: 10,
          fontWeight: FontWeight.w700,
        ),
      ),
      const SizedBox(height: 4),
      Wrap(
        spacing: 6,
        runSpacing: 0,
        children: motifs.entries.map((e) {
          final sel = _motif == e.key;
          return ChoiceChip(
            label: Text(e.value, style: const TextStyle(fontSize: 11)),
            selected: sel,
            selectedColor: SepsisColors.blueLight,
            side: BorderSide(
              color: sel ? SepsisColors.teal : SepsisColors.border,
            ),
            onSelected: _saving
                ? null
                : (_) => setState(() => _motif = sel ? null : e.key),
          );
        }).toList(),
      ),
    ],
  );

  Widget _evaluationSection() => _section(
    '3. Votre évaluation',
    Icons.fact_check_rounded,
    Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Cette alerte était-elle une vraie alerte ?',
          style: TextStyle(
            color: SepsisColors.navy,
            fontSize: 12,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 10),
        _chips('Si vraie alerte', _motifsVraie),
        const SizedBox(height: 8),
        _chips('Si fausse alerte', _motifsFausse),
        const SizedBox(height: 12),
        TextField(
          controller: _note,
          maxLines: 3,
          maxLength: 500,
          enabled: !_saving,
          decoration: InputDecoration(
            labelText: 'Commentaire (facultatif)',
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
          ),
        ),
      ],
    ),
  );

  // ───────── corps et pied ─────────

  Widget _body() => LayoutBuilder(
    builder: (context, c) {
      final wide = c.maxWidth >= 760;
      return SingleChildScrollView(
        padding: const EdgeInsets.all(18),
        child: wide
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 6,
                    child: Column(
                      children: [
                        _measuresSection(),
                        _signalsSection(),
                        _paramsSection(),
                      ],
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    flex: 5,
                    child: Column(
                      children: [_dossierSection(), _evaluationSection()],
                    ),
                  ),
                ],
              )
            : Column(
                children: [
                  _measuresSection(),
                  _dossierSection(),
                  _signalsSection(),
                  _paramsSection(),
                  _evaluationSection(),
                ],
              ),
      );
    },
  );

  Widget _footer() => Container(
    padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
    decoration: const BoxDecoration(
      color: SepsisColors.surface,
      border: Border(top: BorderSide(color: SepsisColors.border)),
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              _error!,
              style: const TextStyle(color: SepsisColors.high, fontSize: 12),
            ),
          ),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _saving ? null : () => _save(false),
                icon: const Icon(Icons.close_rounded),
                label: const Text('Fausse alerte'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: SepsisColors.low,
                  minimumSize: const Size.fromHeight(46),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: FilledButton.icon(
                onPressed: _saving ? null : () => _save(true),
                icon: const Icon(Icons.check_rounded),
                label: const Text('Vraie alerte'),
                style: FilledButton.styleFrom(
                  backgroundColor: SepsisColors.high,
                  minimumSize: const Size.fromHeight(46),
                ),
              ),
            ),
          ],
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final available = MediaQuery.of(context).size.height - 48;
    final height = available > 900 ? 900.0 : available;
    return Dialog(
      backgroundColor: SepsisColors.canvas,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1000),
        child: SizedBox(
          width: double.infinity,
          height: height,
          child: Column(
            children: [
              _header(),
              Expanded(child: _body()),
              _footer(),
            ],
          ),
        ),
      ),
    );
  }
}
