import 'package:material_ui/material_ui.dart';

import '../controller.dart';
import '../engine/cards.dart';
import '../engine/game.dart';
import 'card_back.dart';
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

  /// Score to start from, to show what the last hand changed.
  final int? from;

  @override
  Widget build(BuildContext context) => Semantics(
    label: score == 0
        ? 'No hearts or spades yet'
        : '${score.abs()} of $target ${score > 0 ? 'hearts' : 'black spades'}',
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

/// Match score, points of this hand, trump, and who took each round.
class ScoreBoard extends StatelessWidget {
  const ScoreBoard({
    super.key,
    required this.game,
    required this.onScores,
    required this.onRounds,
    this.tally = true,
    this.contract = true,
  });
  final Game game;
  final VoidCallback onScores, onRounds;
  final bool tally, contract;

  static const _width = 256.0;

  @override
  Widget build(BuildContext context) => FittedBox(
    fit: BoxFit.contain,
    child: SizedBox(
      width: _width,
      child: MediaQuery.withNoTextScaling(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(
                  child: _TeamPanel(game: game, team: 0, onTap: onScores),
                ),
                const SizedBox(width: 6),
                TrumpTile(game: game),
                const SizedBox(width: 6),
                Expanded(
                  child: _TeamPanel(game: game, team: 1, onTap: onScores),
                ),
              ],
            ),
            if (contract) ...[
              const SizedBox(height: 5),
              SizedBox(height: 18, child: ContractLine(game: game)),
            ],
            if (tally) ...[
              const SizedBox(height: 5),
              _Tally(game: game, onTap: onRounds),
            ],
          ],
        ),
      ),
    ),
  );
}

