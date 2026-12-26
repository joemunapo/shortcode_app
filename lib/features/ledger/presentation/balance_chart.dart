import 'package:flutter/material.dart';

import '../../../core/harare_time.dart';
import '../../../core/money.dart';

class BalancePoint {
  const BalancePoint(this.at, this.minor);

  final DateTime at;
  final int minor;
}

/// Balances seen in SMS, joined by dashed steps. What happened between two
/// messages is not known, so the line never slopes.
class BalanceChart extends StatelessWidget {
  const BalanceChart({
    required this.points,
    required this.height,
    required this.color,
    required this.ringColor,
    this.axisColor,
    this.gridColor,
    super.key,
  });

  final List<BalancePoint> points;
  final double height;
  final Color color;
  final Color ringColor;

  /// Axis labels are drawn only when this is set.
  final Color? axisColor;
  final Color? gridColor;

  @override
  Widget build(BuildContext context) {
    final low = points.map((p) => p.minor).reduce((a, b) => a < b ? a : b);
    final high = points.map((p) => p.minor).reduce((a, b) => a > b ? a : b);
    return Semantics(
      label:
          '${points.length} balances from SMS, from '
          '${formatMoney(points.first.minor)} to '
          '${formatMoney(points.last.minor)}. Lowest ${formatMoney(low)}, '
          'highest ${formatMoney(high)}.',
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: CustomPaint(
          painter: _StepPainter(
            points: points,
            high: high,
            color: color,
            ringColor: ringColor,
            axisColor: axisColor,
            gridColor: gridColor,
            textScaler: MediaQuery.textScalerOf(
              context,
            ).clamp(maxScaleFactor: 1.3),
          ),
        ),
      ),
    );
  }
}

class _StepPainter extends CustomPainter {
  const _StepPainter({
    required this.points,
    required this.high,
    required this.color,
    required this.ringColor,
    required this.axisColor,
    required this.gridColor,
    required this.textScaler,
  });

  final List<BalancePoint> points;
  final int high;
  final Color color;
  final Color ringColor;
  final Color? axisColor;
  final Color? gridColor;
  final TextScaler textScaler;

  /// The first round number of dollars at or above the highest balance.
  int get _top {
    var step = 100;
    while (true) {
      for (final factor in const [1, 2, 5]) {
        final top = step * factor * 4;
        if (top >= high) return top;
      }
      step *= 10;
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final hasAxis = axisColor != null;
    final area = Rect.fromLTRB(
      hasAxis ? 52 : 7,
      9,
      size.width - 9,
      size.height - (hasAxis ? 26 : 9),
    );
    final top = _top;
    final start = points.first.at.millisecondsSinceEpoch;
    final span = points.last.at.millisecondsSinceEpoch - start;

    double x(DateTime at) => span == 0
        ? area.center.dx
        : area.left + area.width * (at.millisecondsSinceEpoch - start) / span;
    double y(int minor) => area.bottom - area.height * minor / top;

    if (hasAxis) {
      final grid = Paint()
        ..color = gridColor!
        ..strokeWidth = 1;
      for (var i = 0; i <= 4; i++) {
        final value = top * i ~/ 4;
        canvas.drawLine(
          Offset(area.left, y(value)),
          Offset(area.right, y(value)),
          grid,
        );
        final label = _text('\$${value ~/ 100}');
        label.paint(
          canvas,
          Offset(area.left - 8 - label.width, y(value) - label.height / 2),
        );
      }
      final sameDay = isSameHarareDay(points.first.at, points.last.at);
      String when(DateTime at) => sameDay ? formatClock(at) : formatDay(at);
      final first = _text(when(points.first.at));
      first.paint(canvas, Offset(area.left, size.height - first.height));
      if (span > 0) {
        final last = _text(when(points.last.at));
        last.paint(
          canvas,
          Offset(area.right - last.width, size.height - last.height),
        );
      }
    }

    final path = Path()..moveTo(x(points.first.at), y(points.first.minor));
    for (var i = 1; i < points.length; i++) {
      path
        ..lineTo(x(points[i].at), y(points[i - 1].minor))
        ..lineTo(x(points[i].at), y(points[i].minor));
    }
    final line = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    for (final metric in path.computeMetrics()) {
      for (var d = 0.0; d < metric.length; d += 10) {
        canvas.drawPath(metric.extractPath(d, d + 5), line);
      }
    }
    for (final point in points) {
      final center = Offset(x(point.at), y(point.minor));
      canvas
        ..drawCircle(center, 6, Paint()..color = ringColor)
        ..drawCircle(center, 4, Paint()..color = color);
    }
  }

  TextPainter _text(String text) => TextPainter(
    text: TextSpan(
      text: text,
      style: TextStyle(color: axisColor, fontSize: 12, fontFamily: 'Roboto'),
    ),
    textDirection: TextDirection.ltr,
    textScaler: textScaler,
  )..layout();

  @override
  bool shouldRepaint(_StepPainter old) =>
      old.points != points || old.color != color || old.high != high;
}
