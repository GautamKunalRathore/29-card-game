import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../controller.dart';
import '../engine/cards.dart';
import '../engine/game.dart';
import 'card_back.dart';
import 'card_view.dart';
import 'score_board.dart';
import 'theme.dart';

const _you = TableController.you;

/// Where everything on the table goes: trump in the middle for all four to
/// see, and each player's card on their side of it.
class _Plan {
  _Plan(Size size) : wide = size.width > size.height * 1.9 {
    centre = size.center(Offset.zero);
    tile =
        Size(TrumpTile.size.width, TrumpTile.size.height) *
        (size.height * (wide ? 0.5 : 0.27) / TrumpTile.size.height).clamp(
          0.72,
          1.5,
        );
    const gap = 6.0, seat = 82.0;
    if (wide) {
      // Four cards in a row with trump between them, turned like a windmill:
      // Partner's card up, yours down, and the two others the other way.
      final width = min(
        size.height * 0.7 / CardView.ratio,
        (size.width - 2 * seat - tile.width - 6 * gap) / 4,
      ).clamp(34.0, 150.0);
      card = Size(width, width * CardView.ratio);
      final slack = max(0.0, (size.height - card.height) / 2 - 3);
      final near = tile.width / 2 + gap + width / 2;
      final far = near + gap + width;
      spots = [
        centre + Offset(near, slack),
        centre + Offset(far, -slack),
        centre - Offset(near, slack),
        centre - Offset(far, -slack),
      ];
    } else {
      // No wider than the gap between the side cards, so that none overlap.
      final width = [
        (size.height - tile.height - 2 * gap - 4) / 2 / CardView.ratio,
        (size.width - 2 * seat - tile.width - 4 * gap) / 2,
        tile.width + 2 * gap - 2,
      ].reduce(min).clamp(34.0, 130.0);
      card = Size(width, width * CardView.ratio);
      final side = Offset(tile.width / 2 + gap + width / 2, 0);
      final up = Offset(0, tile.height / 2 + gap + card.height / 2);
      spots = [centre + up, centre + side, centre - up, centre - side];
    }
    edges = [
      Offset(size.width / 2, size.height + card.height),
      Offset(size.width + card.width, centre.dy),
      Offset(size.width / 2, -card.height),
      Offset(-card.width, centre.dy),
    ];
  }

  /// Sideways there is no room for Partner's card above trump.
  final bool wide;
  late final Offset centre;
  late final Size tile, card;

  /// By place: where a played card lies, and where it comes from.
  late final List<Offset> spots, edges;
}

/// The three other players, trump, and the round in progress. Before the
/// first card is led, [question] takes the middle.
class Felt extends StatelessWidget {
  const Felt({super.key, required this.controller, this.question});
  final TableController controller;
  final Widget? question;

  @override
  Widget build(BuildContext context) =>
      LayoutBuilder(builder: (context, box) => _lay(context, box.biggest));

