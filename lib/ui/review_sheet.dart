import 'package:material_ui/material_ui.dart';

import '../controller.dart';
import '../engine/game.dart';
import 'card_view.dart';
import 'theme.dart';

/// Every finished trick of the hand, newest first while playing.
class ReviewSheet extends StatelessWidget {
  const ReviewSheet({super.key, required this.game});
  final Game game;

  @override
  Widget build(BuildContext context) {
    final look = context.look;
    final tricks = [
      for (final (i, t) in game.tricks.indexed) (number: i + 1, plays: t),
    ];
    final ordered = game.tricksDone == 8 ? tricks : tricks.reversed;
    return SafeArea(
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        children: [
          Text(
            game.tricksDone == 8 ? 'Every card of this hand' : 'Tricks so far',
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
        ],
      ),
    );
  }

  Widget _row(int number, List<Play> plays, Look look) {
    final winner = game.winning(plays).seat;
    final points =
        plays.fold(0, (s, p) => s + p.card.points) +
        (number == 8 && game.rules.lastTrickPoint ? 1 : 0);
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
                FittedBox(child: Text(seatName(p.seat))),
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
