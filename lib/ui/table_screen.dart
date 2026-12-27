import 'dart:math';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../audio.dart';
import '../controller.dart';
import '../engine/cards.dart';
import '../engine/game.dart';
import '../store.dart';
import 'card_back.dart';
import 'card_view.dart';
import 'celebration.dart';
import 'home_screen.dart';
import 'learn_screen.dart';
import 'review_sheet.dart';
import 'settings_screen.dart';
import 'style_screen.dart';
import 'theme.dart';

const _you = GameController.you;

class TableScreen extends StatefulWidget {
  const TableScreen({
    super.key,
    required this.game,
    required this.store,
    this.think = thinkInBackground,
    this.audio = const GameAudio(),
  });
  final Game game;
  final Store store;
  final Think think;
  final GameAudio audio;

  @override
  State<TableScreen> createState() => _TableScreenState();
}

class _TableScreenState extends State<TableScreen> {
  late final controller = GameController(
    widget.game,
    widget.store,
    think: widget.think,
    audio: widget.audio,
  );
  Rotation? _applied;

  @override
  void initState() {
    super.initState();
    widget.store.addListener(_applyRotation);
    _applyRotation();
    widget.audio.requestMusic(this);
  }

  @override
  void dispose() {
    widget.audio.releaseMusic(this);
    widget.store.removeListener(_applyRotation);
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    controller.dispose();
    super.dispose();
  }

  void _applyRotation() {
    final rotation = widget.store.rotation;
    if (rotation == _applied) return;
    _applied = rotation;
    const wide = [
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ];
    SystemChrome.setPreferredOrientations(switch (rotation) {
      Rotation.landscape => wide,
      Rotation.portrait => [DeviceOrientation.portraitUp],
      Rotation.auto => [DeviceOrientation.portraitUp, ...wide],
    });
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  }

  void _rotate() {
    final wide = MediaQuery.orientationOf(context) == Orientation.landscape;
    widget.store.rotation = wide ? Rotation.portrait : Rotation.landscape;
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
    useSafeArea: true,
    builder: (_) => child,
  );

  void _rules() =>
      _sheet(const FractionallySizedBox(heightFactor: 0.9, child: RulesList()));
  void _scores() => _sheet(_ScoreSheet(game: controller.game));
  void _review() => _sheet(ReviewSheet(game: controller.game));
  void _settings() => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => SettingsScreen(store: widget.store, audio: widget.audio),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final look = context.look;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _leave();
      },
      child: Scaffold(
        body: DecoratedBox(
          decoration: BoxDecoration(gradient: look.felt),
          child: SafeArea(
            child: ListenableBuilder(
              listenable: Listenable.merge([controller, widget.store]),
              builder: (context, _) => LayoutBuilder(
                builder: (context, box) => box.maxWidth > box.maxHeight
                    ? _wide(box)
                    : Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 640),
                          child: _tall(box),
                        ),
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget get _back => IconButton(
    onPressed: _leave,
    tooltip: 'Leave match',
    icon: const Icon(Icons.arrow_back),
  );

  void _looks() => _sheet(
    LookSheet(
      store: widget.store,
      onMore: () => Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => StyleScreen(store: widget.store),
        ),
      ),
    ),
  );

  Widget get _quick => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      IconButton(
        onPressed: _looks,
        tooltip: 'Change look',
        icon: const Icon(Icons.palette_outlined),
      ),
      IconButton(
        onPressed: () => widget.store.muted = !widget.store.muted,
        tooltip: widget.store.muted ? 'Sound on' : 'Mute',
        icon: Icon(widget.store.muted ? Icons.volume_off : Icons.volume_up),
      ),
      _menu,
    ],
  );

  Widget get _menu => PopupMenuButton<VoidCallback>(
    tooltip: 'Menu',
    color: context.look.panel,
    onSelected: (f) => f(),
    itemBuilder: (_) => [
      PopupMenuItem(value: _rotate, child: const Text('Turn the table')),
      PopupMenuItem(value: _scores, child: const Text('Score history')),
      PopupMenuItem(value: _rules, child: const Text('Rules')),
      PopupMenuItem(value: _settings, child: const Text('Settings')),
    ],
  );

  Widget get _middle => controller.handFinished
      ? _HandOver(controller: controller, onHome: _leave, onReview: _review)
      : _Felt(controller: controller);

  Widget get _actions => _ActionArea(controller: controller, onTricks: _review);

  Widget _tall(BoxConstraints box) {
    final g = controller.game;
    return Column(
      children: [
        Row(
          children: [
            _back,
            Expanded(
              child: InkWell(
                onTap: _scores,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    children: [
                      _Score(game: g, team: 0),
                      const SizedBox(width: 20),
                      _Score(game: g, team: 1),
                    ],
                  ),
                ),
              ),
            ),
            _quick,
          ],
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: _ContractBar(game: g),
        ),
        Expanded(child: _middle),
        if (!controller.handFinished) ...[
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 118),
            child: _actions,
          ),
          _Hand(
            controller: controller,
            cardWidth: (min(box.maxWidth, 640) / 5).clamp(56, 104),
          ),
        ],
        const SizedBox(height: 10),
      ],
    );
  }

  Widget _wide(BoxConstraints box) {
    final g = controller.game;
    final side = (box.maxWidth * 0.36).clamp(200.0, 380.0);
    final cardWidth = (box.maxHeight * 0.34 / CardView.ratio).clamp(
      56.0,
      150.0,
    );
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Row(
            children: [
              _back,
              InkWell(
                onTap: _scores,
                child: Row(
                  children: [
                    _Score(game: g, team: 0),
                    const SizedBox(width: 18),
                    _Score(game: g, team: 1),
                    const SizedBox(width: 18),
                  ],
                ),
              ),
              Expanded(child: _ContractBar(game: g)),
              _quick,
            ],
          ),
        ),
        Expanded(child: _middle),
        if (!controller.handFinished)
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: _Hand(controller: controller, cardWidth: cardWidth),
              ),
              SizedBox(
                width: side,
                height: _Hand.heightFor(cardWidth),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: SizedBox(width: side, child: _actions),
                ),
              ),
            ],
          ),
        const SizedBox(height: 6),
      ],
    );
  }
}

