import 'package:material_ui/material_ui.dart';

import '../controller.dart';
import '../engine/cards.dart';
import '../engine/game.dart';
import 'card_view.dart';
import 'theme.dart';

String teamName(int team) => team == 0 ? 'Us' : 'Them';
String signed(int n) => n > 0 ? '+$n' : '$n'.replaceFirst('-', '−');

/// A team's match score the way it is kept at a table: a six of hearts whose
/// pips light up for points won, or a six of spades for points lost.
class SixCard extends StatelessWidget {
  const SixCard({
    super.key,
    required this.score,
    required this.target,
    required this.width,
    this.from,
  });
  final int score, target;
  final double width;

  static String describe(int score, int target) => score == 0
      ? 'No hearts or spades yet'
      : '${score.abs()} of $target ${score > 0 ? 'hearts' : 'black spades'}';

  /// Score to start from, to show what the last hand changed.
  final int? from;

  @override
  Widget build(BuildContext context) => Semantics(
    label: describe(score, target),
    excludeSemantics: true,
    child: TweenAnimationBuilder<double>(
      tween: Tween(begin: (from ?? score).toDouble(), end: score.toDouble()),
      duration: MediaQuery.disableAnimationsOf(context) || from == score
          ? Duration.zero
          : const Duration(milliseconds: 1100),
      curve: const Interval(0.25, 1, curve: Curves.easeInOut),
      builder: (context, value, _) => _card(value),
    ),
  );

  Widget _card(double value) {
    final suit = value < 0 || (value == 0 && score < 0)
        ? Suit.spades
        : Suit.hearts;
    const deck = Deck();
    final ink = deck.suitColor(suit, four: false);
    final height = width * CardView.ratio;
    final columns = target > 3 ? 2 : 1;
    final rows = (target / columns).ceil();
    final pip = width * 0.27;
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: Palette.card,
        borderRadius: BorderRadius.circular(width * 0.1),
        boxShadow: const [
          BoxShadow(
            color: Color(0x55000000),
            blurRadius: 4,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Stack(
        children: [
          for (var i = 0; i < target; i++)
            Positioned(
              left:
                  width * (columns == 1 ? 0.5 : (i.isEven ? 0.3 : 0.7)) -
                  pip / 2,
              top:
                  height * (0.19 + 0.31 * (i ~/ columns) * 2 / (rows - 1)) -
                  pip / 2,
              child: _pip(suit, ink, pip, (value.abs() - i).clamp(0.0, 1.0)),
            ),
        ],
      ),
    );
  }

  Widget _pip(Suit suit, Color ink, double size, double lit) => Stack(
    children: [
      SuitIcon(suit, size: size, color: const Color(0x1F1C2438)),
      if (lit > 0)
        Transform.scale(
          scale: 0.4 + 0.6 * lit,
          child: SuitIcon(suit, size: size, color: ink),
        ),
    ],
  );
}

/// What both sides have, along the top of the table: match score, points of
/// this hand, the bid, and who took each round.
class ScoreBoard extends StatelessWidget {
  const ScoreBoard({
    super.key,
    required this.game,
    required this.seats,
    required this.onScores,
    required this.onRounds,
    required this.oneLine,
  });
  final Game game;
  final Seats seats;
  final VoidCallback onScores, onRounds;

  /// Everything side by side for a wide screen. Otherwise the rounds go
  /// below, and the bid is left to the caller.
  final bool oneLine;

  static const _strip = 212.0;

  /// The space it is drawn for. It is scaled to whatever there is.
  static const wide = Size(528, 54), tall = Size(324, 82);

  @override
  Widget build(BuildContext context) {
    Widget panel(int team) => _TeamPanel(
      game: game,
      team: team,
      onTap: onScores,
      wide: oneLine ? 152 : 158,
    );
    final rounds = _Rounds(game: game, onTap: onRounds);
    final size = oneLine ? wide : tall;
    return FittedBox(
      child: SizedBox.fromSize(
        size: size,
        child: MediaQuery.withNoTextScaling(
          child: oneLine
              ? Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    panel(0),
                    SizedBox(
                      width: _strip,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          SizedBox(
                            height: 21,
                            child: ContractLine(game: game, seats: seats),
                          ),
                          const SizedBox(height: 5),
                          rounds,
                        ],
                      ),
                    ),
                    panel(1),
                  ],
                )
              : Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [panel(0), panel(1)],
                    ),
                    rounds,
                  ],
                ),
        ),
      ),
    );
  }
}

/// One side: score card, match score, and points in this hand. The points of
/// both sides face each other.
class _TeamPanel extends StatelessWidget {
  const _TeamPanel({
    required this.game,
    required this.team,
    required this.onTap,
    required this.wide,
  });
  final Game game;
  final int team;
  final VoidCallback onTap;
  final double wide;

