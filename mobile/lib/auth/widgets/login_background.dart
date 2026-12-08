import 'package:flutter/material.dart';

import 'package:mobile/core/theme/colors.dart';
import 'package:mobile/shared/widgets/motion.dart';

class LoginBackground extends StatelessWidget {
  const LoginBackground({super.key});

  @override
  Widget build(BuildContext context) {
    return const ColoredBox(
      color: SepsisColors.navy,
      child: Stack(
        fit: StackFit.expand,
        children: [
          PulseBackdrop(yFactor: .14, amplitude: 38),
          PulseBackdrop(yFactor: .9, amplitude: 26),
        ],
      ),
    );
  }
}