  Widget _lay(BuildContext context, Size size) {
    final c = controller, g = c.game;
    final plan = _Plan(size);
    final centre = plan.centre, card = plan.card, tile = plan.tile;
    final resting = c.resting;
    final trickLeft = centre.dx - tile.width / 2 - 6 - card.width;
    // Partner's name goes right of the card they play, so that both fit.
    final partnerLeft = plan.wide
        ? centre.dx - tile.width / 2 + 4
        : centre.dx + card.width / 2 + 10;
    final asking = question != null;
    // The question shows a hint itself, and so does the area below the table.
    final note =
        c.problem ?? c.notice ?? (plan.wide && !asking ? c.hint?.text : null);
    final seen = c.showingPair
        ? _Shown(
            cards: [
              PlayingCard.of(g.trump!, PlayingCard.king),
              PlayingCard.of(g.trump!, PlayingCard.queen),
            ],
            title: '${c.seats.does(g.pairSeat, 'show')} the pair',
            text: 'The bid is now ${g.goal} instead of ${g.bid}',
            color: teamColor(teamOf(g.pairSeat)),
          )
        : g.misdeal && !c.shuffling
        ? _Shown(
            cards: List.of(g.hands[g.voidSeat])..sort(PlayingCard.compare),
            title: '${c.seats.does(g.voidSeat, 'have', 'has')} no points',
            text: 'The cards are shuffled again',
            color: Palette.us,
          )
        : null;
    return Stack(
      clipBehavior: Clip.hardEdge,
      children: [
        if (asking || g.trick.isEmpty && resting == null && !plan.wide)
          Align(
            alignment: Alignment.topCenter,
            child: _Seat(controller: c, seat: 2, inline: true),
          )
        else
          Positioned(
            left: partnerLeft,
            top: plan.wide ? 1 : 6,
            child: _Seat(controller: c, seat: 2, inline: true),
          ),
        for (final seat in [3, 1])
          Align(
            alignment: Alignment(
              g.rules.place(seat) == 1 ? 1 : -1,
              plan.wide ? 0.4 : 0,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: _Seat(controller: c, seat: seat),
              ),
            ),
          ),
        if (asking)
          Positioned(
            left: 84,
            right: 84,
            top: 46,
            bottom: 0,
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (g.trumpChosen) ...[
                      SizedBox.fromSize(
                        size: tile,
                        child: TrumpTile(game: g),
                      ),
                      const SizedBox(width: 14),
                    ],
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: max(300, min(size.width - 260, 520)),
                      ),
                      child: question,
                    ),
                  ],
                ),
              ),
            ),
          )
        else if (g.trumpChosen || g.soloist >= 0)
          Positioned.fromRect(
            rect: Rect.fromCenter(
              center: centre,
              width: tile.width,
              height: tile.height,
            ),
            child: TrumpTile(game: g),
          ),
        for (final p in resting ?? g.trick)
          _TrickCard(
            key: ValueKey(p.card.id),
            from: plan.edges[g.rules.place(p.seat)],
            to: c.gathering
                ? plan.edges[g.rules.place(g.lastWinner)]
                : plan.spots[g.rules.place(p.seat)],
            size: card,
            child: CardView(
              p.card,
              width: card.width,
              highlight: resting != null && p.seat == g.lastWinner
                  ? teamColor(teamOf(p.seat))
                  : null,
            ),
          ),
        if (resting != null && !c.gathering)
          Positioned(
            left: 0,
            right: 0,
            top: centre.dy + tile.height / 2 - 30,
            child: Center(
              child: _RoundWon(game: g, seats: c.seats),
            ),
          ),
        if (seen != null)
          Positioned.fill(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: FittedBox(fit: BoxFit.scaleDown, child: seen),
              ),
            ),
          ),
        if (note != null)
          Positioned(
            left: 6,
            top: 4,
            child: _Notice(
              note,
              maxWidth: plan.wide && !asking
                  ? trickLeft - 18
                  : max(120, centre.dx - 90),
            ),
          ),
      ],
    );
  }
}

/// Trump in the middle of the table, as a card of its own: face down while it
/// is hidden from you.
class TrumpTile extends StatelessWidget {
  const TrumpTile({super.key, required this.game});
  final Game game;

  static const size = Size(66, 92);

