import 'package:flutter/material.dart';

import 'package:mobile/core/theme/colors.dart';

/// Icône : tuile arrondie + pouls (ECG) + balise d'alerte.
/// [inverted] = tuile blanche, pour les fonds sombres.
class SepsisCareMark extends StatelessWidget {
  const SepsisCareMark({super.key, this.size = 44, this.inverted = false});
  final double size;
  final bool inverted;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: _MarkPainter(inverted));
}

class _MarkPainter extends CustomPainter {
  _MarkPainter(this.inverted);
  final bool inverted;

  @override
  void paint(Canvas canvas, Size size) {
    final u = size.width / 100; // grille de dessin 100 × 100
    canvas.drawRRect(
      RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(28 * u)),
      Paint()..color = inverted ? Colors.white : SepsisColors.teal,
    );

    final ink = inverted ? SepsisColors.teal : Colors.white;

    final pulse = Path()
      ..moveTo(15 * u, 54 * u)
      ..lineTo(33 * u, 54 * u)
      ..lineTo(41 * u, 33 * u)
      ..lineTo(54 * u, 73 * u)
      ..lineTo(62 * u, 49 * u)
      ..lineTo(72 * u, 49 * u);
    canvas.drawPath(
      pulse,
      Paint()
        ..color = ink
        ..style = PaintingStyle.stroke
        ..strokeWidth = 7 * u
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );

    canvas.drawCircle(Offset(82 * u, 49 * u), 6 * u, Paint()..color = ink);
    canvas.drawCircle(
      Offset(82 * u, 49 * u),
      11 * u,
      Paint()
        ..color = ink.withValues(alpha: .45)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3 * u,
    );
  }

  @override
  bool shouldRepaint(_MarkPainter old) => old.inverted != inverted;
}

class SepsisCareWordmark extends StatelessWidget {
  const SepsisCareWordmark({
    super.key,
    this.fontSize = 22,
    this.onDark = false,
  });
  final double fontSize;
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final base = TextStyle(
      fontFamily: 'Poppins',
      fontSize: fontSize,
      height: 1.1,
      letterSpacing: -0.3,
    );
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: 'Sepsis',
            style: base.copyWith(
              fontWeight: FontWeight.w700,
              color: onDark ? Colors.white : SepsisColors.navy,
            ),
          ),
          TextSpan(
            text: 'Care',
            style: base.copyWith(
              fontWeight: FontWeight.w500,
              color: onDark ? SepsisColors.mint : SepsisColors.teal,
            ),
          ),
        ],
      ),
    );
  }
}

class SepsisCareLogo extends StatelessWidget {
  const SepsisCareLogo({super.key, this.compact = false, this.onDark = false});
  final bool compact;
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final size = compact ? 34.0 : 42.0;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SepsisCareMark(size: size, inverted: onDark),
        SizedBox(width: compact ? 9 : 11),
        SepsisCareWordmark(fontSize: compact ? 19 : 22, onDark: onDark),
      ],
    );
  }
}
