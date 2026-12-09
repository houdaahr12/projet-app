import 'package:mobile/core/theme/colors.dart';
import 'package:mobile/shared/widgets/motion.dart';
import 'package:flutter/material.dart';

class LoginBackground extends StatelessWidget {
  const LoginBackground({super.key});

  static const _gradient = LinearGradient(
    colors: [SepsisColors.navy, SepsisColors.navySoft, SepsisColors.teal],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        const DecoratedBox(decoration: BoxDecoration(gradient: _gradient)),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                SepsisColors.navy.withValues(alpha: 0.18),
                Colors.transparent,
                SepsisColors.navy.withValues(alpha: 0.35),
              ],
            ),
          ),
        ),
        // Animation de pulsation par-dessus
        PulseBackdrop(yFactor: .14, amplitude: 38),
        PulseBackdrop(yFactor: .9, amplitude: 26),
      ],
    );
  }
}