/// Match score with the card points taken this hand.
class _Score extends StatelessWidget {
  const _Score({required this.game, required this.team});
  final Game game;
  final int team;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Text.rich(
        TextSpan(
          children: [
            TextSpan(text: team == 0 ? 'Us ' : 'Them '),
            TextSpan(
              text: signed(game.scores[team]),
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: teamColor(team),
              ),
            ),
          ],
        ),
        style: const TextStyle(fontSize: 14, height: 1.2),
      ),
      Text(
        '${game.points[team]} pts',
        style: TextStyle(fontSize: 12, height: 1.2, color: context.look.soft),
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
    final g = game, look = context.look;
    if (g.bidder < 0) {
      return SizedBox(
        height: 54,
        child: Center(
          child: Text(
            'Match to ±${g.target}',
            style: TextStyle(color: look.soft),
          ),
        ),
      );
    }
    final team = teamOf(g.bidder);
    final got = g.points[team], need = g.goal - got;
    final left = g.maxBid - g.points[0] - g.points[1];
    final status = need <= 0
        ? 'bid made'
        : (need > left ? 'bid failed' : 'needs $need more');
    return Container(
      height: 54,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        color: look.deep.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Flexible(
                  child: FittedBox(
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
                ),
                const SizedBox(height: 5),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: g.goal == 0 ? 0 : (got / g.goal).clamp(0, 1),
                    minHeight: 6,
                    color: teamColor(team),
                    backgroundColor: look.line,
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
          FittedBox(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text('Trump', style: TextStyle(fontSize: 11, color: look.soft)),
                const SizedBox(height: 2),
                if (g.trump == null)
                  const Text('–')
                else if (g.trumpOpen || g.bidder == _you)
                  Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: g.trumpOpen ? Palette.card : look.soft,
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
    final resting = controller.resting;
    final plays = resting ?? g.trick;
    return LayoutBuilder(
      builder: (context, box) {
        final size = box.biggest;
        final wide = size.width > size.height * 1.4;
        // Upright, Partner sits above the trick; sideways, beside its top.
        final top = wide ? 0.0 : min(96.0, size.height * 0.3);
        final zone = size.height - top;
        final width = (wide ? zone * 0.62 / CardView.ratio : zone * 0.28).clamp(
          38.0,
          120.0,
        );
        final height = width * CardView.ratio;
        final centre = Offset(size.width / 2, top + zone / 2);
        final up = max(0.0, min(height * 0.55, (zone - height) / 2 - 2));
        final spots = [
          centre + Offset(0, up),
          centre + Offset(width * 1.06, 0),
          centre - Offset(0, up),
          centre - Offset(width * 1.06, 0),
        ];
        final edges = [
          Offset(size.width / 2, size.height + height),
          Offset(size.width + width, centre.dy),
          Offset(size.width / 2, -height),
          Offset(-width, centre.dy),
        ];
        final gained = resting == null
            ? 0
            : resting.fold(0, (s, p) => s + p.card.points) +
                  (g.tricksDone == 8 && g.rules.lastTrickPoint ? 1 : 0);
        return Stack(
          clipBehavior: Clip.hardEdge,
          children: [
            if (wide)
              Positioned(
                top: 2,
                right: size.width - centre.dx + width * 1.56 + 12,
                child: _Seat(controller: controller, seat: 2, inline: true),
              )
            else
              Align(
                alignment: Alignment.topCenter,
                child: _Seat(controller: controller, seat: 2),
              ),
            for (final (seat, x) in [(3, -0.98), (1, 0.98)])
              Align(
                alignment: Alignment(x, wide ? 0.4 : 0),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: _Seat(controller: controller, seat: seat),
                ),
              ),
            for (final p in plays)
              _TrickCard(
                key: ValueKey(p.card.id),
                from: edges[p.seat],
                to: controller.gathering ? edges[g.lastWinner] : spots[p.seat],
                size: Size(width, height),
                child: CardView(
                  p.card,
                  width: width,
                  highlight: resting != null && p.seat == g.lastWinner
                      ? teamColor(teamOf(p.seat))
                      : null,
                ),
              ),
            if (gained > 0 && !controller.gathering)
              Positioned(
                left: centre.dx - 26,
                top: centre.dy - 17,
                width: 52,
                height: 34,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: teamColor(teamOf(g.lastWinner)),
                    borderRadius: BorderRadius.circular(17),
                  ),
                  child: Center(
                    child: Text(
                      '+$gained',
                      textScaler: TextScaler.noScaling,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: Palette.onAccent,
                      ),
                    ),
                  ),
                ),
              ),
            if (controller.notice case final text?)
              Align(
                alignment: wide
                    ? const Alignment(0.62, -0.96)
                    : const Alignment(0, 0.97),
                child: _Notice(text, maxWidth: size.width * (wide ? 0.3 : 0.9)),
              ),
          ],
        );
      },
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
      constraints: BoxConstraints(maxWidth: maxWidth),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: Palette.us,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: const TextStyle(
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
  final GameController controller;
  final int seat;

  /// Name beside the avatar rather than under it.
  final bool inline;

  @override
  Widget build(BuildContext context) {
    final g = controller.game, look = context.look;
    final acting = g.actor == seat && controller.resting == null;
    final color = teamColor(teamOf(seat));
    final avatar = Stack(
      clipBehavior: Clip.none,
      children: [
        AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          width: 44,
          height: 44,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: acting ? color : look.deep,
            border: Border.all(color: acting ? color : look.line, width: 2),
          ),
          child: Text(
            seatName(seat)[0],
            textScaler: TextScaler.noScaling,
            style: TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.w800,
              color: acting ? Palette.onAccent : color,
            ),
          ),
        ),
        if (g.dealer == seat)
          const Positioned(left: -5, top: -3, child: _DealerChip()),
        if (g.bidder == seat && g.indicator != null)
          Positioned(
            right: -10,
            top: 14,
            child: Semantics(
              label: 'Holds the hidden trump',
              child: const CardBack(width: 21),
            ),
          ),
      ],
    );
    final call = g.calls[seat];
    final Widget status;
    if (g.phase == Phase.bidding) {
      status = Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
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
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: call > 0 ? Palette.black : look.soft,
          ),
        ),
      );
    } else {
      status = _MiniFan(count: g.hands[seat].length);
    }
    final name = Text(
      seatName(seat),
      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
    );
    if (inline) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          avatar,
          const SizedBox(width: 14),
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

