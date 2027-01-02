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

/// Where everything on the table goes. Each thing has a place of its own, so
/// that nothing covers anything else.
class _Plan {
  _Plan(Size size, {required this.wide}) {
    final middle = size.width / 2;
    const margin = 4.0;
    if (wide) {
      // A small cross, each card in front of its player. It is as high as the
      // table, so Partner sits beside their card and not above it.
      final width = min(
        (size.height - 2 - gap) / 2 / CardView.ratio,
        (size.width - 2 * seatWidth - 6 * gap) / 3,
      ).clamp(34.0, 150.0);
      card = Size(width, width * CardView.ratio);
      final y = size.height / 2, up = (card.height + gap) / 2;
      final step = width + 2 * gap;
      spots = [
        Offset(middle, y + up),
        Offset(middle + step, y),
        Offset(middle, y - up),
        Offset(middle - step, y),
      ];
      sides = max(0, y - seatHeight / 2);
      // The corners of the cross are free, above and below the side players.
      final top = max(0.0, y - up - card.height / 2);
      final bottom = min(sides, y - card.height / 2) - 1;
      final edge = middle - width / 2 - 2 * gap;
      strip = Rect.fromLTRB(6, top, edge, max(top + 24, bottom));
      final high = min(partnerHeight, strip.height);
      partner = Rect.fromLTWH(
        edge - _Seat.inlineWidth,
        strip.center.dy - high / 2,
        _Seat.inlineWidth,
        high,
      );
    } else {
      // The same cross, with every player above it or above their card.
      final width = [
        (size.height - partnerHeight - gap) / 2 / CardView.ratio,
        (size.width - 2 * margin - 4 * gap) / 3,
        size.width * 0.205,
      ].reduce(min).clamp(34.0, 150.0);
      card = Size(width, width * CardView.ratio);
      final used = partnerHeight + 2 * card.height + gap;
      final top = max(0.0, (size.height - used) / 2);
      final step = width + 2 * gap;
      final y = top + partnerHeight + card.height + gap / 2;
      sides = max(0, y - card.height / 2 - gap - seatHeight);
      final low = sides + seatHeight + gap + card.height / 2;
      spots = [
        Offset(middle, top + used - card.height / 2),
        Offset(middle + step, low),
        Offset(middle, top + partnerHeight + card.height / 2),
        Offset(middle - step, low),
      ];
      partner = Rect.fromLTWH(
        middle - _Seat.inlineWidth / 2,
        top,
        _Seat.inlineWidth,
        partnerHeight,
      );
      strip = Rect.fromLTRB(6, top, partner.left - 8, top + partnerHeight);
    }
    edges = [
      Offset(middle, size.height + card.height),
      Offset(size.width + card.width, spots[1].dy),
      Offset(spots[2].dx, -card.height),
      Offset(-card.width, spots[3].dy),
    ];
  }

  static const gap = 6.0, partnerHeight = 48.0;
  static const seatWidth = 82.0, seatHeight = 84.0;

  final bool wide;
  late final Size card;

  /// Partner's seat, and the top of the seats at the sides.
  late final Rect partner;
  late final double sides;

  /// Free space at the top left. There is as much on the right, and below.
  late final Rect strip;

  /// By place: where a played card lies, and where it comes from.
  late final List<Offset> spots, edges;
}

/// The three other players and the round in progress. Before the first card
/// is led, [question] takes the middle.
class Felt extends StatelessWidget {
  const Felt({
    super.key,
    required this.controller,
    this.question,
    this.sideways = false,
  });
  final TableController controller;

  /// Whether announcements belong here. Upright they have a place of their
  /// own above and below the table.
  final bool sideways;
  final Widget? question;

  @override
  Widget build(BuildContext context) =>
      LayoutBuilder(builder: (context, box) => _lay(context, box.biggest));

