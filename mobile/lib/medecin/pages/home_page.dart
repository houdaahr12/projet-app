import 'dart:async';

import 'package:flutter/material.dart';

import 'package:mobile/models/patient.dart';
import 'package:mobile/models/patient_alert.dart';
import 'package:mobile/core/services/api_service.dart';
import 'package:mobile/core/services/auth_service.dart';
import 'package:mobile/core/theme/colors.dart';
import 'package:mobile/medecin/widgets/patient_card.dart';
import 'package:mobile/medecin/widgets/sepsis_bottom_nav.dart';
import 'package:mobile/shared/utils/level_change_notifier.dart';
import 'package:mobile/shared/utils/score_history.dart';
import 'package:mobile/shared/widgets/section_title.dart';
import 'package:mobile/medecin/pages/add_patient_page.dart';
import 'package:audioplayers/audioplayers.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key, this.userName = ''});
  final String userName;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with WidgetsBindingObserver {
  static const _shownCount = 4;

  String _doctorName = '';
  List<PatientRecord> _patients = [];
  List<PatientAlert> _alerts = [];
  final Map<int, List<double>> _history = {};
  bool _loading = true;
  bool _refreshing = false;
  bool _historyBusy = false;
  String? _error;
  DateTime? _lastUpdated;
  Timer? _refreshTimer;

  // Son de notification
  final AudioPlayer _player = AudioPlayer();
  int _lastNewCount = -1; // -1 = premier chargement : pas de son

  int get _highCount => _patients.where((p) => p.levelKey == 'alerte').length;
  int get _monitorCount =>
      _patients.where((p) => p.levelKey == 'surveillance').length;
  int get _normalCount => _patients.where((p) => p.levelKey == 'normal').length;
  int get _newAlertCount => _alerts.where((a) => a.isNew).length;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _doctorName = widget.userName.trim();
    _loadDoctorName();
    _refresh();
    _refreshTimer = Timer.periodic(const Duration(seconds: 20), (_) {
      if (mounted && (ModalRoute.of(context)?.isCurrent ?? true)) {
        _refresh(silent: true);
      }
    });
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    _player.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        (ModalRoute.of(context)?.isCurrent ?? true)) {
      _refresh(silent: true);
    }
  }

  Future<void> _playAlertSound() async {
    try {
      await _player.stop();
      await _player.play(AssetSource('sounds/notification.mp3'));
    } catch (_) {
      // un problème de son ne doit jamais bloquer l'écran
    }
  }

  Future<void> _loadDoctorName() async {
    if (_doctorName.isNotEmpty) return;
    final name = await AuthService.getUserName();
    if (!mounted) return;
    setState(() => _doctorName = name?.trim() ?? '');
  }

  Future<void> _refresh({bool silent = false}) async {
    if (_refreshing) return;
    _refreshing = true;
    if (!silent && mounted) setState(() => _loading = true);

    try {
      final patients = await ApiService.getPatients(status: 'actif');
      final alerts = await ApiService.getOpenAlertsForPatients(patients);

      if (!mounted) return;

      final escalated = LevelChangeNotifier.instance.detectEscalations(
        patients,
      );

      setState(() {
        _patients = patients;
        _alerts = alerts;
        _lastUpdated = DateTime.now();
        _error = null;
        _loading = false;
      });

      // Son seulement si le nombre de nouvelles alertes augmente
      if (_lastNewCount >= 0 && _newAlertCount > _lastNewCount) {
        _playAlertSound();
      }
      _lastNewCount = _newAlertCount;

      unawaited(
        _refreshHistories(_sortedPatients(patients).take(_shownCount).toList()),
      );

      if (escalated.isNotEmpty && mounted) {
        showEscalationSnackBar(
          context,
          escalated,
          onView: (p) =>
              Navigator.pushNamed(context, '/patient-details', arguments: p),
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _loading = false;
      });
    } finally {
      _refreshing = false;
    }
  }

  Future<void> _refreshHistories(List<PatientRecord> list) async {
    if (_historyBusy) return;
    _historyBusy = true;
    try {
      final entries = await Future.wait(
        list.map(
          (p) async =>
              MapEntry<int, List<double>?>(p.id, await loadRecentScores(p.id)),
        ),
      );
      if (!mounted) return;
      setState(() {
        for (final e in entries) {
          if (e.value != null) _history[e.key] = e.value!;
        }
      });
    } finally {
      _historyBusy = false;
    }
  }

  int _levelRank(String key) {
    switch (key) {
      case 'alerte':
        return 0;
      case 'surveillance':
        return 1;
      case 'normal':
        return 2;
      default:
        return 3;
    }
  }

  List<PatientRecord> _sortedPatients(List<PatientRecord> list) => [...list]
    ..sort((a, b) {
      final r = _levelRank(a.levelKey).compareTo(_levelRank(b.levelKey));
      return r != 0 ? r : (b.riskPercent ?? -1).compareTo(a.riskPercent ?? -1);
    });

  PatientAlert? get _priorityAlert {
    if (_alerts.isEmpty) return null;
    final list = [..._alerts]
      ..sort((a, b) {
        final r = _levelRank(a.patient.levelKey)
            .compareTo(_levelRank(b.patient.levelKey));
        if (r != 0) return r;
        return (b.createdAt ?? DateTime(2000)).compareTo(
          a.createdAt ?? DateTime(2000),
        );
      });
    return list.first;
  }

  String _today() {
    const days = [
      'Lundi',
      'Mardi',
      'Mercredi',
      'Jeudi',
      'Vendredi',
      'Samedi',
      'Dimanche',
    ];
    const months = [
      'janvier',
      'février',
      'mars',
      'avril',
      'mai',
      'juin',
      'juillet',
      'août',
      'septembre',
      'octobre',
      'novembre',
      'décembre',
    ];
    final date = DateTime.now();
    return '${days[date.weekday - 1]} ${date.day} ${months[date.month - 1]}';
  }

  String _updatedText() {
    if (_error != null) return 'connexion à vérifier';
    final d = _lastUpdated;
    if (d == null) return 'chargement…';
    return 'mis à jour ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
  }

  String _capitalize(String text) => text.toLowerCase().replaceAllMapped(
    RegExp(r'(^|[\s-])(\p{L})', unicode: true),
    (m) => '${m[1]}${m[2]!.toUpperCase()}',
  );

  @override
  Widget build(BuildContext context) {
    final priority = _priorityAlert;
    final shown = _sortedPatients(_patients).take(_shownCount).toList();

    return Scaffold(
      backgroundColor: SepsisColors.canvas,
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: SepsisColors.teal,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.person_add_alt_1_rounded),
        label: const Text('Nouveau patient'),
        onPressed: () async {
          final added = await Navigator.push<bool>(
            context,
            MaterialPageRoute(builder: (_) => const AddPatientPage()),
          );
          if (added == true && mounted) _refresh();
        },
      ),
      bottomNavigationBar: const SepsisCareBottomNav(currentIndex: 0),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () => _refresh(),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
            children: [
              _header(),
              if (_error != null) ...[
                const SizedBox(height: 12),
                _errorBanner(),
              ],
              const SizedBox(height: 18),
              if (_loading && _patients.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 28),
                  child: Center(child: CircularProgressIndicator()),
                )
              else ...[
                Row(
                  children: [
                    _metric('Alerte', _highCount, 'alerte'),
                    const SizedBox(width: 9),
                    _metric('Surveillance', _monitorCount, 'surveillance'),
                    const SizedBox(width: 9),
                    _metric('Normal', _normalCount, 'normal'),
                  ],
                ),
                const SizedBox(height: 22),
                SectionTitle(
                  'Alerte prioritaire',
                  action: 'Toutes les alertes',
                  onAction: () => Navigator.pushNamed(context, '/alerts'),
                ),
                if (priority != null)
                  _priorityCard(priority)
                else
                  _noAlertCard(),
                const SizedBox(height: 22),
                SectionTitle(
                  'Patients suivis · ${_patients.length}',
                  action: 'Voir tous',
                  onAction: () => Navigator.pushNamed(context, '/patients'),
                ),
                if (shown.isEmpty)
                  _emptyPatients()
                else
                  ...shown.map(
                    (p) => PatientCard(
                      patient: p,
                      history: _history[p.id] ?? const [],
                      onTap: () => Navigator.pushNamed(
                        context,
                        '/patient-details',
                        arguments: p,
                      ),
                    ),
                  ),
                const SizedBox(height: 10),
                const Center(
                  child: Text(
                    'Scores et alertes issus du backend SepsisCare · Simulation de recherche',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 10, color: SepsisColors.muted),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  // ───────────────────────── Header ─────────────────────────

  Widget _header() => Row(
    children: [
      Image.asset('assets/images/sepsis_logo.jpg', height: 42),
      const SizedBox(width: 12),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Bonjour${_doctorName.isEmpty ? '' : ', ${_capitalize(_doctorName)}'}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 21,
                height: 1.2,
                color: SepsisColors.navy,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 3),
            Row(
              children: [
                Icon(
                  Icons.circle,
                  size: 7,
                  color: _error == null ? SepsisColors.low : SepsisColors.high,
                ),
                const SizedBox(width: 5),
                Flexible(
                  child: Text(
                    '${_today()} · ${_updatedText()}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      color: _error == null
                          ? SepsisColors.muted
                          : SepsisColors.high,
                      fontWeight: _error == null
                          ? FontWeight.w500
                          : FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
      _roundAction(
        Icons.notifications_none_rounded,
        () => Navigator.pushNamed(context, '/alerts'),
        count: _newAlertCount,
      ),
      const SizedBox(width: 8),
      _roundAction(Icons.refresh_rounded, () => _refresh()),
    ],
  );

  Widget _roundAction(
    IconData icon,
    VoidCallback onTap, {
    int count = 0,
  }) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(14),
    child: Container(
      width: 42,
      height: 42,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: SepsisColors.border),
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Icon(icon, color: SepsisColors.navy, size: 21),
          if (count > 0)
            Positioned(
              right: 3,
              top: 3,
              child: Container(
                constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                decoration: const BoxDecoration(
                  color: SepsisColors.high,
                  shape: BoxShape.circle,
                ),
                child: Text(
                  '$count',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 9,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ),
        ],
      ),
    ),
  );

  Widget _errorBanner() => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: SepsisColors.highSoft,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Row(
      children: [
        const Icon(
          Icons.cloud_off_outlined,
          color: SepsisColors.high,
          size: 20,
        ),
        const SizedBox(width: 9),
        Expanded(
          child: Text(
            _error!,
            style: const TextStyle(
              color: SepsisColors.high,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        TextButton(onPressed: () => _refresh(), child: const Text('Réessayer')),
      ],
    ),
  );

  // ───────────────────────── Counters ─────────────────────────

  Widget _metric(String label, int value, String levelKey) {
    final color = SepsisColors.forLevel(levelKey);
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(15),
        onTap: () =>
            Navigator.pushNamed(context, '/patients', arguments: levelKey),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          decoration: BoxDecoration(
            color: SepsisColors.softForLevel(levelKey),
            borderRadius: BorderRadius.circular(15),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '$value',
                style: TextStyle(
                  fontSize: 26,
                  color: color,
                  fontWeight: FontWeight.w900,
                  height: 1,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  color: color,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ───────────────────────── Priority alert ─────────────────────────

  Widget _priorityCard(PatientAlert alert) {
    final patient = alert.patient;
    final nowColor = SepsisColors.forLevel(patient.levelKey);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: SepsisColors.highSoft,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: SepsisColors.high.withOpacity(.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.warning_amber_rounded,
                color: SepsisColors.high,
                size: 18,
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  'Alerte ${alert.statusLabel.toLowerCase()} · ${alert.createdLabel}',
                  style: const TextStyle(
                    color: SepsisColors.high,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            'Lit ${patient.bed ?? '—'}',
            style: const TextStyle(
              color: SepsisColors.navy,
              fontSize: 22,
              fontWeight: FontWeight.w900,
            ),
          ),
          Text(
            '${patient.code} · ${patient.ageLabel} · ${patient.sexLabel}',
            style: const TextStyle(color: SepsisColors.muted, fontSize: 10),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              _scoreBlock('À l’alerte', alert.riskLabel, SepsisColors.high),
              const SizedBox(width: 10),
              _scoreBlock(
                'Maintenant',
                '${patient.riskLabel} · ${patient.levelLabel}',
                nowColor,
              ),
            ],
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton(
              onPressed: () => Navigator.pushNamed(
                context,
                '/alert-details',
                arguments: alert,
              ),
              style: OutlinedButton.styleFrom(
                foregroundColor: SepsisColors.high,
                side: BorderSide(color: SepsisColors.high.withOpacity(.45)),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: const Text(
                'Consulter les détails',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _scoreBlock(String label, String value, Color color) => Expanded(
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(color: SepsisColors.muted, fontSize: 10),
          ),
          const SizedBox(height: 3),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: color,
              fontSize: 14,
              fontWeight: FontWeight.w900,
            ),
          ),
        ],
      ),
    ),
  );

  Widget _noAlertCard() => Container(
    padding: const EdgeInsets.all(17),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(17),
      border: Border.all(color: SepsisColors.border),
    ),
    child: const Row(
      children: [
        CircleAvatar(
          backgroundColor: SepsisColors.lowSoft,
          child: Icon(Icons.check_rounded, color: SepsisColors.low),
        ),
        SizedBox(width: 12),
        Expanded(
          child: Text(
            'Aucune alerte ouverte pour les patients actifs.',
            style: TextStyle(
              color: SepsisColors.navy,
              fontWeight: FontWeight.w700,
              fontSize: 12,
            ),
          ),
        ),
      ],
    ),
  );

  Widget _emptyPatients() => Container(
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(15),
      border: Border.all(color: SepsisColors.border),
    ),
    child: const Text(
      'Aucun patient actif pour le moment. Les patients apparaîtront ici dès leur admission dans le backend.',
      style: TextStyle(color: SepsisColors.muted, fontSize: 12),
    ),
  );
}

// ═════════════ HISTORIQUE DES ALERTES ═════════════

class AlertHistoryPage extends StatefulWidget {
  const AlertHistoryPage({super.key});
  @override
  State<AlertHistoryPage> createState() => _AlertHistoryPageState();
}

class _AlertHistoryPageState extends State<AlertHistoryPage> {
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

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool silent = false}) async {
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
      });
    } catch (e) {
      if (!mounted || requested != _filter) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  void _snack(String m) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  Future<void> _open(Map<String, dynamic> row) async {
    if (_filter == 'sortie') {
      final saved = await showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.white,
        builder: (_) => _EvaluationSheet(row: row),
      );
      if (saved == true && mounted) {
        _snack('Évaluation enregistrée');
        _load(silent: true);
      }
      return;
    }
    try {
      var data = row;
      if (_filter == 'non_consultees') {
        await ApiService.markAlertConsulted((row['id'] as num).toInt());
        data = {...row, 'statut': 'vue'};
      }
      final patient =
          await ApiService.getPatient((row['patient_id'] as num).toInt());
      if (!mounted) return;
      await Navigator.pushNamed(context, '/alert-details',
          arguments: PatientAlert.fromJson(data, patient));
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
    } else if (_filter == 'non_consultees') {
      label = 'Nouvelle';
      fg = SepsisColors.high;
      bg = SepsisColors.highSoft;
    } else {
      label = 'Consultée';
      fg = SepsisColors.low;
      bg = SepsisColors.lowSoft;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration:
          BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20)),
      child: Text(label,
          style:
              TextStyle(color: fg, fontSize: 10, fontWeight: FontWeight.w800)),
    );
  }

  Widget _card(Map<String, dynamic> row) {
    final score = (((row['score'] as num?) ?? 0) * 100).round();
    final sex =
        row['sexe'] == 'F' ? 'Femme' : (row['sexe'] == 'M' ? 'Homme' : '—');
    final age = (row['age'] as num?)?.round();
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        borderRadius: BorderRadius.circular(15),
        onTap: () => _open(row),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(15),
            border: Border.all(color: SepsisColors.border),
          ),
          child: Row(children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                  color: SepsisColors.highSoft,
                  borderRadius: BorderRadius.circular(12)),
              child: const Icon(Icons.warning_amber_rounded,
                  color: SepsisColors.high, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Lit ${row['lit'] ?? '—'}',
                        style: const TextStyle(
                            color: SepsisColors.navy,
                            fontSize: 15,
                            fontWeight: FontWeight.w800)),
                    Text('${row['code_patient']} · ${age ?? '—'} ans · $sex',
                        style: const TextStyle(
                            color: SepsisColors.muted, fontSize: 10)),
                    const SizedBox(height: 4),
                    Text('Score $score% · ${_date(row)}',
                        style: const TextStyle(
                            color: SepsisColors.navy,
                            fontSize: 11,
                            fontWeight: FontWeight.w600)),
                  ]),
            ),
            _badge(row),
          ]),
        ),
      ),
    );
  }

  Widget _body() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(_error!,
              style: const TextStyle(color: SepsisColors.high, fontSize: 12)),
          TextButton(onPressed: () => _load(), child: const Text('Réessayer')),
        ]),
      );
    }
    return RefreshIndicator(
      onRefresh: () => _load(silent: true),
      child: _items.isEmpty
          ? ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: const [
                  SizedBox(height: 120),
                  Center(
                      child: Text('Aucune alerte dans cette catégorie.',
                          style: TextStyle(
                              color: SepsisColors.muted, fontSize: 12))),
                ])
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
          title: const Text('Historique des alertes',
              style: TextStyle(fontWeight: FontWeight.w800)),
        ),
        body: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: Wrap(
              spacing: 8,
              children: _labels.entries.map((e) {
                final c = _counts[e.key];
                final sel = _filter == e.key;
                return ChoiceChip(
                  label: Text(c == null ? e.value : '${e.value} ($c)'),
                  selected: sel,
                  selectedColor: SepsisColors.teal,
                  labelStyle: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: sel ? Colors.white : SepsisColors.navy),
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
        ]),
      );
}

