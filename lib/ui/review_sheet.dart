import 'package:material_ui/material_ui.dart';

import '../controller.dart';
import '../engine/game.dart';
import 'card_view.dart';
import 'score_board.dart';
import 'theme.dart';

/// Every finished round of the hand, newest first while playing.
class ReviewSheet extends StatelessWidget {
  const ReviewSheet({super.key, required this.game, required this.seats});
  final Game game;
  final Seats seats;

  @override
  Widget build(BuildContext context) {
    final look = context.look;
    final tricks = [
      for (final (i, t) in game.tricks.indexed) (number: i + 1, plays: t),
    ];
    final over = game.actor < 0;
    final ordered = over ? tricks : tricks.reversed;
    return SafeArea(
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        children: [
          Text(
            over ? 'Every card of this hand' : 'Rounds so far',
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          Text(
            'The first card led. The ringed card won.',
            style: TextStyle(color: look.soft),
          ),
          for (final t in ordered) ...[
            const SizedBox(height: 16),
            _row(t.number, t.plays, look),
          ],
          if (over && game.hands.any((h) => h.isNotEmpty)) ...[
            const SizedBox(height: 24),
            const Text(
              'Not played',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            for (var seat = 0; seat < 4; seat++) ...[
              const SizedBox(height: 12),
              Text(seats.name(seat), style: TextStyle(color: look.soft)),
              const SizedBox(height: 4),
              Wrap(
                spacing: 4,
                runSpacing: 4,
                children: [
                  for (final card in game.hands[seat])
                    CardView(card, width: 42),
                ],
              ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _row(int number, List<Play> plays, Look look) {
    final winner = game.winning(plays).seat;
    final points = roundPoints(game, number - 1);
    return Row(
      children: [
        SizedBox(
          width: 28,
          child: Text(
            '$number',
            style: TextStyle(fontWeight: FontWeight.w700, color: look.soft),
          ),
        ),
        for (final p in plays)
          Expanded(
            child: Column(
              children: [
                CardView(
                  p.card,
                  width: 50,
                  highlight: p.seat == winner
                      ? teamColor(teamOf(winner))
                      : null,
                ),
                const SizedBox(height: 4),
                FittedBox(child: Text(seats.name(p.seat))),
              ],
            ),
          ),
        SizedBox(
          width: 44,
          child: Text(
            '+$points',
            textAlign: TextAlign.right,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: teamColor(teamOf(winner)),
            ),
          ),
        ),
      ],
    );
  }
}