  @override
  Widget build(BuildContext context) {
    final g = game, look = context.look;
    final yours = g.bidder == _you;
    final known = g.trump != null && (g.trumpOpen || yours);
    final note = g.soloist >= 0
        ? 'No trump'
        : g.trumpOpen
        ? 'Trump'
        : g.seventh
        ? '7th card'
        : yours
        ? 'Your secret'
        : 'Hidden';
    const width = 52.0, height = width * CardView.ratio;
    final Widget face;
    if (g.soloist >= 0) {
      face = const SizedBox(width: width, height: height);
    } else if (known) {
      face = Container(
        key: ValueKey(g.trumpOpen),
        width: width,
        height: height,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: g.trumpOpen ? Palette.card : look.soft,
          borderRadius: BorderRadius.circular(7),
          border: g.trumpOpen ? Border.all(color: Palette.us, width: 3) : null,
          boxShadow: g.trumpOpen
              ? [
                  BoxShadow(
                    color: Palette.us.withValues(alpha: 0.45),
                    blurRadius: 14,
                  ),
                ]
              : null,
        ),
        child: SuitIcon(g.trump!, size: 38),
      );
    } else {
      face = const CardBack(key: ValueKey('back'), width: width);
    }
    return Semantics(
      label: g.soloist >= 0
          ? note
          : g.trumpOpen
          ? 'Trump is ${g.trump!.label}'
          : known
          ? 'Trump is ${g.trump!.label}, known only to you'
          : 'Trump: $note',
      excludeSemantics: true,
      child: FittedBox(
        child: SizedBox.fromSize(
          size: size,
          child: Column(
            mainAxisAlignment: g.soloist >= 0
                ? MainAxisAlignment.center
                : MainAxisAlignment.spaceBetween,
            children: [
              if (g.soloist < 0)
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 350),
                  switchInCurve: Curves.easeOutBack,
                  transitionBuilder: (child, t) =>
                      ScaleTransition(scale: t, child: child),
                  child: face,
                ),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  note,
                  textScaler: TextScaler.noScaling,
                  style: const TextStyle(
                    fontSize: 13,
                    height: 1.15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Cards put on the table for everyone to see, and why.
class _Shown extends StatelessWidget {
  const _Shown({
    required this.cards,
    required this.title,
    required this.text,
    required this.color,
  });
  final List<PlayingCard> cards;
  final String title, text;
  final Color color;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 20, 12),
      decoration: BoxDecoration(
        color: context.look.deep,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color, width: 2.5),
        boxShadow: const [BoxShadow(color: Color(0x88000000), blurRadius: 18)],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final card in cards)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: CardView(card, width: 64),
            ),
          const SizedBox(width: 8),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 190),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 20,
                    height: 1.2,
                    fontWeight: FontWeight.w800,
                    color: color,
                  ),
                ),
                const SizedBox(height: 4),
                Text(text, style: const TextStyle(fontSize: 15, height: 1.3)),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

/// Who took the round and what it was worth.
class _RoundWon extends StatelessWidget {
  const _RoundWon({required this.game, required this.seats});
  final Game game;
  final Seats seats;

  @override
  Widget build(BuildContext context) {
    final seat = game.lastWinner;
    final points = roundPoints(game, game.tricks.length - 1);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: teamColor(teamOf(seat)),
        borderRadius: BorderRadius.circular(17),
        boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 6)],
      ),
      child: Text(
        '${seats.does(seat, 'take')} it'
        '${game.soloist < 0 ? '  +$points' : ''}',
        textScaler: TextScaler.noScaling,
        style: const TextStyle(
          fontSize: 16,
          height: 1.2,
          fontWeight: FontWeight.w800,
          color: Palette.onAccent,
        ),
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice(this.text, {required this.maxWidth});
  final String text;
  final double maxWidth;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Container(
      constraints: BoxConstraints(maxWidth: max(90, maxWidth)),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: Palette.us,
        borderRadius: BorderRadius.circular(12),
        boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 6)],
      ),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 14,
          height: 1.25,
          color: Palette.onAccent,
          fontWeight: FontWeight.w700,
        ),
      ),
    ),
  );
}

class _Seat extends StatelessWidget {
  const _Seat({
    required this.controller,
    required this.seat,
    this.inline = false,
  });
  final TableController controller;
  final int seat;

  /// Name beside the avatar rather than under it.
  final bool inline;