  Widget _lay(BuildContext context, Size size) {
    final c = controller, g = c.game;
    final plan = _Plan(size, wide: sideways || size.width > size.height * 1.9);
    final card = plan.card;
    final resting = c.resting;
    // The middle is taken by a question or by somebody's cards.
    final taken = question != null || plan.wide && g.misdeal;
    final partner = !taken
        ? plan.partner
        : Rect.fromLTWH(
            (size.width - _Seat.inlineWidth) / 2,
            0,
            _Seat.inlineWidth,
            _Plan.partnerHeight,
          );
    final strip = plan.strip;
    final across = Rect.fromLTRB(
      size.width - strip.right,
      strip.top,
      size.width - strip.left,
      strip.bottom,
    );
    // A hint is given where the question is, if that is here too.
    final note = !sideways
        ? null
        : question == null
        ? c.message
        : c.problem ?? c.notice;
    final beneath = Rect.fromLTRB(
      strip.left,
      size.height - strip.bottom,
      strip.right,
      size.height - strip.top,
    );
    final noteAt = taken
        ? Rect.fromLTRB(
            6,
            0,
            partner.left - 8,
            min(_Plan.partnerHeight, plan.sides) - 2,
          )
        : beneath;
    final leading = resting == null && g.trick.length > 1
        ? g.winning(g.trick).seat
        : -1;
    final calm = MediaQuery.disableAnimationsOf(context);
    return Stack(
      clipBehavior: Clip.hardEdge,
      children: [
        AnimatedPositioned.fromRect(
          duration: calm ? Duration.zero : const Duration(milliseconds: 250),
          curve: Curves.easeOutCubic,
          rect: partner,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: _Seat(controller: c, seat: 2, inline: true),
          ),
        ),
        for (final seat in [3, 1])
          Positioned(
            left: g.rules.place(seat) == 3 ? 3 : null,
            right: g.rules.place(seat) == 3 ? null : 3,
            top: plan.sides,
            height: min(_Plan.seatHeight, size.height),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: _Seat(controller: c, seat: seat),
            ),
          ),
        if (question case final question?)
          Positioned(
            left: 84,
            right: 84,
            top: 46,
            bottom: 0,
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: max(300, min(size.width - 170, 560)),
                  ),
                  child: question,
                ),
              ),
            ),
          ),
        // Where the cards still to come will lie.
        if (resting == null && question == null && g.phase == Phase.playing)
          for (var seat = 0; seat < 4; seat++)
            if (seat != g.sittingOut && g.trick.every((p) => p.seat != seat))
              Positioned.fromRect(
                rect: Rect.fromCenter(
                  center: plan.spots[g.rules.place(seat)],
                  width: card.width,
                  height: card.height,
                ),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(card.width * 0.09),
                    border: Border.all(
                      color: context.look.line.withValues(
                        alpha: seat == g.actor ? 0.9 : 0.4,
                      ),
                      width: seat == g.actor ? 2 : 1,
                    ),
                  ),
                ),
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
              // Who has the round, or who would if it ended now.
              highlight: p.seat == (resting == null ? leading : g.lastWinner)
                  ? teamColor(teamOf(p.seat))
                  : null,
            ),
          ),
        if (sideways && !c.gathering)
          Positioned.fromRect(
            rect: across,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: resting != null
                  ? RoundWon(controller: c)
                  : Shown.wanted(c)
                  ? Shown(controller: c, low: true)
                  : null,
            ),
          ),
        if (note != null)
          Positioned.fromRect(
            rect: noteAt,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: noteAt == beneath
                  ? Alignment.centerRight
                  : Alignment.centerLeft,
              child: Notice(note, maxWidth: noteAt.width),
            ),
          ),
        if (g.misdeal && !c.shuffling)
          Positioned(
            left: plan.wide ? _Plan.seatWidth + 4 : 8,
            right: plan.wide ? _Plan.seatWidth + 4 : 8,
            top: plan.wide
                ? _Plan.partnerHeight
                : plan.sides + _Plan.seatHeight + _Plan.gap,
            bottom: 2,
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: _Misdeal(controller: c),
              ),
            ),
          ),
      ],
    );
  }
}

/// The trump suit as a card of its own.
class TrumpFace extends StatelessWidget {
  const TrumpFace(
    this.suit, {
    super.key,
    required this.width,
    this.open = true,
  });
  final Suit suit;
  final double width;

  /// Whether everybody can see it.
  final bool open;

  @override
  Widget build(BuildContext context) => Container(
    width: width,
    height: width * CardView.ratio,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: open ? Palette.card : context.look.soft,
      borderRadius: BorderRadius.circular(width * 0.13),
      border: open ? Border.all(color: Palette.us, width: 3) : null,
      boxShadow: open
          ? [
              BoxShadow(
                color: Palette.us.withValues(alpha: 0.45),
                blurRadius: 14,
              ),
            ]
          : null,
    ),
    child: SuitIcon(suit, size: width * 0.73),
  );
}

/// Trump, in a corner of its own: face down while it is hidden from you. Tap
/// it to show it to everybody when you may.
class TrumpTile extends StatelessWidget {
  const TrumpTile({super.key, required this.controller});
  final TableController controller;

  static const size = Size(66, 92);

  /// Whether there is anything to say about trump yet.
  static bool wanted(Game g) => g.trumpChosen || g.soloist >= 0;

