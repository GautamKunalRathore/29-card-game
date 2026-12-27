import 'package:material_ui/material_ui.dart';

import '../controller.dart';
import '../engine/cards.dart';
import '../engine/game.dart';
import '../store.dart';
import 'card_view.dart';
import 'home_screen.dart';
import 'learn_screen.dart';
import 'theme.dart';

class TableScreen extends StatefulWidget {
  const TableScreen({
    super.key,
    required this.game,
    required this.store,
    this.think = thinkInBackground,
  });
  final Game game;
  final Store store;
  final Think think;

  @override
  State<TableScreen> createState() => _TableScreenState();
}

class _TableScreenState extends State<TableScreen> {
  late final controller = GameController(
    widget.game,
    widget.store,
    think: widget.think,
  );

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  Future<void> _leave() async {
    if (controller.game.phase == Phase.matchOver) {
      return Navigator.of(context).pop();
    }
    final leave = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Leave the match?'),
        content: const Text('It is saved. You can continue it any time.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Stay'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Save and leave'),
          ),
        ],
      ),
    );
    if (leave == true && mounted) Navigator.of(context).pop();
  }

  void _sheet(Widget child) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (_) => child,
  );

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) _leave();
    },
    child: Scaffold(
      body: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: RadialGradient(
            radius: 1.1,
            colors: [Palette.panel, Palette.table, Palette.deep],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: ListenableBuilder(
                listenable: controller,
                builder: (context, _) => _body(context),
              ),
            ),
          ),
        ),
      ),
    ),
  );

  Widget _body(BuildContext context) {
    final g = controller.game;
    return Column(
      children: [
        _TopBar(
          game: g,
          onBack: _leave,
          onScores: () => _sheet(_ScoreSheet(game: controller.game)),
          onRules: () => _sheet(
            const FractionallySizedBox(heightFactor: 0.85, child: RulesList()),
          ),
          onSettings: () => _sheet(SettingsSheet(store: widget.store)),
        ),
        _ContractBar(game: g),
        Expanded(
          child: controller.handFinished
              ? _HandOver(controller: controller, onHome: _leave)
              : _Felt(controller: controller),
        ),
        if (!controller.handFinished) ...[
          _ActionArea(
            controller: controller,
            onLastTrick: () => _sheet(_LastTrickSheet(game: controller.game)),
          ),
          _Hand(controller: controller),
        ],
        const SizedBox(height: 10),
      ],
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.game,
    required this.onBack,
    required this.onScores,
    required this.onRules,
    required this.onSettings,
  });
  final Game game;
  final VoidCallback onBack, onScores, onRules, onSettings;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      IconButton(
        onPressed: onBack,
        tooltip: 'Leave match',
        icon: const Icon(Icons.arrow_back),
      ),
      Expanded(
        child: InkWell(
          onTap: onScores,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _score('Us', 0),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Text(
                    'first to ±${game.target}',
                    style: const TextStyle(fontSize: 12, color: Palette.soft),
                  ),
                ),
                _score('Them', 1),
              ],
            ),
          ),
        ),
      ),
      PopupMenuButton<VoidCallback>(
        tooltip: 'Menu',
        color: Palette.panel,
        onSelected: (f) => f(),
        itemBuilder: (_) => [
          PopupMenuItem(value: onScores, child: const Text('Score history')),
          PopupMenuItem(value: onRules, child: const Text('Rules')),
          PopupMenuItem(value: onSettings, child: const Text('Settings')),
        ],
      ),
    ],
  );

  Widget _score(String name, int team) => Column(
    children: [
      Text(name, style: const TextStyle(fontSize: 12, color: Palette.soft)),
      Text(
        signed(game.scores[team]),
        style: TextStyle(
          fontSize: 22,
          height: 1.15,
          fontWeight: FontWeight.w800,
          color: teamColor(team),
        ),
      ),
    ],
  );
}

