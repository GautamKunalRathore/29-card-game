import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../controller.dart';
import '../engine/cards.dart';
import '../engine/game.dart';
import '../engine/move.dart';
import 'card_view.dart';
import 'felt.dart';
import 'theme.dart';

const _you = TableController.you;

/// Where the question to you is shown.
enum AskStyle {
  /// Upright: between the table and your cards.
  below,

  /// Sideways, before the first card is led: in the middle of the table.
  middle,

  /// Sideways, during play: a narrow column beside your cards.
  side,
}

/// What you are asked, with its buttons, or whose turn it is.
class ActionArea extends StatefulWidget {
  const ActionArea({super.key, required this.controller, required this.style});
  final TableController controller;
  final AskStyle style;

  /// Whether the middle of the table is free for a question.
  static bool inTheMiddle(TableController c) {
    final g = c.game;
    return c.shuffling ||
        g.phase.index < Phase.single.index ||
        g.phase == Phase.single && g.actor == _you && g.leader != _you;
  }

  @override
  State<ActionArea> createState() => _ActionAreaState();
}

class _ActionAreaState extends State<ActionArea> {
  int _amount = 0;

  /// The trump picked by a first tap when "Tap twice to play" is on.
  Object? _picked;

  bool get _side => widget.style == AskStyle.side;

