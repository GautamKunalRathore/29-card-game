import 'package:material_ui/material_ui.dart';

import '../engine/cards.dart';
import 'theme.dart';

/// Draws a suit shape, so no font or emoji glyph is ever needed.
class SuitIcon extends StatelessWidget {
  const SuitIcon(this.suit, {super.key, this.size = 20, this.color});
  final Suit suit;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(size),
    painter: _SuitPainter(
      suit,
      color ?? (suit.isRed ? Palette.red : Palette.black),
    ),
  );
}

class _SuitPainter extends CustomPainter {
  const _SuitPainter(this.suit, this.color);
  final Suit suit;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 100, size.height / 100);
    final paint = Paint()..color = color;
    final stem = Path()
      ..moveTo(50, 55)
      ..quadraticBezierTo(50, 85, 32, 95)
      ..lineTo(68, 95)
      ..quadraticBezierTo(50, 85, 50, 55)
      ..close();
    switch (suit) {
      case Suit.hearts:
        canvas.drawPath(
          Path()
            ..moveTo(50, 92)
            ..cubicTo(20, 66, 5, 52, 5, 32)
            ..cubicTo(5, 4, 40, 2, 50, 27)
            ..cubicTo(60, 2, 95, 4, 95, 32)
            ..cubicTo(95, 52, 80, 66, 50, 92),
          paint,
        );
      case Suit.spades:
        canvas
          ..drawPath(
            Path()
              ..moveTo(50, 5)
              ..cubicTo(80, 32, 94, 44, 94, 60)
              ..cubicTo(94, 84, 62, 86, 50, 66)
              ..cubicTo(38, 86, 6, 84, 6, 60)
              ..cubicTo(6, 44, 20, 32, 50, 5),
            paint,
          )
          ..drawPath(stem, paint);
      case Suit.diamonds:
        canvas.drawPath(
          Path()
            ..moveTo(50, 4)
            ..quadraticBezierTo(66, 30, 88, 50)
            ..quadraticBezierTo(66, 70, 50, 96)
            ..quadraticBezierTo(34, 70, 12, 50)
            ..quadraticBezierTo(34, 30, 50, 4),
          paint,
        );
      case Suit.clubs:
        canvas
          ..drawCircle(const Offset(50, 27), 22, paint)
          ..drawCircle(const Offset(27, 58), 22, paint)
          ..drawCircle(const Offset(73, 58), 22, paint)
          ..drawCircle(const Offset(50, 50), 12, paint)
          ..drawPath(stem, paint);
    }
  }

  @override
  bool shouldRepaint(_SuitPainter old) =>
      old.suit != suit || old.color != color;
}

class CardView extends StatelessWidget {
  const CardView(
    this.card, {
    super.key,
    this.width = 62,
    this.dimmed = false,
    this.highlight,
  });

  final PlayingCard card;
  final double width;
  final bool dimmed;
  final Color? highlight;

  @override
  Widget build(BuildContext context) {
    final color = card.suit.isRed ? Palette.red : Palette.black;
    return Semantics(
      label: card.spoken,
      excludeSemantics: true,
      child: Container(
        width: width,
        height: width * 1.42,
        foregroundDecoration: BoxDecoration(
          borderRadius: BorderRadius.circular(width * 0.13),
          color: dimmed ? Palette.deep.withValues(alpha: 0.5) : null,
          border: highlight == null
              ? null
              : Border.all(color: highlight!, width: 3),
        ),
        decoration: BoxDecoration(
          color: Palette.card,
          borderRadius: BorderRadius.circular(width * 0.13),
          boxShadow: const [
            BoxShadow(
              color: Color(0x55000000),
              blurRadius: 5,
              offset: Offset(-1, 2),
            ),
          ],
        ),
        child: Stack(
          children: [
            Positioned(
              left: width * 0.07,
              top: width * 0.05,
              width: width * 0.42,
              child: Column(
                children: [
                  FittedBox(
                    child: Text(
                      card.rank,
                      textScaler: TextScaler.noScaling,
                      style: TextStyle(
                        color: color,
                        fontSize: width * 0.36,
                        height: 1.1,
                        letterSpacing: card.rank == '10' ? -2 : 0,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  SuitIcon(card.suit, size: width * 0.24),
                ],
              ),
            ),
            Positioned(
              right: width * 0.1,
              bottom: width * 0.12,
              child: SuitIcon(card.suit, size: width * 0.5),
            ),
          ],
        ),
      ),
    );
  }
}

class CardBack extends StatelessWidget {
  const CardBack({super.key, this.width = 62});
  final double width;

  @override
  Widget build(BuildContext context) => Container(
    width: width,
    height: width * 1.42,
    padding: EdgeInsets.all(width * 0.08),
    decoration: BoxDecoration(
      color: Palette.card,
      borderRadius: BorderRadius.circular(width * 0.13),
      boxShadow: const [
        BoxShadow(
          color: Color(0x55000000),
          blurRadius: 4,
          offset: Offset(-1, 1),
        ),
      ],
    ),
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xFFB23A55),
        borderRadius: BorderRadius.circular(width * 0.08),
      ),
      child: Center(
        child: SuitIcon(Suit.diamonds, size: width * 0.45, color: Palette.us),
      ),
    ),
  );
}
