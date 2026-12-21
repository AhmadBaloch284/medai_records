import 'dart:math';
import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

/// Simple line chart with an optional green "normal range" band.
class TrendChart extends StatelessWidget {
  final List<double> values;
  final List<String> labels;
  final Color color;
  final double? normalMin;
  final double? normalMax;

  const TrendChart({
    super.key,
    required this.values,
    required this.labels,
    required this.color,
    this.normalMin,
    this.normalMax,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 160,
      child: CustomPaint(
        size: Size.infinite,
        painter: _TrendPainter(values, labels, color, normalMin, normalMax),
      ),
    );
  }
}

class _TrendPainter extends CustomPainter {
  final List<double> values;
  final List<String> labels;
  final Color color;
  final double? normalMin;
  final double? normalMax;
  _TrendPainter(
      this.values, this.labels, this.color, this.normalMin, this.normalMax);

  @override
  void paint(Canvas canvas, Size size) {
    if (values.isEmpty) return;
    const bottom = 22.0, top = 8.0, side = 14.0;
    final h = size.height - bottom - top;
    final w = size.width - side * 2;

    var minV = values.reduce(min);
    var maxV = values.reduce(max);
    if (normalMin != null) minV = min(minV, normalMin!);
    if (normalMax != null) maxV = max(maxV, normalMax!);
    minV -= 5;
    maxV += 5;
    if (maxV - minV < 1) maxV = minV + 1;

    double yOf(double v) => top + h - (v - minV) / (maxV - minV) * h;

    // normal range band
    if (normalMin != null && normalMax != null) {
      canvas.drawRect(
        Rect.fromLTRB(0, yOf(normalMax!), size.width, yOf(normalMin!)),
        Paint()..color = Colors.green.withOpacity(0.10),
      );
    }

    final grid = Paint()
      ..color = Colors.grey.withOpacity(0.25)
      ..strokeWidth = 1;
    for (var i = 0; i <= 3; i++) {
      final y = top + h * i / 3;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }

    final n = values.length;
    final step = n > 1 ? w / (n - 1) : 0.0;
    final pts = [
      for (var i = 0; i < n; i++)
        Offset(n > 1 ? side + i * step : size.width / 2, yOf(values[i])),
    ];

    if (n > 1) {
      final path = Path()..moveTo(pts.first.dx, pts.first.dy);
      for (final p in pts.skip(1)) {
        path.lineTo(p.dx, p.dy);
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = color
          ..strokeWidth = 3
          ..style = PaintingStyle.stroke
          ..strokeJoin = StrokeJoin.round,
      );
    }

    for (var i = 0; i < n; i++) {
      canvas.drawCircle(pts[i], 4.5, Paint()..color = color);
      canvas.drawCircle(pts[i], 2, Paint()..color = Colors.white);

      final label = TextPainter(
        text: TextSpan(
            text: labels[i],
            style: const TextStyle(fontSize: 10.5, color: AppColors.textGrey)),
        textDirection: TextDirection.ltr,
      )..layout();
      final dx =
          (pts[i].dx - label.width / 2).clamp(0.0, size.width - label.width);
      label.paint(canvas, Offset(dx, size.height - 16));
    }
  }

  @override
  bool shouldRepaint(covariant _TrendPainter old) => true;
}