  @override
  Widget build(BuildContext context) {
    final c = widget.controller, g = c.game;
    final child = c.yourTurn
        ? _Settle(
            key: ValueKey((g.phase, g.closing != null)),
            child: _yourTurn(),
          )
        : _waiting(c, g);
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: _side ? 2 : 8, vertical: 2),
      child: child,
    );
  }

  Widget _waiting(TableController c, Game g) {
    if (c.shuffling) return _prompt('Shuffling', const [], soft: true);
    if (c.resting != null) {
      // Sideways this is shown on the table, where there is more room.
      return _side ? const SizedBox() : RoundWon(controller: c);
    }
    if (Shown.wanted(c)) {
      return _side
          ? const SizedBox()
          : FittedBox(
              fit: BoxFit.scaleDown,
              child: Shown(controller: c),
            );
    }
    if (g.actor < 0) return _prompt('', const []);
    final who = c.seats.name(g.actor);
    if (c.waitingLong) {
      return _prompt('$who is taking long', [
        _secondary('Play for them', c.playForFriend),
      ], soft: true);
    }
    final text = switch (g.phase) {
      // Your own move is on its way to the host.
      _ when g.actor == _you => '',
      Phase.chooseTrump => '$who is choosing trump',
      Phase.doubling => '$who may double',
      Phase.redoubling => '$who may redouble',
      Phase.bidding => '$who is bidding',
      Phase.single => c.withFriends ? '$who may play single' : 'Dealing',
      _ when g.sittingOut == _you =>
        _side
            ? '${c.seats.name(2)} plays single'
            : '${c.seats.name(2)} plays single. You sit this hand out',
      _ => "$who's turn",
    };
    return _prompt(text, const [], soft: true);
  }

  Widget _yourTurn() {
    final c = widget.controller, g = c.game, seats = c.seats;
    switch (g.phase) {
      case Phase.bidding:
        if (g.canMatch) {
          return _prompt(
            '${seats.name(g.challenger)} bid ${g.bid}. Keep the bid?',
            [
              _secondary('Pass', () => c.act(const Move.pass())),
              _primary('Match ${g.bid}', () => c.act(const Move.match())),
            ],
          );
        }
        final low = g.lowestBid;
        if (low == null) {
          return _prompt('The bid is already ${g.bid}', [
            _primary('Pass', () => c.act(const Move.pass())),
          ]);
        }
        final amount = _amount.clamp(low, g.maxBid);
        return _prompt(
          g.bid == 0
              ? 'Your bid?'
              : '${seats.does(g.holder, 'hold')} ${g.bid}. Go higher?',
          [
            _secondary('Pass', () => c.act(const Move.pass())),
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
                    c.act(Move.bid(amount));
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
                onTap: () => _choose(suit, Move.trump(suit)),
              ),
            if (g.rules.seventh)
              _picked == '7th'
                  ? _primary('7th card', () => c.act(const Move.seventh()))
                  : _secondary(
                      '7th card',
                      () => _choose('7th', const Move.seventh()),
                    ),
          ],
        );
      case Phase.doubling:
        return _prompt(
          '${seats.name(g.bidder)} bid ${g.bid}. Double the stake?',
          [
            _secondary('No', () => c.act(const Move.double_(yes: false))),
            _primary('Double', () => c.act(const Move.double_(yes: true))),
          ],
        );
      case Phase.redoubling:
        return _prompt('They doubled. Redouble to 4 points?', [
          _secondary('No', () => c.act(const Move.redouble(yes: false))),
          _primary('Redouble', () => c.act(const Move.redouble(yes: true))),
        ]);
      case Phase.single when g.leader != _you:
        return _prompt(
          'Play single for ${g.rules.singlePoints} points? No partner, no trump',
          [
            _secondary('No', () => c.act(const Move.single(yes: false))),
            _primary('Play single', () => c.act(const Move.single(yes: true))),
          ],
        );
      default:
        return _prompt(_playing(g), [
          if (g.canReveal)
            _primary('Show trump', () => c.act(const Move.open())),
          if (c.maySingle) _secondary('Play single', _askSingle),
          if (g.closing case final end?)
            // Lit up when there is nothing left to play for.
            end.waives
                ? _secondary('Fast forward', _close)
                : _FastForward(onTap: _close, narrow: _side),
        ]);
    }
  }

  String _playing(Game g) {
    if (g.mustTrump) {
      final has = g.legalCards.first.suit == g.trump;
      if (_side) return has ? 'Play a trump' : 'No trump? Any card';
      return has
          ? 'You showed trump, so play one'
          : 'You have no trump. Play any card';
    }
    if (g.canReveal) {
      return _side
          ? 'No ${g.ledSuit!.label}.\nAny card, or'
          : 'You have no ${g.ledSuit!.label}. Play a card, or';
    }
    if (g.soloist == _you) {
      return _side ? 'Win every round' : 'You play single. Win every round';
    }
    if (g.leadingSecretTrump) return 'Your lead, but not trump yet';
    if (g.closing case final end?) {
      if (_side) {
        return end.rest
            ? 'You win the rest'
            : end.made
            ? 'Bid made'
            : 'Bid failed';
      }
      if (end.rest) return 'Your cards win every round from here';
      final state = end.made ? 'Bid made' : 'Bid failed';
      return !end.waives
          ? '$state. Nothing left to play for'
          : end.made
          ? '$state. All 8 rounds would win ${g.raisedStake}'
          : '$state. Below half it costs ${g.raisedStake}';
    }
    final turn = g.trick.isEmpty ? 'Your lead' : 'Your turn';
    if (widget.controller.pairInWaiting && g.trumpOpen) {
      return '$turn. Win a round to show your pair';
    }
    return turn;
  }

  void _choose(Object trump, Move move) {
    final c = widget.controller;
    if (c.store.tapTwice && _picked != trump) {
      return setState(() => _picked = trump);
    }
    _picked = null;
    c.act(move);
  }

  /// You lead, so the button is next to your cards: better to ask again.
  Future<void> _askSingle() async {
    final c = widget.controller;
    final sure = await _confirm(
      'Play single?',
      '${c.seats.name(2)} puts their cards down and there is no trump. '
          'Win all 8 rounds for ${c.game.rules.singlePoints} points. Lose one '
          'and it costs ${c.game.rules.singlePoints}.',
      yes: 'Play single',
      no: 'Cancel',
    );
    if (sure && c.maySingle) c.act(const Move.single(yes: true));
  }

  /// Closing changes nothing, unless you give up a chance to do better.
  Future<void> _close() async {
    final c = widget.controller;
    final end = c.game.closing;
    if (end == null) return;
    if (end.waives) {
      final one = c.game.stake, two = c.game.raisedStake;
      final sure = await _confirm(
        'Fast forward?',
        end.made
            ? 'Your side could still take all 8 rounds, which wins $two '
                  'points. Ending it now wins $one.'
            : 'They could still end below half of their bid, which costs '
                  'them $two points. Ending it now costs them $one.',
        yes: 'Fast forward',
        no: 'Play on',
      );
      if (!sure) return;
    }
    if (c.yourTurn && c.game.closing != null) c.act(const Move.close());
  }

  /// Whether you are still here and tapped [yes].
  Future<bool> _confirm(
    String title,
    String text, {
    required String yes,
    required String no,
  }) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(text),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(no),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(yes),
          ),
        ],
      ),
    );
    return sure == true && mounted;
  }

  Widget _prompt(String text, List<Widget> buttons, {bool soft = false}) {
    final c = widget.controller;
    // Beside your cards there is no room for a hint. It goes on the table.
    final hint = _side ? null : c.hint?.text;
    return Column(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          hint ?? text,
          textAlign: TextAlign.center,
          textScaler: _side
              ? MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.15)
              : null,
          style: TextStyle(
            fontSize: _side ? 14.5 : 16,
            height: 1.25,
            fontWeight: FontWeight.w700,
            color: hint != null
                ? Palette.us
                : soft
                ? context.look.soft
                : Palette.text,
          ),
        ),
        if (buttons.isNotEmpty) const SizedBox(height: 5),
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 6,
          runSpacing: 6,
          children: buttons,
        ),
      ],
    );
  }

  Widget _primary(String label, VoidCallback onTap) => FilledButton(
    onPressed: onTap,
    style: _side ? _narrow : null,
    child: _label(label),
  );
  Widget _secondary(String label, VoidCallback onTap) => OutlinedButton(
    onPressed: onTap,
    style: _side ? _narrow : null,
    child: _label(label),
  );

  Widget _label(String text) =>
      _side ? FittedBox(fit: BoxFit.scaleDown, child: Text(text)) : Text(text);

  static final _narrow = ButtonStyle(
    minimumSize: WidgetStateProperty.all(const Size(double.infinity, 46)),
    padding: WidgetStateProperty.all(const EdgeInsets.symmetric(horizontal: 6)),
  );
}