/// Bid, progress towards it, trump and stake.
class _ContractBar extends StatelessWidget {
  const _ContractBar({required this.game});
  final Game game;

  @override
  Widget build(BuildContext context) {
    final g = game;
    if (g.bidder < 0) return const SizedBox(height: 58);
    final team = teamOf(g.bidder);
    final got = g.points[team], need = g.goal - got;
    final left = 28 - g.points[0] - g.points[1];
    final status = need <= 0
        ? 'bid made'
        : (need > left ? 'bid failed' : 'needs $need more');
    return Container(
      height: 58,
      margin: const EdgeInsets.symmetric(horizontal: 12),
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        color: Palette.deep.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: '${seatName(g.bidder)} bid ${g.bid}',
                          style: TextStyle(
                            color: teamColor(team),
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (g.goal != g.bid) TextSpan(text: ' → ${g.goal}'),
                        TextSpan(text: '  $status'),
                      ],
                    ),
                    style: const TextStyle(fontSize: 14),
                  ),
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: g.goal == 0 ? 0 : (got / g.goal).clamp(0, 1),
                    minHeight: 6,
                    color: teamColor(team),
                    backgroundColor: Palette.line,
                    semanticsLabel: '$got of ${g.goal} points',
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 14),
          if (g.stake > 1)
            Padding(
              padding: const EdgeInsets.only(right: 10),
              child: Text(
                '×${g.stake}',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Text(
                'Trump',
                style: TextStyle(fontSize: 11, color: Palette.soft),
              ),
              const SizedBox(height: 2),
              if (g.trump == null)
                const Text('–')
              else if (g.trumpOpen || g.bidder == GameController.you)
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: g.trumpOpen ? Palette.card : Palette.soft,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Semantics(
                    label: g.trump!.label,
                    child: SuitIcon(g.trump!, size: 18),
                  ),
                )
              else
                const Text(
                  'Hidden',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// The three other players and the trick in the middle.
class _Felt extends StatelessWidget {
  const _Felt({required this.controller});
  final GameController controller;

  @override
  Widget build(BuildContext context) {
    final g = controller.game;
    final plays = controller.resting ?? g.trick;
    final winner = controller.resting == null ? null : g.lastWinner;
    return LayoutBuilder(
      builder: (context, box) {
        final width = (box.maxHeight * 0.18).clamp(40.0, 70.0);
        return Stack(
          children: [
            Align(alignment: const Alignment(0, -0.98), child: _seat(2)),
            Align(alignment: const Alignment(-0.97, -0.1), child: _seat(3)),
            Align(alignment: const Alignment(0.97, -0.1), child: _seat(1)),
            for (final p in plays)
              _TrickCard(
                key: ValueKey(p.card.id),
                play: p,
                width: width,
                highlight: p.seat == winner ? Palette.us : null,
              ),
            if (controller.notice case final text?)
              Align(
                alignment: const Alignment(0, 0.95),
                child: Semantics(
                  liveRegion: true,
                  child: Container(
                    margin: const EdgeInsets.symmetric(horizontal: 16),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: Palette.us,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      text,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Palette.deep,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _seat(int seat) {
    final g = controller.game;
    final acting = g.actor == seat && controller.resting == null;
    final cards = g.hands[seat].length;
    final status = switch (g.phase) {
      Phase.bidding => callText(g, seat),
      _ => '$cards card${cards == 1 ? '' : 's'}',
    };
    final hidesTrump = g.bidder == seat && g.indicator != null;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Stack(
          clipBehavior: Clip.none,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: 48,
              height: 48,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Palette.deep,
                border: Border.all(
                  color: acting ? teamColor(teamOf(seat)) : Palette.line,
                  width: acting ? 3.5 : 1.5,
                ),
              ),
              child: Text(
                seatName(seat)[0],
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: teamColor(teamOf(seat)),
                ),
              ),
            ),
            if (hidesTrump)
              const Positioned(right: -14, top: 14, child: CardBack(width: 22)),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          seatName(seat),
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
        ),
        Text(
          status,
          style: TextStyle(
            fontSize: 13,
            color: g.phase == Phase.bidding && g.calls[seat] > 0
                ? Palette.us
                : Palette.soft,
          ),
        ),
      ],
    );
  }
}

String callText(Game g, int seat) {
  final call = g.calls[seat];
  if (call > 0) return 'Bid $call';
  if (call < 0) return 'Pass';
  return g.actor == seat ? 'Thinking…' : (g.dealer == seat ? 'Dealer' : ' ');
}

/// A played card sliding in from its player's side.
class _TrickCard extends StatelessWidget {
  const _TrickCard({
    super.key,
    required this.play,
    required this.width,
    this.highlight,
  });
  final Play play;
  final double width;
  final Color? highlight;

  static const _spots = [
    Alignment(0, 0.8),
    Alignment(0.36, 0.34),
    Alignment(0, -0.1),
    Alignment(-0.36, 0.34),
  ];
  static const _from = [
    Alignment(0, 1.6),
    Alignment(1.4, 0),
    Alignment(0, -1.4),
    Alignment(-1.4, 0),
  ];

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: 1),
    duration: MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 260),
    curve: Curves.easeOutCubic,
    builder: (context, t, child) => Align(
      alignment: Alignment.lerp(_from[play.seat], _spots[play.seat], t)!,
      child: child,
    ),
    child: CardView(play.card, width: width, highlight: highlight),
  );
}

/// Prompts and buttons between the table and your hand.
class _ActionArea extends StatefulWidget {
  const _ActionArea({required this.controller, required this.onLastTrick});
  final GameController controller;
  final VoidCallback onLastTrick;

  @override
  State<_ActionArea> createState() => _ActionAreaState();
}

class _ActionAreaState extends State<_ActionArea> {
  int _amount = 0;

  @override
  Widget build(BuildContext context) {
    final c = widget.controller, g = c.game;
    return Container(
      constraints: const BoxConstraints(minHeight: 112),
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: c.yourTurn ? _yourTurn(c, g) : _waiting(c, g),
    );
  }

  Widget _waiting(GameController c, Game g) {
    final text = c.resting != null
        ? '${seatName(g.lastWinner)} ${g.lastWinner == 0 ? 'win' : 'wins'} the trick'
        : g.actor < 0
        ? ''
        : switch (g.phase) {
            Phase.chooseTrump => '${seatName(g.actor)} is choosing trump',
            Phase.doubling => '${seatName(g.actor)} may double',
            Phase.redoubling => '${seatName(g.actor)} may redouble',
            Phase.bidding => '${seatName(g.actor)} is bidding',
            _ => "${seatName(g.actor)}'s turn",
          };
    return _prompt(text, const [], soft: true);
  }

  Widget _yourTurn(GameController c, Game g) {
    switch (g.phase) {
      case Phase.bidding:
        if (g.canMatch) {
          return _prompt(
            '${seatName(g.challenger)} bid ${g.bid}. Keep the bid?',
            [
              _secondary('Pass', () => c.act((g) => g.pass())),
              _primary('Match ${g.bid}', () => c.act((g) => g.matchBid())),
            ],
          );
        }
        final low = g.lowestBid;
        if (low == null) {
          return _prompt('The bid is already 28', [
            _primary('Pass', () => c.act((g) => g.pass())),
          ]);
        }
        final amount = _amount.clamp(low, Game.maxBid);
        return _prompt(
          g.bid == 0
              ? 'Your bid?'
              : '${seatName(g.holder)} ${g.holder == 0 ? 'hold' : 'holds'} ${g.bid}. Go higher?',
          [
            _secondary('Pass', () => c.act((g) => g.pass())),
            IconButton.outlined(
              tooltip: 'Lower bid',
              onPressed: amount > low
                  ? () => setState(() => _amount = amount - 1)
                  : null,
              icon: const Icon(Icons.remove),
            ),
            _primary('Bid $amount', () {
              _amount = 0;
              c.act((g) => g.placeBid(amount));
            }),
            IconButton.outlined(
              tooltip: 'Raise bid',
              onPressed: amount < Game.maxBid
                  ? () => setState(() => _amount = amount + 1)
                  : null,
              icon: const Icon(Icons.add),
            ),
          ],
        );
      case Phase.chooseTrump:
        return _prompt(
          'You won the bid at ${g.bid}. Tap a card to hide it face down: '
          'its suit is trump.',
          const [],
        );
      case Phase.doubling:
        return _prompt(
          '${seatName(g.bidder)} bid ${g.bid}. Double the stake?',
          [
            _secondary('No', () => c.act((g) => g.answerDouble(false))),
            _primary('Double', () => c.act((g) => g.answerDouble(true))),
          ],
        );
      case Phase.redoubling:
        return _prompt('They doubled. Redouble to 4 points?', [
          _secondary('No', () => c.act((g) => g.answerRedouble(false))),
          _primary('Redouble', () => c.act((g) => g.answerRedouble(true))),
        ]);
      default:
        final text = g.mustTrump
            ? (g.legalCards.first.suit == g.trump
                  ? 'You opened trump, so play one'
                  : 'You have no trump. Play any card')
            : g.canReveal
            ? "You can't follow suit. Play any card, or:"
            : g.trick.isEmpty
            ? 'Your lead'
            : 'Your turn';
        return _prompt(text, [
          if (g.canReveal)
            _primary('Open trump', () => c.act((g) => g.revealTrump())),
        ]);
    }
  }

  Widget _prompt(String text, List<Widget> buttons, {bool soft = false}) {
    final showLast = widget.controller.game.lastTrick.isNotEmpty;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          text,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: soft ? Palette.soft : Palette.text,
          ),
        ),
        const SizedBox(height: 6),
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 6,
          children: [
            ...buttons,
            if (showLast)
              TextButton(
                onPressed: widget.onLastTrick,
                child: const Text('Last trick'),
              ),
          ],
        ),
      ],
    );
  }

  Widget _primary(String label, VoidCallback onTap) =>
      FilledButton(onPressed: onTap, child: Text(label));
  Widget _secondary(String label, VoidCallback onTap) =>
      OutlinedButton(onPressed: onTap, child: Text(label));
}