  @override
  Widget build(BuildContext context) {
    final g = controller.game, look = context.look;
    final called = controller.seats.name(seat);
    // Lit up on their turn, and while a round they won is on the table.
    final acting = controller.resting == null
        ? g.actor == seat && !controller.shuffling
        : g.lastWinner == seat;
    final color = teamColor(teamOf(seat));
    final avatar = Stack(
      clipBehavior: Clip.none,
      children: [
        AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          width: 42,
          height: 42,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: acting ? color : look.deep,
            border: Border.all(color: acting ? color : look.line, width: 2),
          ),
          child: Text(
            called.characters.first.toUpperCase(),
            textScaler: TextScaler.noScaling,
            style: TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.w800,
              color: acting ? Palette.onAccent : color,
            ),
          ),
        ),
        if (g.dealer == seat)
          const Positioned(left: -5, top: -1, child: _DealerChip()),
        if (g.bidder == seat && g.indicator != null)
          Positioned(
            right: -10,
            top: 14,
            child: Semantics(
              label: 'Has the 7th card face down',
              child: const CardBack(width: 21),
            ),
          ),
      ],
    );
    final call = g.calls[seat];
    final Widget status;
    if (g.phase == Phase.bidding) {
      status = Container(
        padding: EdgeInsets.symmetric(
          horizontal: call > 0 ? 10 : 0,
          vertical: 1,
        ),
        decoration: BoxDecoration(
          color: call > 0 ? Palette.card : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(
          call > 0
              ? 'Bid $call'
              : call < 0
              ? 'Pass'
              : acting
              ? 'Thinking'
              : ' ',
          textScaler: TextScaler.noScaling,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: call > 0 ? Palette.black : look.soft,
          ),
        ),
      );
    } else if (g.sittingOut == seat) {
      status = Text(
        'Sits out',
        textScaler: TextScaler.noScaling,
        style: TextStyle(fontSize: 13, height: 1.6, color: look.soft),
      );
    } else {
      status = _MiniFan(count: g.hands[seat].length);
    }
    final name = ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 78),
      child: Text(
        called,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        textScaler: TextScaler.noScaling,
        style: const TextStyle(
          fontSize: 13,
          height: 1.25,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
    if (inline) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          avatar,
          const SizedBox(width: 11),
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [name, status],
          ),
        ],
      );
    }
    return SizedBox(
      width: 78,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [avatar, const SizedBox(height: 2), name, status],
      ),
    );
  }
}

class _DealerChip extends StatelessWidget {
  const _DealerChip();

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Dealer',
    excludeSemantics: true,
    child: Container(
      width: 18,
      height: 18,
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        color: Palette.card,
      ),
      child: const Text(
        'D',
        textScaler: TextScaler.noScaling,
        style: TextStyle(
          fontSize: 11,
          height: 1,
          fontWeight: FontWeight.w800,
          color: Palette.black,
        ),
      ),
    ),
  );
}

/// How many cards a player still holds.
class _MiniFan extends StatelessWidget {
  const _MiniFan({required this.count});
  final int count;

  @override
  Widget build(BuildContext context) => Semantics(
    label: '$count cards',
    child: SizedBox(
      width: 14 + 6.0 * 7,
      height: 22,
      child: Stack(
        children: [
          for (var i = 0; i < count; i++)
            Positioned(
              left: 3.0 * (8 - count) + 6.0 * i,
              top: 1,
              child: const CardBack(width: 14),
            ),
        ],
      ),
    ),
  );
}

/// A played card: slides in from its player, then off to the trick's winner.
class _TrickCard extends StatelessWidget {
  const _TrickCard({
    super.key,
    required this.from,
    required this.to,
    required this.size,
    required this.child,
  });
  final Offset from, to;
  final Size size;
  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<Offset>(
    tween: Tween(begin: from, end: to),
    duration: MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 280),
    curve: Curves.easeOutCubic,
    builder: (context, at, child) => Positioned(
      left: at.dx - size.width / 2,
      top: at.dy - size.height / 2,
      child: child!,
    ),
    child: child,
  );
}