// ═════════════ CARTE D'ÉVALUATION ═════════════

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

  static const _vitalDefs = [
    {'k': 'hr', 'l': 'FC', 'u': 'bpm'},
    {'k': 'map', 'l': 'PAM', 'u': 'mmHg'},
    {'k': 'sbp', 'l': 'PAS', 'u': 'mmHg'},
    {'k': 'temp', 'l': 'Temp.', 'u': '°C'},
    {'k': 'resp', 'l': 'FR', 'u': '/min'},
    {'k': 'o2sat', 'l': 'SpO2', 'u': '%'},
    {'k': 'fio2', 'l': 'FiO2', 'u': ''},
    {'k': 'lactate', 'l': 'Lactate', 'u': 'mmol/L'},
    {'k': 'creatinine', 'l': 'Créatinine', 'u': 'mg/dL'},
    {'k': 'platelets', 'l': 'Plaquettes', 'u': 'G/L'},
    {'k': 'wbc', 'l': 'GB', 'u': 'G/L'},
  ];

  late final _note = TextEditingController(
      text: widget.row['commentaire_evaluation']?.toString() ?? '');
  String? _motif;
  Map<String, dynamic>? _ctx;
  bool _loadingVitals = true;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _motif = widget.row['motif']?.toString();
    _loadVitals();
  }

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _loadVitals() async {
    try {
      final ctx = await ApiService.getAlertContext(
          (widget.row['id'] as num).toInt());
      if (!mounted) return;
      setState(() => _ctx = ctx);
    } catch (_) {
      // les constantes sont un plus : on n'empêche pas l'évaluation
    } finally {
      if (mounted) setState(() => _loadingVitals = false);
    }
  }

  String _fmt(dynamic v) {
    if (v is num) {
      return v == v.roundToDouble() ? '${v.toInt()}' : v.toStringAsFixed(1);
    }
    return v.toString();
  }

  List<String> get _factorLines {
    final raw = widget.row['facteurs'];
    if (raw is! List) return const [];
    return raw.take(3).map((f) {
      if (f is Map) return (f['variable'] ?? 'Facteur').toString();
      return f.toString();
    }).toList();
  }

  Future<void> _openPatient() async {
    final nav = Navigator.of(context);
    try {
      final p =
          await ApiService.getPatient((widget.row['patient_id'] as num).toInt());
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

  Widget _chips(String title, Map<String, String> motifs) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title,
              style: const TextStyle(
                  color: SepsisColors.muted,
                  fontSize: 10,
                  fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Wrap(
            spacing: 6,
            runSpacing: 0,
            children: motifs.entries.map((e) {
              final sel = _motif == e.key;
              return ChoiceChip(
                label: Text(e.value, style: const TextStyle(fontSize: 11)),
                selected: sel,
                selectedColor: SepsisColors.teal.withOpacity(.2),
                onSelected: _saving
                    ? null
                    : (_) => setState(() => _motif = sel ? null : e.key),
              );
            }).toList(),
          ),
        ],
      );

  Widget _vitalsBlock() {
    if (_loadingVitals) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 8),
        child: LinearProgressIndicator(minHeight: 2),
      );
    }
    final vals = _ctx?['valeurs'];
    final chips = <Widget>[];
    if (vals is Map) {
      for (final d in _vitalDefs) {
        final v = vals[d['k']];
        if (v is! Map) continue;
        final old = v['ancien'] == true;
        chips.add(Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: SepsisColors.canvas,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(
            '${d['l']} ${_fmt(v['valeur'])} ${d['u']}'
            '${old ? ' · H${v['heure_icu']}' : ''}',
            style: TextStyle(
              color: old ? SepsisColors.muted : SepsisColors.navy,
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
        ));
      }
    }
    if (chips.isEmpty) {
      return const Text('Constantes indisponibles pour cette alerte.',
          style: TextStyle(color: SepsisColors.muted, fontSize: 11));
    }
    final h = _ctx?['heure_icu'];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
            'Mesure à H$h de séjour. En gris : dernière valeur connue, pas mesurée à cet instant.',
            style: const TextStyle(color: SepsisColors.muted, fontSize: 10)),
        const SizedBox(height: 6),
        Wrap(spacing: 6, runSpacing: 6, children: chips),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final score = (((widget.row['score'] as num?) ?? 0) * 100).round();
    final factors = _factorLines;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
          20, 20, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
              'Lit ${widget.row['lit'] ?? '—'} · ${widget.row['code_patient']}',
              style: const TextStyle(
                  color: SepsisColors.navy,
                  fontSize: 17,
                  fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          Text('Alerte à $score% · patient sorti',
              style: const TextStyle(color: SepsisColors.muted, fontSize: 11)),
          const SizedBox(height: 14),
          const Text('Constantes au moment de l’alerte',
              style: TextStyle(
                  color: SepsisColors.navy,
                  fontSize: 12,
                  fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          _vitalsBlock(),
          if (factors.isNotEmpty) ...[
            const SizedBox(height: 12),
            const Text('Facteurs principaux du modèle',
                style: TextStyle(
                    color: SepsisColors.navy,
                    fontSize: 12,
                    fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text(factors.join(' · '),
                style:
                    const TextStyle(color: SepsisColors.muted, fontSize: 11)),
          ],
          TextButton.icon(
            onPressed: _openPatient,
            icon: const Icon(Icons.folder_open_rounded, size: 18),
            label: const Text('Voir le dossier du patient'),
          ),
          const Divider(),
          const SizedBox(height: 6),
          const Text('Cette alerte était-elle une vraie alerte ?',
              style: TextStyle(
                  color: SepsisColors.navy,
                  fontSize: 13,
                  fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          _chips('Si vraie alerte', _motifsVraie),
          const SizedBox(height: 6),
          _chips('Si fausse alerte', _motifsFausse),
          const SizedBox(height: 10),
          TextField(
            controller: _note,
            maxLines: 2,
            maxLength: 500,
            enabled: !_saving,
            decoration: InputDecoration(
              hintText: 'Commentaire (facultatif)',
              border:
                  OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
          if (_error != null)
            Text(_error!,
                style: const TextStyle(color: SepsisColors.high, fontSize: 12)),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _saving ? null : () => _save(false),
                icon: const Icon(Icons.close_rounded),
                label: const Text('Fausse alerte'),
                style: OutlinedButton.styleFrom(
                    foregroundColor: SepsisColors.low,
                    minimumSize: const Size.fromHeight(44)),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton.icon(
                onPressed: _saving ? null : () => _save(true),
                icon: const Icon(Icons.check_rounded),
                label: const Text('Vraie alerte'),
                style: FilledButton.styleFrom(
                    backgroundColor: SepsisColors.high,
                    minimumSize: const Size.fromHeight(44)),
              ),
            ),
          ]),
        ],
      ),
    );
  }
}