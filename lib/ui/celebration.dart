import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../engine/cards.dart';
import 'card_view.dart';
import 'theme.dart';

/// Suits raining down for a few seconds after winning a match.
class Celebration extends StatefulWidget {
  const Celebration({super.key});

  @override
  State<Celebration> createState() => _CelebrationState();
}

class _CelebrationState extends State<Celebration>
    with SingleTickerProviderStateMixin {
  late final _time = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 5),
  )..forward();

  static final _random = Random();
  final _pieces = [
    for (var i = 0; i < 36; i++)
      (
        x: _random.nextDouble(),
        start: _random.nextDouble() * 0.5,
        size: 14 + _random.nextDouble() * 18,
        spin: (_random.nextDouble() - 0.5) * 8,
        suit: Suit.values[i % 4],
        color: [Palette.us, Palette.text, Palette.them][i % 3],
      ),
  ];

  @override
  void dispose() {
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return const SizedBox();
    return ExcludeSemantics(
      child: IgnorePointer(
        child: LayoutBuilder(
          builder: (context, box) => AnimatedBuilder(
            animation: _time,
            builder: (context, _) => Stack(
              children: [
                for (final p in _pieces)
                  if (_time.value > p.start && _time.value < p.start + 0.5)
                    _piece(p, (_time.value - p.start) * 2, box.biggest),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _piece(
    ({double x, double start, double size, double spin, Suit suit, Color color})
    p,
    double t,
    Size area,
  ) => Positioned(
    left: p.x * (area.width - p.size),
    top: -p.size + t * (area.height + p.size),
    child: Transform.rotate(
      angle: p.spin * t,
      child: Opacity(
        opacity: (1 - t) * 0.9,
        child: SuitIcon(p.suit, size: p.size, color: p.color),
      ),
    ),
  );
}