  @override
  Widget build(BuildContext context) {
    final g = game, look = context.look, color = teamColor(team);
    final alone = g.soloist >= 0;
    final caller = alone ? g.soloist : g.bidder;
    final calling = caller >= 0 && teamOf(caller) == team;
    final won = g.tricks.where((t) => teamOf(g.winning(t).seat) == team).length;
    final taken = alone ? won : g.points[team];
    final under = alone
        ? (calling
              ? 'of 8'
              : won == 1
              ? 'round'
              : 'rounds')
        : calling
        ? 'of ${g.goal}'
        : 'points';
    final parts = [
      SixCard(score: g.scores[team], target: g.target, width: 32),
      Expanded(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              teamName(team),
              style: TextStyle(
                fontSize: 13,
                height: 1.25,
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
            Text(
              signed(g.scores[team]),
              style: const TextStyle(
                fontSize: 15,
                height: 1.25,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
      SizedBox(
        width: 48,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              '$taken',
              style: const TextStyle(
                fontSize: 25,
                height: 1.02,
                fontWeight: FontWeight.w800,
              ),
            ),
            Text(
              under,
              softWrap: false,
              style: TextStyle(fontSize: 11.5, height: 1.2, color: look.soft),
            ),
          ],
        ),
      ),
    ];
    return Semantics(
      button: true,
      label:
          '${teamName(team)}, $taken $under, '
          '${SixCard.describe(g.scores[team], g.target)}',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: wide,
          height: 54,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          decoration: BoxDecoration(
            color: look.deep.withValues(alpha: 0.65),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: calling ? color : look.line.withValues(alpha: 0.5),
              width: calling ? 2 : 1,
            ),
          ),
          child: Row(children: team == 0 ? parts : parts.reversed.toList()),
        ),
      ),
    );
  }
}

/// The bid in words, and how far away it is.
class ContractLine extends StatelessWidget {
  const ContractLine({super.key, required this.game, required this.seats});
  final Game game;
  final Seats seats;

  @override
  Widget build(BuildContext context) {
    final g = game;
    final alone = g.soloist >= 0;
    final caller = alone ? g.soloist : g.bidder;
    final String who, status;
    if (caller < 0) {
      who = '';
      status = 'First to ${g.target} hearts wins';
    } else if (alone) {
      who = seats.does(caller, 'play');
      status = ' single, all 8 to win';
    } else {
      final team = teamOf(caller), taken = g.points[team];
      final need = g.goal - taken;
      final left = g.maxBid - g.points[0] - g.points[1];
      final toHalf = g.rules.halfPenalty ? (g.halfOf + 1) ~/ 2 - taken : 0;
      who = '${seats.name(caller)} bid ${g.bid}';
      final pair = g.goal == g.bid ? '' : ' → ${g.goal}';
      final over = g.phase == Phase.handOver || g.phase == Phase.matchOver;
      status = over
          ? '$pair, bid ${g.history.last.made ? 'made' : 'failed'}'
          : need <= 0
          ? g.canSweep
                ? '$pair, made. All 8 rounds win ${g.raisedStake}'
                : g.pairPossible(1 - team, TableController.you)
                ? '$pair, made so far'
                : '$pair, bid made'
          : need > left && !g.pairPossible(team, TableController.you)
          ? toHalf > 0 && toHalf <= left
                ? '$pair, failed. $toHalf to reach half'
                : '$pair, bid failed'
          : '$pair, $need to go';
    }
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: who,
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: caller < 0 ? null : teamColor(teamOf(caller)),
                  ),
                ),
                TextSpan(text: status),
              ],
            ),
            style: const TextStyle(fontSize: 14, height: 1.2),
          ),
          if (g.stake > 1)
            Container(
              margin: const EdgeInsets.only(left: 8),
              padding: const EdgeInsets.symmetric(horizontal: 6),
              decoration: BoxDecoration(
                color: Palette.us,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                '×${g.stake}',
                style: const TextStyle(
                  fontSize: 13,
                  height: 1.3,
                  fontWeight: FontWeight.w800,
                  color: Palette.onAccent,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// The eight rounds of a hand: who took each one, and its points. Yours are
/// filled and theirs are outlined, so it does not depend on colour alone.
class _Rounds extends StatelessWidget {
  const _Rounds({required this.game, required this.onTap});
  final Game game;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: [
      'Rounds.',
      for (final (i, t) in game.tricks.indexed)
        '${teamName(teamOf(game.winning(t).seat))} ${roundPoints(game, i)}.',
    ].join(' '),
    excludeSemantics: true,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: game.tricks.isEmpty ? null : onTap,
      child: SizedBox(
        width: ScoreBoard._strip,
        height: 21,
        child: Row(
          children: [
            for (var i = 0; i < 8; i++) Expanded(child: _cell(context, i)),
          ],
        ),
      ),
    ),
  );

  Widget _cell(BuildContext context, int round) {
    final look = context.look;
    final trick = round < game.tricks.length ? game.tricks[round] : null;
    final team = trick == null ? -1 : teamOf(game.winning(trick).seat);
    final color = team < 0 ? look.line : teamColor(team);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      margin: const EdgeInsets.symmetric(horizontal: 1.5),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: switch (team) {
          0 => color,
          1 => look.deep,
          _ => color.withValues(alpha: 0.22),
        },
        border: team == 1 ? Border.all(color: color, width: 1.8) : null,
        borderRadius: BorderRadius.circular(6),
      ),
      child: trick == null
          ? null
          : Text(
              '${roundPoints(game, round)}',
              style: TextStyle(
                fontSize: 13,
                height: 1.1,
                fontWeight: FontWeight.w800,
                color: team == 0 ? Palette.onAccent : color,
              ),
            ),
    );
  }
}

/// Card points in a finished round, with the extra one for the last round.
int roundPoints(Game g, int round) =>
    g.tricks[round].fold(0, (sum, p) => sum + p.card.points) +
    (round == 7 && g.rules.lastTrickPoint && g.soloist < 0 ? 1 : 0);
