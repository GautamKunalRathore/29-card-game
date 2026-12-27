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
    painter: _SuitPainter(suit, color ?? context.look.onChip(suit)),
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

  static const ratio = 1.42;

  final PlayingCard card;
  final double width;
  final bool dimmed;
  final Color? highlight;

  @override
  Widget build(BuildContext context) {
    final look = context.look, deck = look.deck;
    final suit = look.onCard(card.suit);
    final ink = deck.solid ? Colors.white : suit;
    final radius = BorderRadius.circular(width * 0.09);
    return Semantics(
      label: card.spoken,
      excludeSemantics: true,
      child: Container(
        width: width,
        height: width * ratio,
        foregroundDecoration: BoxDecoration(
          borderRadius: radius,
          color: dimmed ? look.deep.withValues(alpha: 0.5) : null,
          border: highlight == null
              ? Border.all(
                  color: deck.solid || deck.paper.computeLuminance() < 0.2
                      ? const Color(0x59FFFFFF)
                      : const Color(0x33000000),
                  width: 0.8,
                )
              : Border.all(color: highlight!, width: 3.5),
        ),
        decoration: BoxDecoration(
          color: deck.solid ? suit : deck.paper,
          borderRadius: radius,
          boxShadow: const [
            BoxShadow(
              color: Color(0x55000000),
              blurRadius: 5,
              offset: Offset(-1, 2),
            ),
          ],
        ),
        child: deck.large ? _large(ink) : _classic(ink, deck),
      ),
    );
  }

  Widget _corner(Color ink, double scale) => SizedBox(
    width: width * scale,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          card.rank,
          softWrap: false,
          overflow: TextOverflow.visible,
          textScaler: TextScaler.noScaling,
          style: TextStyle(
            color: ink,
            fontSize: width * scale * (card.rank == '10' ? 0.98 : 1.12),
            height: 1.08,
            letterSpacing: card.rank == '10' ? -width * scale * 0.12 : 0,
            fontWeight: FontWeight.w800,
          ),
        ),
        SuitIcon(card.suit, size: width * scale * 0.8, color: ink),
      ],
    ),
  );

  Widget _large(Color ink) => Stack(
    children: [
      Positioned(
        left: width * 0.06,
        top: width * 0.04,
        child: _corner(ink, 0.36),
      ),
      Positioned(
        right: width * 0.09,
        bottom: width * 0.1,
        child: SuitIcon(card.suit, size: width * 0.5, color: ink),
      ),
    ],
  );

  Widget _classic(Color ink, Deck deck) {
    final corner = _corner(ink, 0.235);
    return Stack(
      children: [
        if (deck.frame case final gold?)
          Positioned.fill(child: CustomPaint(painter: _FramePainter(gold))),
        Positioned.fill(child: _middle(ink, deck)),
        Positioned(left: width * 0.03, top: width * 0.03, child: corner),
        Positioned(
          right: width * 0.03,
          bottom: width * 0.03,
          child: RotatedBox(quarterTurns: 2, child: corner),
        ),
      ],
    );
  }

  /// Where the suit marks sit, as fractions of the middle of the card.
  static const _pips = {
    '7': [(0, 0), (1, 0), (.5, .25), (0, .5), (1, .5), (0, 1), (1, 1)],
    '8': [
      (0, 0),
      (1, 0),
      (.5, .25),
      (0, .5),
      (1, .5),
      (.5, .75),
      (0, 1),
      (1, 1),
    ],
    '9': [
      (0, 0),
      (1, 0),
      (0, .333),
      (1, .333),
      (.5, .5),
      (0, .667),
      (1, .667),
      (0, 1),
      (1, 1),
    ],
    '10': [
      (0, 0),
      (1, 0),
      (.5, .167),
      (0, .333),
      (1, .333),
      (0, .667),
      (1, .667),
      (.5, .833),
      (0, 1),
      (1, 1),
    ],
  };

  Widget _middle(Color ink, Deck deck) {
    if (card.rank == 'A') {
      return Center(
        child: SuitIcon(card.suit, size: width * 0.44, color: ink),
      );
    }
    final pips = _pips[card.rank];
    if (pips == null) {
      final art = Image.asset(
        'assets/cards/${card.code}.webp',
        fit: BoxFit.fill,
        filterQuality: FilterQuality.medium,
      );
      return Center(
        child: Container(
          width: width * 0.54,
          height: width * 0.87,
          foregroundDecoration: BoxDecoration(
            border: Border.all(
              color: deck.frame ?? ink.withValues(alpha: 0.7),
              width: deck.frame == null ? 0.8 : 1.4,
            ),
          ),
          child: deck.art == null
              ? art
              : ColorFiltered(colorFilter: deck.art!, child: art),
        ),
      );
    }
    final size = width * 0.2;
    final left = width * 0.29, across = width * 0.42 - size;
    final top = width * 0.14, down = width * (ratio - 0.28) - size;
    return Stack(
      children: [
        for (final (x, y) in pips)
          Positioned(
            left: left + across * x,
            top: top + down * y,
            child: RotatedBox(
              quarterTurns: y > 0.5 ? 2 : 0,
              child: SuitIcon(card.suit, size: size, color: ink),
            ),
          ),
      ],
    );
  }
}

/// A thin double border with a lotus bud at the middle of each side.
class _FramePainter extends CustomPainter {
  const _FramePainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.012
      ..color = color;
    for (final inset in [0.03, 0.055]) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTRB(
            w * inset,
            w * inset,
            w * (1 - inset),
            size.height - w * inset,
          ),
          Radius.circular(w * 0.06),
        ),
        line,
      );
    }
    final fill = Paint()..color = color;
    for (final (at, turn) in [
      (Offset(w / 2, w * 0.055), 2),
      (Offset(w / 2, size.height - w * 0.055), 0),
      (Offset(w * 0.055, size.height / 2), 1),
      (Offset(w * 0.945, size.height / 2), 3),
    ]) {
      canvas
        ..save()
        ..translate(at.dx, at.dy)
        ..rotate(turn * 1.5708)
        ..drawPath(
          Path()
            ..moveTo(-w * 0.09, 0)
            ..quadraticBezierTo(-w * 0.03, -w * 0.01, 0, -w * 0.075)
            ..quadraticBezierTo(w * 0.03, -w * 0.01, w * 0.09, 0)
            ..close(),
          fill,
        )
        ..restore();
    }
  }

  @override
  bool shouldRepaint(_FramePainter old) => old.color != color;
}
