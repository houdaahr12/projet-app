import 'package:flutter/material.dart';
import 'package:mobile/core/theme/colors.dart';

/// Apparition douce : fondu + léger glissement vers le haut (une seule fois).
class FadeSlideIn extends StatelessWidget {
  const FadeSlideIn({
    super.key,
    required this.child,
    this.delay = Duration.zero,
    this.duration = const Duration(milliseconds: 420),
    this.dy = 14,
  });

  final Widget child;
  final Duration delay;
  final Duration duration;
  final double dy;

  @override
  Widget build(BuildContext context) {
    final total = duration + delay;
    final start = delay.inMilliseconds / total.inMilliseconds;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: total,
      curve: Interval(start, 1, curve: Curves.easeOutCubic),
      builder: (context, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(offset: Offset(0, (1 - t) * dy), child: child),
      ),
      child: child,
    );
  }
}

/// Point « en direct » : un anneau qui s'élargit en boucle.
class PulseDot extends StatefulWidget {
  const PulseDot({
    super.key,
    required this.color,
    this.size = 8,
    this.active = true,
  });

  final Color color;
  final double size;
  final bool active;

  @override
  State<PulseDot> createState() => _PulseDotState();
}

class _PulseDotState extends State<PulseDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );

  @override
  void initState() {
    super.initState();
    if (widget.active) _c.repeat();
  }

  @override
  void didUpdateWidget(covariant PulseDot old) {
    super.didUpdateWidget(old);
    if (widget.active && !_c.isAnimating) _c.repeat();
    if (!widget.active && _c.isAnimating) _c.stop();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.size;
    return SizedBox(
      width: s * 2.4,
      height: s * 2.4,
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          final t = widget.active ? _c.value : 0.0;
          final ring = s + s * 1.4 * t;
          return Stack(
            alignment: Alignment.center,
            children: [
              Container(
                width: ring,
                height: ring,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: widget.color.withValues(alpha: .35 * (1 - t)),
                ),
              ),
              Container(
                width: s,
                height: s,
                decoration:
                    BoxDecoration(shape: BoxShape.circle, color: widget.color),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Nombre qui monte jusqu'à sa valeur (et glisse vers la nouvelle valeur).
class CountUp extends StatelessWidget {
  const CountUp({super.key, required this.value, this.style});

  final int value;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<int>(
        tween: IntTween(begin: 0, end: value),
        duration: const Duration(milliseconds: 600),
        curve: Curves.easeOutCubic,
        builder: (context, v, _) => Text('$v', style: style),
      );
}

/// Tracé ECG très discret pour les fonds sombres (login, bannière admin).
class PulseBackdrop extends StatelessWidget {
  const PulseBackdrop({
  super.key,
  this.yFactor = .5,
  this.amplitude = 34,
  this.color,
});

final double yFactor;
final double amplitude;
final Color? color;

@override
Widget build(BuildContext context) => IgnorePointer(
      child: CustomPaint(
        size: Size.infinite,
        painter: _PulsePainter(
          color ?? SepsisColors.mint.withValues(alpha: .14),
          yFactor,
          amplitude,
        ),
      ),
    );
}

class _PulsePainter extends CustomPainter {
  _PulsePainter(this.color, this.yFactor, this.amplitude);
  final Color color;
  final double yFactor;
  final double amplitude;

  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height * yFactor;
    final a = amplitude;
    final path = Path()..moveTo(0, y);
    var x = 0.0;
    while (x < size.width) {
      path
        ..lineTo(x + 70, y)
        ..lineTo(x + 84, y - a * .25)
        ..lineTo(x + 98, y)
        ..lineTo(x + 118, y)
        ..lineTo(x + 130, y + a * .3)
        ..lineTo(x + 146, y - a)
        ..lineTo(x + 164, y + a * .55)
        ..lineTo(x + 178, y)
        ..lineTo(x + 260, y);
      x += 260;
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_PulsePainter old) =>
      old.color != color || old.yFactor != yFactor || old.amplitude != amplitude;
}