/// Prompts and buttons.
class _ActionArea extends StatefulWidget {
  const _ActionArea({required this.controller, required this.onTricks});
  final GameController controller;
  final VoidCallback onTricks;

  @override
  State<_ActionArea> createState() => _ActionAreaState();
}

class _ActionAreaState extends State<_ActionArea> {
  int _amount = 0;

  @override
  Widget build(BuildContext context) {
    final c = widget.controller, g = c.game;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: c.yourTurn ? _yourTurn(c, g) : _waiting(c, g),
    );
  }

  Widget _waiting(GameController c, Game g) {
    final text = c.resting != null
        ? '${seatName(g.lastWinner)} ${g.lastWinner == _you ? 'win' : 'wins'} the trick'
        : g.actor < 0
        ? ''
        : c.shuffling
        ? 'Shuffling'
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
          return _prompt('The bid is already ${g.bid}', [
            _primary('Pass', () => c.act((g) => g.pass())),
          ]);
        }
        final amount = _amount.clamp(low, g.maxBid);
        return _prompt(
          g.bid == 0
              ? 'Your bid?'
              : '${seatName(g.holder)} ${g.holder == _you ? 'hold' : 'holds'} '
                    '${g.bid}. Go higher?',
          [
            _secondary('Pass', () => c.act((g) => g.pass())),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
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
                  IconButton(
                    tooltip: 'Raise bid',
                    onPressed: amount < g.maxBid
                        ? () => setState(() => _amount = amount + 1)
                        : null,
                    icon: const Icon(Icons.add),
                  ),
                ],
              ),
            ),
          ],
        );
      case Phase.chooseTrump:
        return _prompt('Choose trump: tap a card to hide it', const []);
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
    final c = widget.controller;
    return Column(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          c.hint?.text ?? text,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 16,
            height: 1.25,
            fontWeight: FontWeight.w700,
            color: c.hint != null
                ? Palette.us
                : soft
                ? context.look.soft
                : Palette.text,
          ),
        ),
        const SizedBox(height: 4),
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 6,
          children: buttons,
        ),
        Wrap(
          alignment: WrapAlignment.center,
          children: [
            if (c.yourTurn && c.store.hints)
              _small('Hint', c.hintLoading ? null : c.askHint),
            if (c.game.tricks.isNotEmpty) _small('Tricks', widget.onTricks),
          ],
        ),
      ],
    );
  }

  Widget _small(String label, VoidCallback? onTap) => TextButton(
    onPressed: onTap,
    style: TextButton.styleFrom(
      minimumSize: const Size(64, 40),
      padding: const EdgeInsets.symmetric(horizontal: 12),
    ),
    child: Text(label),
  );
  Widget _primary(String label, VoidCallback onTap) =>
      FilledButton(onPressed: onTap, child: Text(label));
  Widget _secondary(String label, VoidCallback onTap) =>
      OutlinedButton(onPressed: onTap, child: Text(label));
}