  @override
  Widget build(BuildContext context) {
    final c = controller, g = c.game;
    final alone = g.soloist >= 0, may = c.mayShowTrump;
    final yours = g.bidder == _you;
    final known = g.trump != null && (g.trumpOpen || yours);
    final note = alone
        ? 'No trump'
        : g.trumpOpen
        ? 'Trump'
        : may
        ? 'Tap to show'
        : g.seventh
        ? '7th card'
        : yours
        ? 'Your secret'
        : 'Hidden';
    const width = 52.0;
    final face = known
        ? TrumpFace(
            key: ValueKey(g.trumpOpen),
            g.trump!,
            width: width,
            open: g.trumpOpen,
          )
        : const CardBack(key: ValueKey('back'), width: width);
    return Semantics(
      button: true,
      onTap: c.tapTrump,
      label: alone
          ? note
          : g.trumpOpen
          ? 'Trump is ${g.trump!.label}'
          : known
          ? 'Trump is ${g.trump!.label}, known only to you'
                '${may ? '. Tap to show it' : ''}'
          : 'Trump: $note',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: c.tapTrump,
        child: FittedBox(
          child: SizedBox.fromSize(
            size: size,
            child: Column(
              mainAxisAlignment: alone
                  ? MainAxisAlignment.center
                  : MainAxisAlignment.spaceBetween,
              children: [
                if (!alone)
                  DecoratedBox(
                    position: DecorationPosition.foreground,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(8),
                      border: may
                          ? Border.all(color: Palette.us, width: 4)
                          : null,
                    ),
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 350),
                      switchInCurve: Curves.easeOutBack,
                      transitionBuilder: (child, t) =>
                          ScaleTransition(scale: t, child: child),
                      child: face,
                    ),
                  ),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    note,
                    textScaler: TextScaler.noScaling,
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.15,
                      fontWeight: FontWeight.w700,
                      color: may ? Palette.us : null,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Trump or a pair that somebody has just shown. Play waits until everybody
/// has seen it.
class Shown extends StatelessWidget {
  const Shown({super.key, required this.controller, this.low = false});
  final TableController controller;

  /// Sideways it has to fit beside Partner.
  final bool low;

  /// Whether there is anything to see, once a finished round is off the table.
  static bool wanted(TableController c) =>
      c.resting == null &&
      c.game.trump != null &&
      (c.showingPair || c.showingTrump);

  @override
  Widget build(BuildContext context) {
    final c = controller, g = c.game, trump = g.trump!;
    final width = low ? 27.0 : 50.0;
    if (c.showingPair && !c.showingTrump) {
      return _panel(
        context,
        cards: [
          for (final rank in [PlayingCard.king, PlayingCard.queen])
            CardView(PlayingCard.of(trump, rank), width: width),
        ],
        title: '${c.seats.does(g.pairSeat, 'show')} the pair',
        text: 'The bid is now ${g.goal} instead of ${g.bid}',
        color: teamColor(teamOf(g.pairSeat)),
      );
    }
    final seventh = g.shownIndicator, by = c.trumpShownBy;
    return _panel(
      context,
      cards: [
        if (seventh != null)
          CardView(seventh, width: width)
        else
          TrumpFace(trump, width: width),
      ],
      title: 'Trump is ${trump.label}',
      text: [
        by >= 0 ? '${c.seats.does(by, 'show')} it.' : 'Nobody showed it.',
        if (seventh != null)
          '${g.bidder == _you ? 'Your' : "${c.seats.name(g.bidder)}'s"} '
              '7th card was the ${seventh.spoken}'
        else if (by < 0)
          'It counts for the last round',
      ].join(' '),
      color: Palette.us,
    );
  }

  Widget _panel(
    BuildContext context, {
    required List<Widget> cards,
    required String title,
    required String text,
    required Color color,
  }) => Semantics(
    liveRegion: true,
    child: Container(
      padding: low
          ? const EdgeInsets.fromLTRB(5, 2, 12, 2)
          : const EdgeInsets.fromLTRB(10, 8, 14, 8),
      decoration: BoxDecoration(
        color: context.look.deep,
        borderRadius: BorderRadius.circular(low ? 9 : 14),
        border: Border.all(color: color, width: 2),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final card in cards)
            Padding(padding: const EdgeInsets.only(right: 4), child: card),
          const SizedBox(width: 6),
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: low ? 420 : 170),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: low ? 16 : 18,
                    height: 1.2,
                    fontWeight: FontWeight.w800,
                    color: color,
                  ),
                ),
                if (!low) const SizedBox(height: 2),
                Text(
                  text,
                  style: TextStyle(fontSize: low ? 13 : 14, height: 1.25),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

/// The hand because of which the cards are dealt again.
class _Misdeal extends StatelessWidget {
  const _Misdeal({required this.controller});
  final TableController controller;

  @override
  Widget build(BuildContext context) {
    final c = controller, g = c.game;
    return Semantics(
      liveRegion: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '${c.seats.does(g.voidSeat, 'have', 'has')} no points',
            style: const TextStyle(
              fontSize: 22,
              height: 1.2,
              fontWeight: FontWeight.w800,
              color: Palette.us,
            ),
          ),
          const Text(
            'The cards are shuffled again',
            style: TextStyle(fontSize: 16, height: 1.3),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final card in List.of(
                g.hands[g.voidSeat],
              )..sort(PlayingCard.compare))
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: CardView(card, width: 60),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Who took the round and what it was worth.
class RoundWon extends StatelessWidget {
  const RoundWon({super.key, required this.controller});
  final TableController controller;

  @override
  Widget build(BuildContext context) {
    final game = controller.game, seats = controller.seats;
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

/// Something that has just happened, or that keeps the game from going on.
class Notice extends StatelessWidget {
  const Notice(this.text, {super.key, required this.maxWidth});
  final String text;
  final double maxWidth;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Container(
      constraints: BoxConstraints(maxWidth: max(90, maxWidth)),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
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

  static const inlineWidth = 138.0;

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
          // The 7th card may stick out beside the avatar.
          const SizedBox(width: 16),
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
