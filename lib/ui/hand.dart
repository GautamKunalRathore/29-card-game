import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../controller.dart';
import '../engine/cards.dart';
import '../engine/move.dart';
import 'card_back.dart';
import 'card_view.dart';
import 'theme.dart';

const _you = TableController.you;

/// Your own cards. The ones you may play stand out and can be tapped.
class Hand extends StatefulWidget {
  const Hand({super.key, required this.controller, required this.cardWidth});
  final TableController controller;
  final double cardWidth;

  static double heightFor(double cardWidth) =>
      cardWidth * (CardView.ratio + 0.29);

  @override
  State<Hand> createState() => _HandState();
}

class _HandState extends State<Hand> {
  /// The card picked by a first tap when "Tap twice to play" is on.
  PlayingCard? _picked;

  void _tap(PlayingCard card) {
    if (widget.controller.store.tapTwice && _picked != card) {
      return setState(() => _picked = card);
    }
    _picked = null;
    widget.controller.act(Move.play(card));
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller, g = c.game;
    final width = widget.cardWidth;
    final hand = sortedHand(g);
    final legal = c.yourTurn ? g.legalCards : const <PlayingCard>[];
    final playing = legal.isNotEmpty;
    final out = g.sittingOut == _you;
    // A card picked by a first tap is let go once it cannot be used.
    if (!legal.contains(_picked)) _picked = null;
    final hidden = g.bidder == _you ? g.indicator : null;
    final count = hand.length + (hidden == null ? 0 : 1);
    final lift = width * 0.16;
    final pair = c.pairInWaiting;
    return LayoutBuilder(
      builder: (context, box) {
        final room = box.maxWidth - 16;
        final step = count < 2
            ? 0.0
            : ((room - width) / (count - 1)).clamp(0.0, width * 0.92);
        final start = (box.maxWidth - width - step * (count - 1)) / 2;
        return SizedBox(
          height: Hand.heightFor(width),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              if (hidden != null)
                Positioned(
                  left: start,
                  bottom: 0,
                  child: GestureDetector(
                    onTap: c.tapTrump,
                    child: _HiddenTrump(card: hidden, width: width),
                  ),
                ),
              for (final (i, card) in hand.indexed)
                AnimatedPositioned(
                  key: ValueKey(card.id),
                  duration: const Duration(milliseconds: 180),
                  left: start + step * (i + (hidden == null ? 0 : 1)),
                  bottom: _picked == card
                      ? lift * 1.8
                      : legal.contains(card)
                      ? lift
                      : 0,
                  child: _DealIn(
                    order: i,
                    from: g.rules.place(g.dealer),
                    child: Semantics(
                      button: legal.contains(card),
                      child: GestureDetector(
                        onTap: legal.contains(card)
                            ? () => _tap(card)
                            : playing
                            ? c.tapBlocked
                            : null,
                        child: Stack(
                          children: [
                            CardView(
                              card,
                              width: width,
                              dimmed: out || playing && !legal.contains(card),
                              highlight: c.hint?.card == card || _picked == card
                                  ? Palette.us
                                  : null,
                            ),
                            if (pair && g.isPairCard(card))
                              Positioned(
                                left: width * 0.06,
                                bottom: width * 0.1,
                                child: _PairTag(width: width),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _PairTag extends StatelessWidget {
  const _PairTag({required this.width});
  final double width;

  @override
  Widget build(BuildContext context) => Container(
    padding: EdgeInsets.symmetric(
      horizontal: width * 0.07,
      vertical: width * 0.02,
    ),
    decoration: BoxDecoration(
      color: Palette.us,
      borderRadius: BorderRadius.circular(width * 0.09),
    ),
    child: Text(
      'Pair',
      textScaler: TextScaler.noScaling,
      style: TextStyle(
        fontSize: width * 0.16,
        height: 1.2,
        fontWeight: FontWeight.w800,
        color: Palette.onAccent,
      ),
    ),
  );
}

/// New cards fly in one after another from whoever is dealing.
class _DealIn extends StatelessWidget {
  const _DealIn({required this.order, required this.from, required this.child});
  final int order;

  /// The dealer's place at the table, see [Rules.place].
  final int from;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    final wait = order * 0.06;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 520),
      curve: Interval(wait, min(1, wait + 0.5), curve: Curves.easeOut),
      builder: (context, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(
          offset:
              const [
                Offset(0, 70),
                Offset(260, -120),
                Offset(0, -220),
                Offset(-260, -120),
              ][from] *
              (1 - t),
          child: child,
        ),
      ),
      child: child,
    );
  }
}

/// Your own face-down 7th card, with a corner showing what it is.
class _HiddenTrump extends StatelessWidget {
  const _HiddenTrump({required this.card, required this.width});
  final PlayingCard card;
  final double width;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: 'Your 7th card, face down, ${card.spoken}',
    excludeSemantics: true,
    child: Stack(
      children: [
        CardBack(width: width),
        Positioned(
          left: width * 0.05,
          top: width * 0.05,
          child: Container(
            width: width * 0.32,
            padding: EdgeInsets.symmetric(vertical: width * 0.03),
            decoration: BoxDecoration(
              color: Palette.card,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Column(
              children: [
                Text(
                  card.rank,
                  textScaler: TextScaler.noScaling,
                  style: TextStyle(
                    fontSize: width * 0.23,
                    height: 1.05,
                    fontWeight: FontWeight.w800,
                    color: context.look.onChip(card.suit),
                  ),
                ),
                SuitIcon(card.suit, size: width * 0.2),
              ],
            ),
          ),
        ),
      ],
    ),
  );
}
