import 'dart:async';

import 'package:flutter/material.dart';
import 'package:mobile/core/theme/colors.dart';
import '../../core/services/api_service.dart';
class GestionSimulation extends StatefulWidget {
  const GestionSimulation({super.key});

  @override
  State<GestionSimulation> createState() => _GestionSimulationState();
}

class _GestionSimulationState extends State<GestionSimulation> {
  Map<String, dynamic>? status;
  String? error;
  bool loading = true;
  bool busy = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _loadStatus();
    // Rafraîchit l'état automatiquement toutes les 5 secondes.
    _timer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!busy) _loadStatus(silent: true);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  int _n(String key) => (status?[key] as num?)?.toInt() ?? 0;
  bool get _running => status?['scheduler_actif'] == true;

  Future<void> _loadStatus({bool silent = false}) async {
    if (!silent && !loading) setState(() => loading = true);
    try {
      final data = await ApiService.simulationStatus();
      if (!mounted) return;
      setState(() {
        status = data;
        error = null;
        loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        error = e.toString();
        loading = false;
      });
    }
  }

  Future<void> _run(
    Future<Map<String, dynamic>> Function() action,
    String Function(Map<String, dynamic>) message,
  ) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      final res = await action();
      _snack(message(res));
    } catch (e) {
      _snack(e.toString(), isError: true);
    }
    await _loadStatus(silent: true);
    if (mounted) setState(() => busy = false);
  }

  void _snack(String text, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: isError ? AppColors.red : AppColors.navy,
          content: Text(text),
        ),
      );
  }

  Future<void> _confirmReset() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Réinitialiser la simulation ?'),
        content: const Text(
          'Tous les patients de simulation (mesures, prédictions, alertes) '
          'seront supprimés, puis la simulation redémarre depuis zéro.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Réinitialiser'),
          ),
        ],
      ),
    );
    if (ok == true) {
      _run(ApiService.simulationReset,
          (r) => r['message']?.toString() ?? 'Simulation réinitialisée');
    }
  }

  BoxDecoration _cardDecoration() => BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: AppColors.navy.withValues(alpha: .08),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      );

  Widget _stat(String label, int value, Color color) => Expanded(
        child: Column(
          children: [
            Text('$value',
                style: TextStyle(
                    color: color, fontSize: 22, fontWeight: FontWeight.w800)),
            const SizedBox(height: 2),
            Text(label,
                style: const TextStyle(color: AppColors.grey, fontSize: 12)),
          ],
        ),
      );

  Widget _statusCard() {
    final total = _n('patients_test_total');
    final admitted = _n('patients_admis');
    final progress = total == 0 ? 0.0 : (admitted / total).clamp(0.0, 1.0);
    final color = _running ? AppColors.green : SepsisColors.mid;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: color.withValues(alpha: .12),
              borderRadius: BorderRadius.circular(30),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.circle, size: 10, color: color),
                const SizedBox(width: 8),
                Text(
                  _running ? 'En cours' : 'En pause',
                  style: TextStyle(color: color, fontWeight: FontWeight.w700),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          const Text('Patients du jeu TEST admis',
              style: TextStyle(color: AppColors.grey, fontSize: 13)),
          const SizedBox(height: 4),
          Text('$admitted / $total',
              style: const TextStyle(
                  color: AppColors.navy,
                  fontSize: 28,
                  fontWeight: FontWeight.w800)),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 8,
              backgroundColor: AppColors.lightBlue,
              valueColor: const AlwaysStoppedAnimation(AppColors.blue),
            ),
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              _stat('Actifs', _n('patients_actifs'), AppColors.blue),
              _stat('Terminés', _n('patients_termines'), AppColors.green),
              _stat('Restants', _n('patients_restants'), AppColors.grey),
            ],
          ),
        ],
      ),
    );
  }

  Widget _actions() {
    final started = _n('patients_admis') > 0;
    final free = !busy;

    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: _ActionTile(
                icon: Icons.play_arrow_rounded,
                label: started ? 'Reprendre' : 'Démarrer',
                hint: started ? 'Relance l’horloge' : 'Admet les patients',
                color: AppColors.green,
                onTap: free && !_running
                    ? () => _run(
                          ApiService.simulationStart,
                          (r) =>
                              r['message']?.toString() ?? 'Simulation démarrée',
                        )
                    : null,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: _ActionTile(
                icon: Icons.pause_rounded,
                label: 'Pause',
                hint: 'Arrête l’horloge',
                color: SepsisColors.mid,
                onTap: free && _running
                    ? () => _run(
                          ApiService.simulationPause,
                          (r) =>
                              r['message']?.toString() ?? 'Simulation en pause',
                        )
                    : null,
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: _ActionTile(
                icon: Icons.skip_next_rounded,
                label: 'Avancer d’1 h',
                hint: 'Un tick manuel (en pause)',
                color: AppColors.blue,
                onTap: free && !_running
                    ? () => _run(
                          ApiService.simulationTick,
                          (r) =>
                              '${r['mesures_simulees'] ?? 0} mesures simulées (+1 h)',
                        )
                    : null,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: _ActionTile(
                icon: Icons.restart_alt_rounded,
                label: 'Réinitialiser',
                hint: 'Efface et recommence',
                color: AppColors.red,
                onTap: free ? _confirmReset : null,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _errorBanner() => Container(
        margin: const EdgeInsets.only(bottom: 16),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: SepsisColors.highSoft,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.red.withValues(alpha: .3)),
        ),
        child: Row(
          children: [
            const Icon(Icons.error_outline_rounded, color: AppColors.red),
            const SizedBox(width: 10),
            Expanded(
              child: Text(error!, style: const TextStyle(color: AppColors.red)),
            ),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
        surfaceTintColor: AppColors.background,
        elevation: 0,
        iconTheme: const IconThemeData(color: AppColors.navy),
        title: const Text(
          'Simulation',
          style: TextStyle(
              color: AppColors.navy, fontWeight: FontWeight.bold, fontSize: 18),
        ),
        actions: [
          IconButton(
            tooltip: 'Actualiser',
            onPressed: () => _loadStatus(),
            icon: const Icon(Icons.refresh_rounded, color: AppColors.navy),
          ),
        ],
      ),
      body: loading
          ? const Center(
              child: CircularProgressIndicator(color: AppColors.blue))
          : RefreshIndicator(
              color: AppColors.blue,
              onRefresh: () => _loadStatus(silent: true),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 720),
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
                    children: [
                      if (busy)
                        const Padding(
                          padding: EdgeInsets.only(bottom: 12),
                          child: LinearProgressIndicator(
                            color: AppColors.blue,
                            backgroundColor: AppColors.lightBlue,
                          ),
                        ),
                      if (error != null) _errorBanner(),
                      if (status != null) ...[
                        _statusCard(),
                        const SizedBox(height: 18),
                        _actions(),
                      ],
                    ],
                  ),
                ),
              ),
            ),
    );
  }
}

class _ActionTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String hint;
  final Color color;
  final VoidCallback? onTap;

  const _ActionTile({
    required this.icon,
    required this.label,
    required this.hint,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    return Opacity(
      opacity: enabled ? 1 : .45,
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Container(
            height: 112,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: color.withValues(alpha: .25)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: .12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(icon, color: color, size: 22),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label,
                        style: const TextStyle(
                            color: AppColors.navy,
                            fontWeight: FontWeight.w700,
                            fontSize: 15)),
                    Text(hint,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            color: AppColors.grey, fontSize: 11)),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