class _Hand extends StatelessWidget {
  const _Hand({required this.controller});
  final GameController controller;

  @override
  Widget build(BuildContext context) {
    final g = controller.game;
    final hand = sortedHand(g);
    final choosing = controller.yourTurn && g.phase == Phase.chooseTrump;
    final playing = controller.yourTurn && g.phase == Phase.playing;
    final legal = playing ? g.legalCards : const <PlayingCard>[];
    final hidden = g.bidder == GameController.you ? g.indicator : null;
    final count = hand.length + (hidden == null ? 0 : 1);
    return LayoutBuilder(
      builder: (context, box) {
        final room = box.maxWidth - 20;
        final width = (room / 5.4).clamp(54.0, 84.0);
        final step = count < 2
            ? 0.0
            : ((room - width) / (count - 1)).clamp(0.0, width * 0.86);
        final start = (box.maxWidth - width - step * (count - 1)) / 2;
        return SizedBox(
          height: width * 1.42 + 22,
          child: Stack(
            children: [
              if (hidden != null)
                Positioned(
                  left: start,
                  bottom: 0,
                  child: Semantics(
                    label: 'Hidden trump card, ${hidden.spoken}',
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        CardBack(width: width),
                        Positioned(
                          left: 3,
                          top: 3,
                          child: Container(
                            padding: const EdgeInsets.all(3),
                            decoration: BoxDecoration(
                              color: Palette.card,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Column(
                              children: [
                                Text(
                                  hidden.rank,
                                  textScaler: TextScaler.noScaling,
                                  style: TextStyle(
                                    fontSize: 14,
                                    height: 1,
                                    fontWeight: FontWeight.w800,
                                    color: hidden.suit.isRed
                                        ? Palette.red
                                        : Palette.black,
                                  ),
                                ),
                                SuitIcon(hidden.suit, size: 14),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              for (final (i, card) in hand.indexed)
                AnimatedPositioned(
                  key: ValueKey(card.id),
                  duration: const Duration(milliseconds: 180),
                  left: start + step * (i + (hidden == null ? 0 : 1)),
                  bottom: legal.contains(card) || choosing ? 12 : 0,
                  child: Semantics(
                    button: choosing || legal.contains(card),
                    child: GestureDetector(
                      onTap: choosing
                          ? () => controller.act((g) => g.chooseTrump(card))
                          : legal.contains(card)
                          ? () => controller.act((g) => g.play(card))
                          : null,
                      child: CardView(
                        card,
                        width: width,
                        dimmed: playing && !legal.contains(card),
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

/// Result of a hand, a redeal, or the whole match.
class _HandOver extends StatelessWidget {
  const _HandOver({required this.controller, required this.onHome});
  final GameController controller;
  final VoidCallback onHome;

  @override
  Widget build(BuildContext context) {
    final g = controller.game;
    final String title, detail, button;
    var color = Palette.text;
    if (g.phase == Phase.voided) {
      title = 'New deal';
      detail = '${g.voidReason!.label}. No points are scored.';
      button = 'Deal again';
    } else {
      final h = g.history.last;
      final team = teamOf(h.bidder);
      final good = (team == 0) == h.made;
      color = teamColor(good ? 0 : 1);
      final side = team == 0 ? 'You' : 'They';
      final result =
          '$side needed ${h.goal} and took ${h.points}. '
          '${team == 0 ? 'Us' : 'Them'} ${signed(h.delta)}.';
      if (g.phase == Phase.matchOver) {
        title = g.winner == 0 ? 'You win the match!' : 'They win the match';
        detail = result;
        button = 'Back to home';
      } else {
        title = h.made ? '$side made the bid' : '$side missed the bid';
        detail = result;
        button = 'Next hand';
      }
    }
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 30,
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              detail,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 17, height: 1.4),
            ),
            const SizedBox(height: 24),
            Text(
              'Us ${signed(g.scores[0])}   Them ${signed(g.scores[1])}',
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 28),
            FilledButton(
              onPressed: g.phase == Phase.matchOver
                  ? onHome
                  : controller.nextHand,
              child: Text(button),
            ),
          ],
        ),
      ),
    );
  }
}

class _LastTrickSheet extends StatelessWidget {
  const _LastTrickSheet({required this.game});
  final Game game;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '${seatName(game.lastTrick.first.seat)} led, '
            '${seatName(game.lastWinner)} won '
            '${game.lastTrick.fold(0, (s, p) => s + p.card.points)} points',
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              for (final p in game.lastTrick)
                Column(
                  children: [
                    CardView(
                      p.card,
                      highlight: p.seat == game.lastWinner ? Palette.us : null,
                    ),
                    const SizedBox(height: 6),
                    Text(seatName(p.seat)),
                  ],
                ),
            ],
          ),
        ],
      ),
    ),
  );
}

class _ScoreSheet extends StatelessWidget {
  const _ScoreSheet({required this.game});
  final Game game;

  @override
  Widget build(BuildContext context) {
    final rows = game.history.reversed.toList();
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.6,
        ),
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
                        'Hand ${h.hand}: ${seatName(h.bidder)} bid ${h.bid}'
                        '${h.goal == h.bid ? '' : ' → ${h.goal}'}, '
                        'took ${h.points}',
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
      ),
    );
  }
}
