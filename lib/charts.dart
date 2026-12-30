import 'package:material_ui/material_ui.dart';

import 'models.dart';

class LineChart extends StatelessWidget {
  final List<double> values;
  final Color color;
  const LineChart({super.key, required this.values, this.color = const Color(0xFFE0B15A)});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _LinePainter(values, color),
      child: const SizedBox.expand(),
    );
  }
}

class CandleChart extends StatelessWidget {
  final List<Candle> candles;
  const CandleChart({super.key, required this.candles});

  @override
  Widget build(BuildContext context) {
    return LineChart(values: candles.map((c) => c.close).toList());
  }
}

class _LinePainter extends CustomPainter {
  final List<double> values;
  final Color color;
  _LinePainter(this.values, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final bg = Paint()..color = const Color(0xFF152033);
    canvas.drawRRect(
      RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(12)),
      bg,
    );
    if (values.length < 2) {
      final text = TextPainter(
        text: const TextSpan(text: 'Chart will appear when prices load.', style: TextStyle(color: Color(0xFFB7C0CE))),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: size.width - 24);
      text.paint(canvas, Offset(12, size.height / 2 - 8));
      return;
    }
    final minV = values.reduce((a, b) => a < b ? a : b);
    final maxV = values.reduce((a, b) => a > b ? a : b);
    final span = (maxV - minV).abs() < 0.0000001 ? 1.0 : maxV - minV;
    final path = Path();
    for (var i = 0; i < values.length; i++) {
      final x = 12 + (size.width - 24) * (i / (values.length - 1));
      final y = size.height - 12 - ((values[i] - minV) / span) * (size.height - 24);
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4,
    );
  }

  @override
  bool shouldRepaint(covariant _LinePainter oldDelegate) => oldDelegate.values != values;
}