class _Hand extends StatefulWidget {
  const _Hand({required this.controller, required this.cardWidth});
  final GameController controller;
  final double cardWidth;

  static double heightFor(double cardWidth) =>
      cardWidth * (CardView.ratio + 0.29);

  @override
  State<_Hand> createState() => _HandState();
}

class _HandState extends State<_Hand> {
  /// The card picked by a first tap when "Tap twice to play" is on.
  PlayingCard? _picked;

  void _tap(PlayingCard card, void Function(Game) move) {
    if (widget.controller.store.tapTwice && _picked != card) {
      return setState(() => _picked = card);
    }
    _picked = null;
    widget.controller.act(move);
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller, g = c.game;
    final width = widget.cardWidth;
    final hand = sortedHand(g);
    final choosing = c.yourTurn && g.phase == Phase.chooseTrump;
    final playing = c.yourTurn && g.phase == Phase.playing;
    final legal = playing ? g.legalCards : const <PlayingCard>[];
    // A card picked by a first tap is let go once it cannot be used.
    if (!choosing && !legal.contains(_picked)) _picked = null;
    final hidden = g.bidder == _you ? g.indicator : null;
    final count = hand.length + (hidden == null ? 0 : 1);
    final lift = width * 0.16;
    return LayoutBuilder(
      builder: (context, box) {
        final room = box.maxWidth - 16;
        final step = count < 2
            ? 0.0
            : ((room - width) / (count - 1)).clamp(0.0, width * 0.92);
        final start = (box.maxWidth - width - step * (count - 1)) / 2;
        return SizedBox(
          height: _Hand.heightFor(width),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              if (hidden != null)
                Positioned(
                  left: start,
                  bottom: 0,
                  child: _HiddenTrump(card: hidden, width: width),
                ),
              for (final (i, card) in hand.indexed)
                AnimatedPositioned(
                  key: ValueKey(card.id),
                  duration: const Duration(milliseconds: 180),
                  left: start + step * (i + (hidden == null ? 0 : 1)),
                  bottom: _picked == card
                      ? lift * 1.8
                      : legal.contains(card) || choosing
                      ? lift
                      : 0,
                  child: _DealIn(
                    order: i,
                    dealer: g.dealer,
                    child: Semantics(
                      button: choosing || legal.contains(card),
                      child: GestureDetector(
                        onTap: choosing
                            ? () => _tap(card, (g) => g.chooseTrump(card))
                            : legal.contains(card)
                            ? () => _tap(card, (g) => g.play(card))
                            : null,
                        child: CardView(
                          card,
                          width: width,
                          dimmed: playing && !legal.contains(card),
                          highlight: c.hint?.card == card || _picked == card
                              ? Palette.us
                              : null,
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

/// New cards fly in one after another from whoever is dealing.
class _DealIn extends StatelessWidget {
  const _DealIn({
    required this.order,
    required this.dealer,
    required this.child,
  });
  final int order, dealer;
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
              ][dealer] *
              (1 - t),
          child: child,
        ),
      ),
      child: child,
    );
  }
}

/// Your own face-down trump, with a corner showing what it is.
class _HiddenTrump extends StatelessWidget {
  const _HiddenTrump({required this.card, required this.width});
  final PlayingCard card;
  final double width;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Hidden trump card, ${card.spoken}',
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

/// Result of a hand, a redeal, or the whole match.
class _HandOver extends StatelessWidget {
  const _HandOver({
    required this.controller,
    required this.onHome,
    required this.onReview,
  });
  final GameController controller;
  final VoidCallback onHome, onReview;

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
      detail =
          '$side needed ${h.goal} and took ${h.points}. '
          '${team == 0 ? 'Us' : 'Them'} ${signed(h.delta)}.';
      if (g.phase == Phase.matchOver) {
        title = g.winner == 0 ? 'You win the match!' : 'They win the match';
        button = 'Play again';
      } else {
        title = h.made ? '$side made the bid' : '$side missed the bid';
        button = 'Next hand';
      }
    }
    final result = Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 12),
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
            const SizedBox(height: 8),
            Text(
              detail,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 17, height: 1.4),
            ),
            const SizedBox(height: 16),
            _ScoreTrack(game: g),
            const SizedBox(height: 20),
            Wrap(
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
                FilledButton(
                  onPressed: g.phase == Phase.matchOver
                      ? controller.playAgain
                      : controller.nextHand,
                  child: Text(button),
                ),
              ],
            ),
          ],
        ),
      ),
    );
    return g.winner == 0
        ? Stack(
            children: [
              const Positioned.fill(child: Celebration()),
              result,
            ],
          )
        : result;
  }
}