class _TeamPanel extends StatelessWidget {
  const _TeamPanel({
    required this.game,
    required this.team,
    required this.onTap,
  });
  final Game game;
  final int team;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final g = game, look = context.look, color = teamColor(team);
    final alone = g.soloist >= 0;
    final caller = alone ? g.soloist : g.bidder;
    final calling = caller >= 0 && teamOf(caller) == team;
    final won = g.tricks.where((t) => teamOf(g.winning(t).seat) == team).length;
    final taken = alone ? won : g.points[team];
    final under = alone
        ? (calling ? 'of 8' : 'rounds')
        : calling
        ? 'of ${g.goal}'
        : 'points';
    return Semantics(
      button: true,
      label: '${teamName(team)}, $taken $under',
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          height: 88,
          padding: const EdgeInsets.fromLTRB(6, 5, 4, 6),
          decoration: BoxDecoration(
            color: look.deep.withValues(alpha: 0.65),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: calling ? color : look.line.withValues(alpha: 0.5),
              width: calling ? 2 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    teamName(team),
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.2,
                      fontWeight: FontWeight.w800,
                      color: color,
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(right: 4),
                    child: Text(
                      signed(g.scores[team]),
                      style: const TextStyle(
                        fontSize: 13,
                        height: 1.2,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 2),
              Expanded(
                child: Row(
                  children: [
                    SixCard(score: g.scores[team], target: g.target, width: 38),
                    Expanded(
                      child: ExcludeSemantics(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              '$taken',
                              style: const TextStyle(
                                fontSize: 27,
                                height: 1.05,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            Text(
                              under,
                              softWrap: false,
                              overflow: TextOverflow.visible,
                              style: TextStyle(
                                fontSize: 11,
                                height: 1.2,
                                color: look.soft,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Trump as a card of its own: face down while it is hidden from you.
class TrumpTile extends StatelessWidget {
  const TrumpTile({super.key, required this.game});
  final Game game;

  @override
  Widget build(BuildContext context) {
    final g = game, look = context.look;
    final yours = g.bidder == GameController.you;
    final known = g.trump != null && (g.trumpOpen || yours);
    final chosen = g.trump != null || g.seventh;
    final note = g.soloist >= 0
        ? 'None'
        : !chosen
        ? ' '
        : g.trumpOpen
        ? g.trump!.label
        : g.seventh
        ? '7th card'
        : yours
        ? 'Secret'
        : 'Hidden';
    const width = 42.0, height = width * CardView.ratio;
    final Widget face;
    if (known) {
      face = Container(
        key: ValueKey(g.trumpOpen),
        width: width,
        height: height,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: g.trumpOpen ? Palette.card : look.soft,
          borderRadius: BorderRadius.circular(5),
          border: g.trumpOpen
              ? Border.all(color: Palette.us, width: 2.5)
              : null,
        ),
        child: SuitIcon(g.trump!, size: 32),
      );
    } else if (chosen) {
      face = const CardBack(key: ValueKey('back'), width: width);
    } else {
      face = Container(
        key: const ValueKey('empty'),
        width: width,
        height: height,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(5),
          border: Border.all(color: look.line, width: 1.5),
        ),
      );
    }
    return Semantics(
      label: g.trumpOpen
          ? 'Trump is ${g.trump!.label}'
          : known
          ? 'Trump is ${g.trump!.label}, known only to you'
          : 'Trump: $note',
      excludeSemantics: true,
      child: SizedBox(
        width: 58,
        height: 88,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Trump',
              style: TextStyle(fontSize: 11, height: 1.1, color: look.soft),
            ),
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
                style: const TextStyle(
                  fontSize: 11,
                  height: 1.1,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The bid in words, and how far away it is.
class ContractLine extends StatelessWidget {
  const ContractLine({super.key, required this.game});
  final Game game;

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
      final you = caller == GameController.you;
      who = '${seatName(caller)} ${you ? 'play' : 'plays'} single';
      status = ', all 8 rounds to win';
    } else {
      final need = g.goal - g.points[teamOf(caller)];
      final left = g.maxBid - g.points[0] - g.points[1];
      who = '${seatName(caller)} bid ${g.bid}';
      status = need <= 0
          ? ', bid made'
          : need > left
          ? ', bid failed'
          : '${g.goal == g.bid ? '' : ', now ${g.goal}'}, $need more needed';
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
            style: const TextStyle(fontSize: 13, height: 1.2),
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

/// One line for each team with the points of every round they took.
class _Tally extends StatelessWidget {
  const _Tally({required this.game, required this.onTap});
  final Game game;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: 'Points taken in each round',
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: game.tricks.isEmpty ? null : onTap,
      child: Column(
        children: [
          for (final team in [0, 1])
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 1),
              child: Row(
                children: [
                  SizedBox(
                    width: 36,
                    child: Text(
                      teamName(team),
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.2,
                        fontWeight: FontWeight.w800,
                        color: teamColor(team),
                      ),
                    ),
                  ),
                  for (var i = 0; i < 8; i++)
                    Expanded(child: _cell(context, team, i)),
                ],
              ),
            ),
        ],
      ),
    ),
  );

  Widget _cell(BuildContext context, int team, int round) {
    final trick = round < game.tricks.length ? game.tricks[round] : null;
    final taken = trick != null && teamOf(game.winning(trick).seat) == team;
    return Container(
      height: 20,
      margin: const EdgeInsets.symmetric(horizontal: 1),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: taken
            ? teamColor(team)
            : context.look.line.withValues(alpha: 0.22),
        borderRadius: BorderRadius.circular(5),
      ),
      child: taken
          ? Text(
              '${roundPoints(game, round)}',
              style: const TextStyle(
                fontSize: 13,
                height: 1.1,
                fontWeight: FontWeight.w800,
                color: Palette.onAccent,
              ),
            )
          : null,
    );
  }
}

/// Card points in a finished round, with the extra one for the last round.
int roundPoints(Game g, int round) =>
    g.tricks[round].fold(0, (sum, p) => sum + p.card.points) +
    (round == 7 && g.rules.lastTrickPoint && g.soloist < 0 ? 1 : 0);
