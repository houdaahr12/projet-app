import 'package:flutter/material.dart';

import 'package:mobile/core/services/api_service.dart';
import 'package:mobile/core/theme/colors.dart';
import 'package:mobile/models/patient_alert.dart';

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
        _error = null;
      });
    } catch (e) {
      if (!mounted || requested != _filter) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _loading = false;
      });
    }
  }

  void _snack(String message) => ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text(message)));

  Future<void> _open(Map<String, dynamic> row) async {
    if (_filter == 'sortie') {
      final saved = await showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.white,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
        ),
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
      await Navigator.pushNamed(
        context,
        '/alert-details',
        arguments: PatientAlert.fromJson(data, patient),
      );
    } catch (e) {
      if (mounted) _snack(e.toString().replaceFirst('Exception: ', ''));
    }
    if (mounted) _load(silent: true);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: SepsisColors.canvas,
    appBar: AppBar(
      title: const Text(
        'Historique des alertes',
        style: TextStyle(fontWeight: FontWeight.w800),
      ),
    ),
    body: Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: Wrap(
            spacing: 8,
            children: _labels.entries.map((e) {
              final count = _counts[e.key];
              final selected = _filter == e.key;
              return ChoiceChip(
                label: Text(count == null ? e.value : '${e.value} ($count)'),
                selected: selected,
                selectedColor: SepsisColors.teal,
                labelStyle: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: selected ? Colors.white : SepsisColors.navy,
                ),
                onSelected: (_) {
                  if (selected) return;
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

  Widget _body() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: SepsisColors.high, fontSize: 12),
              ),
              TextButton(onPressed: _load, child: const Text('Réessayer')),
            ],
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
                SizedBox(height: 120),
                Center(
                  child: Text(
                    'Aucune alerte dans cette catégorie.',
                    style: TextStyle(color: SepsisColors.muted, fontSize: 12),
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

  Widget _card(Map<String, dynamic> row) {
    final score = (((row['score'] as num?) ?? 0) * 100).round();
    final sex = row['sexe'] == 'F' ? 'Femme' : (row['sexe'] == 'M' ? 'Homme' : '—');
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
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: SepsisColors.highSoft,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.warning_amber_rounded,
                  color: SepsisColors.high,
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
                    const SizedBox(height: 2),
                    Text(
                      '${row['code_patient']} · ${age ?? '—'} ans · $sex',
                      style: const TextStyle(
                        color: SepsisColors.muted,
                        fontSize: 10,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Score $score% · ${_dateLabel(row)}',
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

  String _dateLabel(Map<String, dynamic> row) {
    final key = _filter == 'sortie' ? 'sorti_le' : 'creee_le';
    final d = DateTime.tryParse(row[key]?.toString() ?? '')?.toLocal();
    if (d == null) return 'date indisponible';
    String two(int n) => n.toString().padLeft(2, '0');
    final prefix = _filter == 'sortie' ? 'sorti le ' : '';
    return '$prefix${two(d.day)}/${two(d.month)} ${two(d.hour)}:${two(d.minute)}';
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
}

/// Feuille d'évaluation : l'alerte d'un patient sorti était-elle réelle ?
class _EvaluationSheet extends StatefulWidget {
  const _EvaluationSheet({required this.row});
  final Map<String, dynamic> row;

  @override
  State<_EvaluationSheet> createState() => _EvaluationSheetState();
}

class _EvaluationSheetState extends State<_EvaluationSheet> {
  late final TextEditingController _note = TextEditingController(
    text: widget.row['commentaire_evaluation']?.toString() ?? '',
  );
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _save(bool isReal) async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ApiService.sendAlertFeedback(
        (widget.row['id'] as num).toInt(),
        isReal: isReal,
        note: _note.text.trim().isEmpty ? null : _note.text.trim(),
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final score = (((widget.row['score'] as num?) ?? 0) * 100).round();
    final current = widget.row['est_vraie_alerte'];

    return Padding(
      padding: EdgeInsets.fromLTRB(
        20, 20, 20, 20 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Lit ${widget.row['lit'] ?? '—'} · ${widget.row['code_patient']}',
            style: const TextStyle(
              color: SepsisColors.navy,
              fontSize: 17,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Alerte à $score% · patient sorti',
            style: const TextStyle(color: SepsisColors.muted, fontSize: 11),
          ),
          const SizedBox(height: 16),
          Text(
            current == null
                ? 'Cette alerte était-elle une vraie alerte ?'
                : 'Évaluation actuelle : ${current == true ? 'vraie alerte' : 'fausse alerte'}. Vous pouvez la modifier.',
            style: const TextStyle(
              color: SepsisColors.navy,
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _note,
            maxLines: 3,
            maxLength: 500,
            enabled: !_saving,
            decoration: InputDecoration(
              hintText: 'Commentaire (facultatif)',
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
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
                    minimumSize: const Size.fromHeight(44),
                  ),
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
                    minimumSize: const Size.fromHeight(44),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}