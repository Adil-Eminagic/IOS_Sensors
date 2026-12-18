import 'dart:math';
import 'package:flutter/cupertino.dart';
import 'sensors.dart';

const bg = Color(0xff0d1017),
    panel = Color(0xff181d28),
    muted = Color(0xffa2adbf),
    accent = Color(0xff62e1cd),
    line = Color(0xff303746);
const colors = [accent, Color(0xffad9aff), Color(0xffffb776)];
TextStyle style(
  double size, {
  Color color = CupertinoColors.white,
  FontWeight weight = FontWeight.w500,
}) => TextStyle(
  fontSize: size,
  color: color,
  fontWeight: weight,
  fontFeatures: const [FontFeature.tabularFigures()],
);
void label(Canvas canvas, String text, Offset center) {
  final p = TextPainter(
    text: TextSpan(
      text: text,
      style: style(11, color: muted),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  p.paint(canvas, center - Offset(p.width / 2, p.height / 2));
}

class Dial extends CustomPainter {
  Dial(this.pressure);
  final double pressure;
  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, 139);
    const start = pi * .81, sweep = pi * 1.38;
    final base = (pressure / 100).round() * 100;
    final fraction = (pressure - base + 50) / 100;
    Offset point(double f, double radius) =>
        center + Offset.fromDirection(start + sweep * f, radius);
    final rect = Rect.fromCircle(center: center, radius: 129);
    final brush = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6
      ..strokeCap = StrokeCap.round
      ..color = line;
    canvas.drawArc(rect, start, sweep, false, brush);
    brush.color = accent;
    canvas.drawArc(rect, start, sweep * fraction, false, brush);
    for (int i = 0; i <= 50; i++) {
      final major = i % 5 == 0;
      brush
        ..strokeWidth = major ? 2 : 1
        ..color = i / 50 <= fraction ? accent : muted.withValues(alpha: .55);
      canvas.drawLine(
        point(i / 50, 116),
        point(i / 50, major ? 104 : 111),
        brush,
      );
    }
    final dot = point(fraction, 129);
    canvas.drawCircle(dot, 8, Paint()..color = accent);
    canvas.drawCircle(dot, 4, Paint()..color = bg);
    label(canvas, '${base - 50}', point(0, 90));
    label(canvas, '${base + 50}', point(1, 90));
  }

  @override
  bool shouldRepaint(Dial old) => old.pressure != pressure;
}

class Trend extends CustomPainter {
  Trend(
    this.samples,
    this.index,
    this.seconds,
    this.digits, {
    this.archived = false,
  });
  final List<Sample> samples;
  final int index, seconds, digits;
  final bool archived;
  @override
  void paint(Canvas canvas, Size size) {
    final color = colors[index % 3];
    final width = size.width - 76, height = size.height - 30;
    final values = samples.map((s) => s.values[index]);
    final low = values.reduce(min), high = values.reduce(max);
    final pad = max(pow(10.0, -digits).toDouble(), (high - low) * .12);
    final top = high + pad, span = high - low + pad * 2;
    for (int i = 0; i < 3; i++) {
      final y = 8 + height * i / 2;
      canvas.drawLine(Offset(0, y), Offset(width, y), Paint()..color = line);
      label(
        canvas,
        (top - span * i / 2).toStringAsFixed(digits),
        Offset(width + 39, y),
      );
    }
    for (int i = 0; i <= 2; i++) {
      final s = seconds * (2 - i) ~/ 2;
      label(
        canvas,
        s == 0
            ? (archived ? 'End' : 'Now')
            : s >= 60
            ? '−${s ~/ 60}m${s % 60 == 0 ? "" : s % 60}'
            : '−${s}s',
        Offset(16 + (width - 32) * i / 2, size.height - 6),
      );
    }
    final path = Path();
    late Offset end;
    for (final sample in samples) {
      final x =
          width *
          (1 -
              samples.last.time.difference(sample.time).inMicroseconds /
                  (seconds * 1e6));
      final y = 8 + height * (top - sample.values[index]) / span;
      if (identical(sample, samples.first)) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
      end = Offset(x, y);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeJoin = StrokeJoin.round,
    );
    path
      ..lineTo(width, height + 8)
      ..lineTo(path.getBounds().left, height + 8)
      ..close();
    canvas.drawPath(
      path,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [color.withValues(alpha: .28), color.withValues(alpha: 0)],
        ).createShader(Offset.zero & size),
    );
    canvas.drawCircle(end, 8, Paint()..color = color.withValues(alpha: .18));
    canvas.drawCircle(end, 4, Paint()..color = color);
  }

  @override
  bool shouldRepaint(Trend old) => true;
}
