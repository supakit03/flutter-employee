import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// BizCore's loading ring, the same as on the web: a pale track with a round-ended
/// arc that turns while it grows and shrinks. It stands still for people who asked
/// their phone for less motion.
///
/// The plain ring is for a page or panel that loads. It waits a moment before it
/// shows, so what opens at once doesn't flash it. [LoadingRing.small] goes inside
/// buttons and rows, and shows right away.
class LoadingRing extends StatefulWidget {
  const LoadingRing({required this.label, super.key}) : size = 40, _waits = true;

  const LoadingRing.small({required this.label, this.size = 22, super.key}) : _waits = false;

  /// What a screen reader says.
  final String label;
  final double size;
  final bool _waits;

  @override
  State<LoadingRing> createState() => _LoadingRingState();
}

class _LoadingRingState extends State<LoadingRing> with SingleTickerProviderStateMixin {
  /// One breath of the arc, in which the ring turns twice.
  late final _breath = AnimationController(vsync: this, duration: const Duration(milliseconds: 1800));
  var _still = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = MediaQuery.disableAnimationsOf(context);
    if (_still) {
      _breath.stop();
    } else if (!_breath.isAnimating) {
      _breath.repeat();
    }
  }

  @override
  void dispose() {
    _breath.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ring = RepaintBoundary(
      child: CustomPaint(
        size: Size.square(widget.size),
        painter: _RingPainter(_breath, Palette.of(context).link, still: _still),
      ),
    );
    return Semantics(
      label: widget.label,
      child: widget._waits && !_still
          ? TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: 1),
              duration: const Duration(milliseconds: 350),
              curve: const Interval(3 / 7, 1, curve: Curves.easeOut),
              builder: (_, shown, child) => Opacity(opacity: shown, child: child),
              child: ring,
            )
          : ring,
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.breath, this.color, {required this.still}) : super(repaint: breath);

  final Animation<double> breath;
  final Color color;
  final bool still;

  @override
  void paint(Canvas canvas, Size size) {
    final width = size.width * 5 / 48;
    final box = (Offset.zero & size).deflate(width / 2 + size.width / 48);
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round;
    final turn = still ? 0.0 : breath.value * 2;
    // From a fifth of the ring to two thirds and back.
    final length = still ? 0.3 : 0.2 + 0.45 * (1 - math.cos(breath.value * 2 * math.pi)) / 2;
    canvas
      ..drawOval(box, pen..color = color.withValues(alpha: 0.15))
      ..drawArc(box, (turn - 0.25) * 2 * math.pi, length * 2 * math.pi, false, pen..color = color);
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.color != color || old.still != still;
}
