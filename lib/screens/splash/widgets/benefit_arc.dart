import 'dart:math' as math;

import 'package:flutter/material.dart';

/// The dashed arc that joins the three benefit cards on onboarding slide 2
/// (Figma `iPhone 17 - 13`): it leaves just above the Real-time Tracking
/// card, runs behind Easy Booking and comes down just above Safe & Reliable.
///
/// The Figma arc is one circle (the dash centres fit it to 0.2px), so it is
/// drawn as the circle through three anchor points on the cards, in the
/// overlay's own coordinates. Anchoring it to the cards keeps it joined to
/// them on any screen width. Paint it *beneath* the cards: the white Easy
/// Booking card hides the part of the circle behind it.
class BenefitArc extends StatelessWidget {
  const BenefitArc({
    super.key,
    required this.start,
    required this.through,
    required this.end,
  });

  /// The overlay is kept this wide at most (left-aligned with the title):
  /// on wider screens the circle through the cards would rise over the
  /// subtitle above them.
  static const maxOverlayWidth = 420.0;

  /// Where the arc leaves the Real-time Tracking card.
  final Offset start;

  /// A point on the arc behind Easy Booking (its middle): fixes the circle.
  final Offset through;

  /// Where the arc reaches the Safe & Reliable card.
  final Offset end;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: CustomPaint(
      size: Size.infinite,
      painter: BenefitArcPainter(start: start, through: through, end: end),
    ),
  );
}

class BenefitArcPainter extends CustomPainter {
  const BenefitArcPainter({
    required this.start,
    required this.through,
    required this.end,
  });

  final Offset start;
  final Offset through;
  final Offset end;

  /// Figma: 16.5px dashes with 17px gaps, 2px thick, the brand blue.
  static const dashLength = 16.5;
  static const gapLength = 17.0;
  static const strokeWidth = 2.0;
  static const color = Color(0xCC1648FF);

  /// The circle through three points, or null when they are in a line.
  static ({Offset center, double radius})? circleThrough(
    Offset a,
    Offset b,
    Offset c,
  ) {
    final d =
        2 *
        (a.dx * (b.dy - c.dy) + b.dx * (c.dy - a.dy) + c.dx * (a.dy - b.dy));
    if (d.abs() < 1e-6) return null;
    double sq(Offset p) => p.dx * p.dx + p.dy * p.dy;
    final ux =
        (sq(a) * (b.dy - c.dy) +
            sq(b) * (c.dy - a.dy) +
            sq(c) * (a.dy - b.dy)) /
        d;
    final uy =
        (sq(a) * (c.dx - b.dx) +
            sq(b) * (a.dx - c.dx) +
            sq(c) * (b.dx - a.dx)) /
        d;
    final center = Offset(ux, uy);
    return (center: center, radius: (a - center).distance);
  }

  static double _angle(Offset p, Offset center) =>
      math.atan2(p.dy - center.dy, p.dx - center.dx);

  /// Clockwise (on screen) sweep from [from] to [to], in 0..2π.
  static double _sweep(double from, double to) {
    var sweep = to - from;
    while (sweep < 0) {
      sweep += 2 * math.pi;
    }
    return sweep % (2 * math.pi);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;
    // Round caps add half the stroke to each end of a dash.
    const drawnDash = dashLength - strokeWidth;
    final circle = circleThrough(start, through, end);
    if (circle == null) {
      _dashedLine(canvas, paint, drawnDash);
      return;
    }
    final center = circle.center;
    final radius = circle.radius;
    final a0 = _angle(start, center);
    // The arc runs start → through → end: clockwise or anticlockwise,
    // whichever passes through the middle point.
    var sweep = _sweep(a0, _angle(end, center));
    final throughSweep = _sweep(a0, _angle(through, center));
    if (throughSweep > sweep) sweep -= 2 * math.pi;
    final direction = sweep >= 0 ? 1.0 : -1.0;
    final length = sweep.abs() * radius;
    final rect = Rect.fromCircle(center: center, radius: radius);
    for (var at = 0.0; at < length; at += dashLength + gapLength) {
      final dash = math.min(drawnDash, length - at);
      canvas.drawArc(
        rect,
        a0 + direction * (at + strokeWidth / 2) / radius,
        direction * dash / radius,
        false,
        paint,
      );
    }
  }

  void _dashedLine(Canvas canvas, Paint paint, double drawnDash) {
    final length = (end - start).distance;
    final unit = (end - start) / length;
    for (var at = 0.0; at < length; at += dashLength + gapLength) {
      canvas.drawLine(
        start + unit * (at + strokeWidth / 2),
        start + unit * math.min(at + strokeWidth / 2 + drawnDash, length),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(BenefitArcPainter old) =>
      old.start != start || old.through != through || old.end != end;
}