/// Ends a hand that is already decided. It glows a few times, so that nobody
/// plays on for nothing.
class _FastForward extends StatefulWidget {
  const _FastForward({required this.onTap, required this.narrow});
  final VoidCallback onTap;
  final bool narrow;

  @override
  State<_FastForward> createState() => _FastForwardState();
}

class _FastForwardState extends State<_FastForward>
    with SingleTickerProviderStateMixin {
  late final _glow = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    MediaQuery.disableAnimationsOf(context) ? _glow.value = 1 : _glow.forward();
  }

  @override
  void dispose() {
    _glow.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final icon = Icon(
      Icons.fast_forward_rounded,
      size: widget.narrow ? 20 : 26,
    );
    const label = Text('Fast forward');
    return AnimatedBuilder(
      animation: _glow,
      builder: (context, child) {
        // Three times up and down, and it stays lit.
        final wave = (1 - cos(_glow.value * 5 * pi)) / 2;
        return DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            boxShadow: [
              BoxShadow(
                color: Palette.us.withValues(alpha: 0.25 + 0.55 * wave),
                blurRadius: 6 + 10 * wave,
                spreadRadius: 1 + 2 * wave,
              ),
            ],
          ),
          child: child,
        );
      },
      child: widget.narrow
          ? FilledButton(
              onPressed: widget.onTap,
              style: _ActionAreaState._narrow,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  icon,
                  const FittedBox(fit: BoxFit.scaleDown, child: label),
                ],
              ),
            )
          : FilledButton.icon(
              onPressed: widget.onTap,
              icon: icon,
              label: label,
            ),
    );
  }
}

/// A light bulb that glows while there is something to ask.
class HintButton extends StatelessWidget {
  const HintButton({super.key, required this.controller});
  final TableController controller;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    return IconButton(
      onPressed: c.yourTurn && !c.hintLoading ? c.askHint : null,
      tooltip: 'Hint',
      color: Palette.us,
      disabledColor: c.hintLoading ? Palette.us : context.look.line,
      icon: Icon(
        c.hint != null || c.hintLoading
            ? Icons.lightbulb
            : Icons.lightbulb_outline,
      ),
    );
  }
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
