import 'package:mobile/shared/widgets/motion.dart';
import 'package:flutter/material.dart';

import 'package:mobile/main.dart';

class DashboardBanner extends StatefulWidget {
  final bool compact;
  final VoidCallback onShowList;

  const DashboardBanner({
    super.key,
    required this.compact,
    required this.onShowList,
  });

  @override
  State<DashboardBanner> createState() => _DashboardBannerState();
}

class _DashboardBannerState extends State<DashboardBanner>
    with SingleTickerProviderStateMixin {
  late final AnimationController controller;
  late final Animation<double> fade;
  late final Animation<Offset> slide;

  @override
  void initState() {
    super.initState();
    controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 850),
    );

    fade = CurvedAnimation(parent: controller, curve: Curves.easeOut);
    slide = Tween<Offset>(
      begin: const Offset(-0.08, 0),
      end: Offset.zero,
    ).animate(CurvedAnimation(
      parent: controller,
      curve: Curves.easeOutCubic,
    ));

    controller.forward();
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

    @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: Container(
        height: widget.compact ? 190 : 160,
        width: double.infinity,
        color: AppColors.navy,
        child: Stack(
          fit: StackFit.expand,
          children: [
            const PulseBackdrop(yFactor: .8, amplitude: 30),
            FadeTransition(
              opacity: fade,
              child: SlideTransition(
                position: slide,
                child: Padding(
                  padding: const EdgeInsets.all(22),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Text(
                        'Tableau de bord',
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Gestion des médecins-réanimateurs',
                        style: TextStyle(fontSize: 13, color: Colors.white70),
                      ),
                      if (widget.compact) ...[
                        const SizedBox(height: 14),
                        _button(),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            if (!widget.compact)
              Positioned(right: 18, bottom: 18, child: _button()),
          ],
        ),
      ),
    );
  }
  Widget _button() {
    return FilledButton.icon(
      onPressed: widget.onShowList,
      icon: const Icon(Icons.groups_rounded, size: 17),
      label: const Text('Liste des médecins'),
      style: FilledButton.styleFrom(
        backgroundColor: Colors.white,
        foregroundColor: AppColors.blue,
        elevation: 3,
        padding: const EdgeInsets.symmetric(
          horizontal: 15,
          vertical: 12,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
      ),
    );
  }
}
