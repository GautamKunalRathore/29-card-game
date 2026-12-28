import 'package:material_ui/material_ui.dart';

import '../controller.dart';
import '../engine/cards.dart';
import '../engine/game.dart';
import 'card_view.dart';
import 'celebration.dart';
import 'score_board.dart';
import 'theme.dart';

/// Result of a hand, a redeal, or the whole match.
class HandOver extends StatelessWidget {
  const HandOver({
    super.key,
    required this.controller,
    required this.onHome,
    required this.onReview,
  });
  final TableController controller;
  final VoidCallback onHome, onReview;

  @override
  Widget build(BuildContext context) {
    final g = controller.game;
    final seats = controller.seats;
    final String title, detail, button;
    var color = Palette.text;
    var proof = const <PlayingCard>[];
    if (g.phase == Phase.voided) {
      title = 'New deal';
      detail = '${_whyVoid(g, seats)}. No points are scored.';
      button = 'Deal again';
      if (g.voidSeat >= 0) {
        proof = g.owned(g.voidSeat)..sort(PlayingCard.compare);
      }
    } else {
      final h = g.history.last;
      final team = teamOf(h.bidder);
      final good = (team == 0) == h.made;
      color = teamColor(good ? 0 : 1);
      final side = team == 0 ? 'You' : 'They';
      detail = h.single
          ? '${seats.name(h.bidder)} played single and '
                '${h.made ? 'won all 8 rounds' : 'lost round ${h.points + 1}'}. '
                '${teamName(team)} ${signed(h.delta)}.'
          : '$side needed ${h.goal} and took ${_taken(h)}. '
                '${h.closed ? 'The round was closed early. ' : ''}'
                '${teamName(team)} ${signed(h.delta)}.';
      if (g.phase == Phase.matchOver) {
        title = g.winner == 0 ? 'You win the match!' : 'They win the match';
        button = 'Play again';
      } else {
        title = h.single
            ? (h.made ? '${seats.name(h.bidder)} won it alone!' : 'Single lost')
            : h.swept
            ? '$side took all 8!'
            : h.made
            ? '$side made the bid'
            : '$side missed the bid';
        button = 'Next hand';
      }
    }
    Widget story({required bool tight}) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          title,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: tight ? 24 : 30,
            height: tight ? 1.2 : null,
            fontWeight: FontWeight.w800,
            color: color,
          ),
        ),
        SizedBox(height: tight ? 4 : 8),
        Text(
          detail,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: tight ? 15 : 17,
            height: tight ? 1.3 : 1.4,
          ),
        ),
        if (proof.isNotEmpty) ...[
          SizedBox(height: tight ? 8 : 12),
          FittedBox(
            child: Row(
              children: [
                for (final card in proof)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: CardView(card, width: 58),
                  ),
              ],
            ),
          ),
        ],
        // A hand that is thrown in changes nothing.
        if (g.phase != Phase.voided) ...[
          SizedBox(height: tight ? 8 : 16),
          _BigScore(game: g, cardWidth: tight ? 48 : 74),
        ],
      ],
    );
    final buttons = Wrap(
      alignment: WrapAlignment.center,
      spacing: 12,
      runSpacing: 10,
      children: [
        if (g.tricks.isNotEmpty)
          OutlinedButton(
            onPressed: onReview,
            child: const Text('See every card'),
          ),
        if (g.phase == Phase.matchOver)
          OutlinedButton(onPressed: onHome, child: const Text('Home')),
        if (controller.waitingToDeal case final host?)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: Text(
              'Waiting for $host to deal',
              style: TextStyle(color: context.look.soft),
            ),
          )
        else
          FilledButton(
            onPressed: g.phase == Phase.matchOver
                ? controller.playAgain
                : controller.nextHand,
            child: Text(button),
          ),
      ],
    );
    // The buttons stay in sight, however long the rest is.
    final result = LayoutBuilder(
      builder: (context, box) {
        final tight = box.maxHeight < 290;
        return Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(28, tight ? 4 : 12, 28, 0),
                  child: story(tight: tight),
                ),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(
                  16,
                  tight ? 8 : 20,
                  16,
                  tight ? 4 : 12,
                ),
                child: buttons,
              ),
            ],
          ),
        );
      },
    );
    return Stack(
      children: [
        if (g.winner == 0) const Positioned.fill(child: Celebration()),
        result,
        if (controller.problem ?? controller.notice case final text?)
          Align(
            alignment: Alignment.topCenter,
            child: Padding(
              padding: const EdgeInsets.all(6),
              child: Text(
                text,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Palette.us,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
      ],
    );
  }

  static String _taken(HandResult h) => h.swept
      ? 'all 8 rounds, which wins ${h.delta} instead of ${h.stake}'
      : h.heavy
      ? '${h.points}, less than half the bid, which costs ${-h.delta} '
            'instead of ${h.stake}'
      : '${h.points}';

  static String _whyVoid(Game g, Seats seats) => switch (g.voidReason!) {
    VoidReason.allPassed => 'Everyone passed',
    VoidReason.fourJacks =>
      '${seats.does(g.voidSeat, 'have', 'has')} all four Jacks',
    VoidReason.noTrumps => 'The defenders hold no trumps',
    VoidReason.neverOpened => 'Nobody opened trump',
    VoidReason.noPoints =>
      '${seats.does(g.voidSeat, 'have', 'has')} no J, 9, A or 10',
    VoidReason.noTrumpPoint =>
      'The 7th card made ${g.trump!.label} trump. '
          '${seats.does(g.voidSeat, 'hold')} no '
          '${g.rules.seventhPoint == SeventhPoint.another ? 'other ' : ''}'
          'J, 9, A or 10 of it',
  };
}

/// Both score cards, lighting up what the hand has changed.
class _BigScore extends StatelessWidget {
  const _BigScore({required this.game, required this.cardWidth});
  final Game game;
  final double cardWidth;

  @override
  Widget build(BuildContext context) {
    final past = game.history;
    final before = past.length > 1 ? past[past.length - 2].scores : [0, 0];
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final team in [0, 1])
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SixCard(
                    score: game.scores[team],
                    from: before[team],
                    target: game.target,
                    width: cardWidth,
                  ),
                  const SizedBox(width: 10),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        teamName(team),
                        textScaler: TextScaler.noScaling,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: teamColor(team),
                        ),
                      ),
                      Text(
                        signed(game.scores[team]),
                        textScaler: TextScaler.noScaling,
                        style: const TextStyle(
                          fontSize: 28,
                          height: 1.1,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class ScoreSheet extends StatelessWidget {
  const ScoreSheet({super.key, required this.game, required this.seats});
  final Game game;
  final Seats seats;

  @override
  Widget build(BuildContext context) {
    final rows = game.history.reversed.toList();
    return SafeArea(
      child: rows.isEmpty
          ? const Padding(
              padding: EdgeInsets.fromLTRB(24, 8, 24, 40),
              child: Text(
                'No hands finished yet. Only the bidding team scores: '
                'plus if they make the bid, minus if they miss it.',
              ),
            )
          : ListView(
              shrinkWrap: true,
              children: [
                for (final h in rows)
                  ListTile(
                    title: Text(
                      h.single
                          ? 'Hand ${h.hand}: ${seats.name(h.bidder)} played '
                                'single, won ${h.points} of 8'
                          : 'Hand ${h.hand}: ${seats.name(h.bidder)} bid '
                                '${h.bid}'
                                '${h.goal == h.bid ? '' : ' → ${h.goal}'}, '
                                'took ${h.points}'
                                '${h.swept
                                    ? ', every round'
                                    : h.heavy
                                    ? ', less than half'
                                    : ''}'
                                '${h.closed ? ', closed early' : ''}',
                    ),
                    subtitle: Text(
                      'Us ${signed(h.scores[0])}, Them ${signed(h.scores[1])}',
                    ),
                    trailing: Text(
                      signed(h.delta),
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: teamColor(teamOf(h.bidder)),
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}