/// Both teams on the road from minus to plus the match target.
class _ScoreTrack extends StatelessWidget {
  const _ScoreTrack({required this.game});
  final Game game;

  @override
  Widget build(BuildContext context) {
    final t = game.target;
    return Semantics(
      label: 'Us ${game.scores[0]}, them ${game.scores[1]}, match to $t',
      excludeSemantics: true,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: Column(
          children: [
            for (final team in [0, 1])
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    SizedBox(
                      width: 54,
                      child: FittedBox(
                        alignment: Alignment.centerLeft,
                        fit: BoxFit.scaleDown,
                        child: Text(team == 0 ? 'Us' : 'Them'),
                      ),
                    ),
                    for (var n = -t; n <= t; n++)
                      Expanded(
                        child: Container(
                          height: n == 0 ? 18 : 10,
                          margin: const EdgeInsets.symmetric(horizontal: 1.5),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(4),
                            color: _lit(game.scores[team], n)
                                ? teamColor(team)
                                : context.look.line.withValues(
                                    alpha: n == 0 ? 1 : 0.5,
                                  ),
                          ),
                        ),
                      ),
                    SizedBox(
                      width: 40,
                      child: Text(
                        signed(game.scores[team]),
                        textAlign: TextAlign.right,
                        textScaler: TextScaler.noScaling,
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: teamColor(team),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  static bool _lit(int score, int n) =>
      n != 0 && (score > 0 ? n > 0 && n <= score : n < 0 && n >= score);
}

class _ScoreSheet extends StatelessWidget {
  const _ScoreSheet({required this.game});
  final Game game;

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
    );
  }
}
