import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../store.dart';
import 'card_view.dart';
import 'theme.dart';

class CardBack extends StatelessWidget {
  const CardBack({super.key, this.width = 62, this.style, this.color});
  final double width;

  /// Default to the chosen card back.
  final BackStyle? style;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final look = context.look;
    // Tiny backs show how many cards are held; a pattern would only be noise.
    final tiny = width < 30;
    return Container(
      width: width,
      height: width * CardView.ratio,
      padding: EdgeInsets.all(width * 0.07),
      decoration: BoxDecoration(
        color: Palette.card,
        borderRadius: BorderRadius.circular(width * 0.09),
        boxShadow: const [
          BoxShadow(
            color: Color(0x55000000),
            blurRadius: 3,
            offset: Offset(-1, 1),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(width * 0.05),
        child: CustomPaint(
          painter: _BackPainter(
            color ?? look.back,
            tiny ? null : style ?? look.backStyle,
          ),
        ),
      ),
    );
  }
}

class _BackPainter extends CustomPainter {
  const _BackPainter(this.color, this.style);
  final Color color;
  final BackStyle? style;

  static const _gold = Color(0xFFF2CF7A);
  static const _white = Color(0xB3FFFFFF);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = color);
    switch (style) {
      case null:
        break;
      case BackStyle.lattice:
        _lattice(canvas, size);
      case BackStyle.mandala:
        _mandala(canvas, size);
      case BackStyle.peacock:
        _peacock(canvas, size);
      case BackStyle.jali:
        _jali(canvas, size);
      case BackStyle.sunburst:
        _sunburst(canvas, size);
      case BackStyle.twentyNine:
        _twentyNine(canvas, size);
    }
  }

  Paint _line(Size size, Color c, [double weight = 0.018]) => Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = size.width * weight
    ..color = c;

  void _border(Canvas canvas, Size size, Color c) {
    final inset = size.width * 0.06;
    canvas.drawRect(
      Rect.fromLTRB(inset, inset, size.width - inset, size.height - inset),
      _line(size, c, 0.02),
    );
  }

  void _lattice(Canvas canvas, Size size) {
    final line = _line(size, const Color(0x70FFFFFF), 0.03);
    final step = size.width / 4;
    for (var x = -size.height; x < size.width + size.height; x += step) {
      canvas
        ..drawLine(Offset(x, 0), Offset(x + size.height, size.height), line)
        ..drawLine(Offset(x, 0), Offset(x - size.height, size.height), line);
    }
  }

  /// Rings of petals, like a rangoli.
  void _mandala(Canvas canvas, Size size) {
    _border(canvas, size, _gold);
    final w = size.width;
    canvas
      ..save()
      ..translate(w / 2, size.height / 2);
    for (final (count, from, to, spread, c) in [
      (16, 0.30, 0.42, 0.055, _white),
      (12, 0.19, 0.33, 0.06, _gold),
      (8, 0.07, 0.21, 0.055, _white),
    ]) {
      for (var i = 0; i < count; i++) {
        canvas
          ..save()
          ..rotate(2 * pi * i / count);
        canvas
          ..drawPath(
            Path()
              ..moveTo(0, -from * w)
              ..quadraticBezierTo(spread * w, -(from + to) / 2 * w, 0, -to * w)
              ..quadraticBezierTo(
                -spread * w,
                -(from + to) / 2 * w,
                0,
                -from * w,
              ),
            _line(size, c, 0.014),
          )
          ..restore();
      }
    }
    canvas.drawCircle(Offset.zero, w * 0.05, Paint()..color = _gold);
    canvas.restore();
    // Quarter flowers in the corners.
    for (final corner in [
      Offset.zero,
      Offset(w, 0),
      Offset(0, size.height),
      Offset(w, size.height),
    ]) {
      canvas
        ..drawCircle(corner, w * 0.2, _line(size, _gold, 0.014))
        ..drawCircle(corner, w * 0.14, _line(size, _white, 0.014));
    }
  }

  /// Overlapping feathers, each with an eye.
  void _peacock(Canvas canvas, Size size) {
    final r = size.width / 6;
    var row = 0;
    for (var y = size.height + r; y > -r; y -= r * 0.95, row++) {
      for (var x = row.isOdd ? 0.0 : r; x < size.width + r; x += r * 2) {
        final at = Offset(x, y);
        canvas
          ..drawCircle(at, r, Paint()..color = color)
          ..drawCircle(at, r, _line(size, _white, 0.014))
          ..drawCircle(
            at.translate(0, -r * 0.35),
            r * 0.42,
            _line(size, _gold, 0.016),
          )
          ..drawCircle(
            at.translate(0, -r * 0.35),
            r * 0.17,
            Paint()..color = _gold,
          );
      }
    }
  }

  /// Eight-pointed stars, as in carved stone screens.
  void _jali(Canvas canvas, Size size) {
    final cell = size.width / 3;
    final rows = (size.height / cell).ceil();
    final top = (size.height - rows * cell) / 2;
    final line = _line(size, _white, 0.018);
    for (var r = 0; r < rows; r++) {
      for (var c = 0; c < 3; c++) {
        canvas
          ..save()
          ..translate(cell * (c + 0.5), top + cell * (r + 0.5));
        final square = Rect.fromCircle(center: Offset.zero, radius: cell * .34);
        canvas
          ..drawRect(square, line)
          ..rotate(pi / 4)
          ..drawRect(square, line)
          ..drawCircle(Offset.zero, cell * 0.12, Paint()..color = _gold)
          ..restore();
      }
    }
  }

  void _sunburst(Canvas canvas, Size size) {
    final centre = size.center(Offset.zero);
    final reach = size.height;
    const rays = 24;
    for (var i = 0; i < rays; i++) {
      final a = 2 * pi * i / rays, b = a + pi / rays;
      canvas.drawPath(
        Path()
          ..moveTo(centre.dx, centre.dy)
          ..lineTo(centre.dx + reach * cos(a), centre.dy + reach * sin(a))
          ..lineTo(centre.dx + reach * cos(b), centre.dy + reach * sin(b))
          ..close(),
        Paint()..color = const Color(0x3DFFFFFF),
      );
    }
    canvas
      ..drawCircle(centre, size.width * 0.21, Paint()..color = color)
      ..drawCircle(centre, size.width * 0.21, _line(size, _gold, 0.03))
      ..drawPath(
        Path()
          ..moveTo(centre.dx, centre.dy - size.width * 0.13)
          ..lineTo(centre.dx + size.width * 0.09, centre.dy)
          ..lineTo(centre.dx, centre.dy + size.width * 0.13)
          ..lineTo(centre.dx - size.width * 0.09, centre.dy)
          ..close(),
        Paint()..color = _gold,
      );
    _border(canvas, size, _gold);
  }

  void _twentyNine(Canvas canvas, Size size) {
    _border(canvas, size, _gold);
    final text = TextPainter(
      text: TextSpan(
        text: '29',
        style: TextStyle(
          fontFamily: 'PlusJakartaSans',
          fontWeight: FontWeight.w800,
          fontSize: size.width * 0.42,
          height: 1,
          letterSpacing: -size.width * 0.02,
          color: _gold,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    // Reads the same from both ends of the table.
    for (final turn in [0.0, pi]) {
      canvas
        ..save()
        ..translate(size.width / 2, size.height / 2)
        ..rotate(turn);
      text.paint(canvas, Offset(-text.width / 2, -size.height * 0.36));
      canvas.restore();
    }
    final y = size.height / 2;
    canvas.drawLine(
      Offset(size.width * 0.2, y),
      Offset(size.width * 0.8, y),
      _line(size, _white, 0.014),
    );
    text.dispose();
  }

  @override
  bool shouldRepaint(_BackPainter old) =>
      old.color != color || old.style != style;
}
