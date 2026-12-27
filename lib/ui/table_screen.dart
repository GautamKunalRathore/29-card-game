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
import 'learn_screen.dart';
import 'review_sheet.dart';
import 'score_board.dart';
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

  Widget get _actions => _ActionArea(controller: controller, onRounds: _review);

  Widget _tall(BoxConstraints box) {
    final g = controller.game;
    // Short phones leave the round-by-round tally to the Rounds button.
    final roomy = box.maxHeight > 700;
    return Column(
      children: [
        Row(
          children: [
            _back,
            Expanded(
              child: Center(child: ContractLine(game: g)),
            ),
            _quick,
          ],
        ),
        SizedBox(
          height: roomy ? 166 : 96,
          width: min(box.maxWidth - 16, 330),
          child: _board(tally: roomy, contract: false),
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

  Widget _board({bool tally = true, bool contract = true}) => ScoreBoard(
    game: controller.game,
    onScores: _scores,
    onRounds: _review,
    tally: tally,
    contract: contract,
  );

  /// Sideways the table is on the left, the score and buttons on the right.
  Widget _wide(BoxConstraints box) {
    final rail = (box.maxWidth * 0.31).clamp(212.0, 380.0);
    final cardWidth = (box.maxHeight * 0.34 / CardView.ratio).clamp(
      56.0,
      150.0,
    );
    return Row(
      children: [
        Expanded(
          child: Column(
            children: [
              Expanded(child: _middle),
              if (!controller.handFinished)
                _Hand(controller: controller, cardWidth: cardWidth),
              const SizedBox(height: 6),
            ],
          ),
        ),
        SizedBox(
          width: rail,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(0, 2, 8, 6),
            child: Column(
              children: [
                SizedBox(
                  height: 44,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(children: [_back, _quick]),
                  ),
                ),
                const SizedBox(height: 2),
                _board(),
                Expanded(
                  child: Center(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: SizedBox(
                        width: rail - 8,
                        child: controller.handFinished ? null : _actions,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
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
        // Sideways, the seats at both ends must stay clear of the cards.
        final width = wide
            ? min(
                zone * 0.62 / CardView.ratio,
                (size.width - 150) / 3.12,
              ).clamp(38.0, 120.0)
            : (zone * 0.28).clamp(38.0, 120.0);
        final height = width * CardView.ratio;
        final centre = Offset(size.width / 2, top + zone / 2);
        final up = max(0.0, min(height * 0.55, (zone - height) / 2 - 2));
        // Room for Partner's name above the card played by Left.
        final slack = max(0.0, (zone - height) / 2 - 2);
        final down = wide ? min(slack, max(0.0, 46 - slack)) : 0.0;
        final spots = [
          centre + Offset(0, up),
          centre + Offset(width * 1.06, down),
          centre - Offset(0, up),
          centre + Offset(-width * 1.06, down),
        ];
        final edges = [
          Offset(size.width / 2, size.height + height),
          Offset(size.width + width, centre.dy),
          Offset(size.width / 2, -height),
          Offset(-width, centre.dy),
        ];
        return Stack(
          clipBehavior: Clip.hardEdge,
          children: [
            if (wide)
              Positioned(
                top: 2,
                right: size.width - centre.dx + width * 0.5 + 12,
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
            if (resting != null && !controller.gathering)
              Positioned(
                left: 0,
                right: 0,
                top: centre.dy - 17,
                child: Center(child: _RoundWon(game: g)),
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

/// Who took the round and what it was worth.
class _RoundWon extends StatelessWidget {
  const _RoundWon({required this.game});
  final Game game;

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
        '${seatName(seat)} ${seat == _you ? 'take' : 'takes'} it'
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
    // Lit up on their turn, and while a round they won is on the table.
    final acting = controller.resting == null
        ? g.actor == seat
        : g.lastWinner == seat;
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
    } else if (g.sittingOut == seat) {
      status = Text(
        'Sits out',
        style: TextStyle(fontSize: 13, height: 1.6, color: look.soft),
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
  const _ActionArea({required this.controller, required this.onRounds});
  final GameController controller;
  final VoidCallback onRounds;

  @override
  State<_ActionArea> createState() => _ActionAreaState();
}

class _ActionAreaState extends State<_ActionArea> {
  int _amount = 0;

  /// The trump picked by a first tap when "Tap twice to play" is on.
  Object? _picked;

  @override
  Widget build(BuildContext context) {
    final c = widget.controller, g = c.game;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: c.yourTurn
          ? _Settle(key: ValueKey(g.phase), child: _yourTurn(c, g))
          : _waiting(c, g),
    );
  }

  Widget _waiting(GameController c, Game g) {
    final text = c.resting != null
        ? '${seatName(g.lastWinner)} ${g.lastWinner == _you ? 'take' : 'takes'} the round'
        : g.actor < 0
        ? ''
        : c.shuffling
        ? 'Shuffling'
        : switch (g.phase) {
            Phase.chooseTrump => '${seatName(g.actor)} is choosing trump',
            Phase.doubling => '${seatName(g.actor)} may double',
            Phase.redoubling => '${seatName(g.actor)} may redouble',
            Phase.bidding => '${seatName(g.actor)} is bidding',
            Phase.single => 'Dealing',
            _ when g.sittingOut == _you =>
              'Partner plays single. You sit this hand out',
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
        return _prompt(
          g.rules.seventh
              ? 'Choose trump, or let your 7th card decide'
              : 'Choose trump. Only you will know it',
          [
            for (final suit in Suit.values)
              _SuitButton(
                suit: suit,
                lit: _picked == suit || c.hint?.suit == suit,
                onTap: () => _choose(suit, (g) => g.chooseTrump(suit)),
              ),
            if (g.rules.seventh)
              _picked == '7th'
                  ? _primary('7th card', () => c.act((g) => g.chooseSeventh()))
                  : _secondary(
                      '7th card',
                      () => _choose('7th', (g) => g.chooseSeventh()),
                    ),
          ],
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
      case Phase.single when g.leader != _you:
        return _prompt('Play single for 3 points? No partner, no trump', [
          _secondary('No', () => c.act((g) => g.answerSingle(false))),
          _primary('Play single', () => c.act((g) => g.answerSingle(true))),
        ]);
      default:
        final text = g.mustTrump
            ? (g.legalCards.first.suit == g.trump
                  ? 'You opened trump, so play one'
                  : 'You have no trump. Play any card')
            : g.canReveal
            ? "You can't follow suit. Play any card, or:"
            : g.soloist == _you
            ? 'You play single. Win every round'
            : g.trick.isEmpty
            ? 'Your lead'
            : 'Your turn';
        return _prompt(text, [
          if (g.canReveal)
            _primary('Open trump', () => c.act((g) => g.revealTrump())),
          if (c.maySingle) _secondary('Play single', _askSingle),
        ]);
    }
  }

  void _choose(Object trump, void Function(Game) move) {
    final c = widget.controller;
    if (c.store.tapTwice && _picked != trump) {
      return setState(() => _picked = trump);
    }
    _picked = null;
    c.act(move);
  }

  /// You lead, so the button is next to your cards: better to ask again.
  Future<void> _askSingle() async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Play single?'),
        content: const Text(
          'Partner puts their cards down and there is no trump. '
          'Win all 8 rounds for 3 points. Lose one and it costs 3.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Play single'),
          ),
        ],
      ),
    );
    final c = widget.controller;
    if (sure == true && mounted && c.maySingle) {
      c.act((g) => g.answerSingle(true));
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
          runSpacing: 6,
          children: buttons,
        ),
        Wrap(
          alignment: WrapAlignment.center,
          children: [
            if (c.yourTurn && c.store.hints)
              _small('Hint', c.hintLoading ? null : c.askHint),
            if (c.game.tricks.isNotEmpty) _small('Rounds', widget.onRounds),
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

/// Fades new buttons in and ignores taps until they are there, so that a
/// double tap on one question does not answer the next.
class _Settle extends StatelessWidget {
  const _Settle({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: 1),
    duration: const Duration(milliseconds: 400),
    builder: (context, t, child) => IgnorePointer(
      ignoring: t < 1,
      child: Opacity(opacity: t, child: child),
    ),
    child: child,
  );
}

class _SuitButton extends StatelessWidget {
  const _SuitButton({
    required this.suit,
    required this.lit,
    required this.onTap,
  });
  final Suit suit;
  final bool lit;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: suit.label,
    child: Material(
      color: Palette.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: lit
            ? const BorderSide(color: Palette.us, width: 4)
            : BorderSide.none,
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: ValueKey(suit),
        onTap: onTap,
        child: SizedBox(
          width: 48,
          height: 52,
          child: Center(child: SuitIcon(suit, size: 30)),
        ),
      ),
    ),
  );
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
    final legal = c.yourTurn ? g.legalCards : const <PlayingCard>[];
    final playing = legal.isNotEmpty;
    final out = g.sittingOut == _you;
    // A card picked by a first tap is let go once it cannot be used.
    if (!legal.contains(_picked)) _picked = null;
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
                      : legal.contains(card)
                      ? lift
                      : 0,
                  child: _DealIn(
                    order: i,
                    dealer: g.dealer,
                    child: Semantics(
                      button: legal.contains(card),
                      child: GestureDetector(
                        onTap: legal.contains(card)
                            ? () => _tap(card, (g) => g.play(card))
                            : null,
                        child: CardView(
                          card,
                          width: width,
                          dimmed: out || playing && !legal.contains(card),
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

/// Your own face-down 7th card, with a corner showing what it is.
class _HiddenTrump extends StatelessWidget {
  const _HiddenTrump({required this.card, required this.width});
  final PlayingCard card;
  final double width;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Your 7th card, face down, ${card.spoken}',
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
      final who = seatName(h.bidder);
      detail = h.single
          ? '$who played single and '
                '${h.made ? 'won all 8 rounds' : 'lost round ${h.points + 1}'}. '
                '${teamName(team)} ${signed(h.delta)}.'
          : '$side needed ${h.goal} and took ${h.points}. '
                '${teamName(team)} ${signed(h.delta)}.';
      if (g.phase == Phase.matchOver) {
        title = g.winner == 0 ? 'You win the match!' : 'They win the match';
        button = 'Play again';
      } else {
        title = h.single
            ? (h.made ? '$who won it alone!' : 'Single lost')
            : h.made
            ? '$side made the bid'
            : '$side missed the bid';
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
            _BigScore(game: g),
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

/// Both score cards, lighting up what the hand has changed.
class _BigScore extends StatelessWidget {
  const _BigScore({required this.game});
  final Game game;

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
                    from: game.phase == Phase.voided ? null : before[team],
                    target: game.target,
                    width: 74,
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
                      h.single
                          ? 'Hand ${h.hand}: ${seatName(h.bidder)} played '
                                'single, won ${h.points} of 8'
                          : 'Hand ${h.hand}: ${seatName(h.bidder)} bid '
                                '${h.bid}'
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
