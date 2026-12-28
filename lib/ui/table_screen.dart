import 'dart:math';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../audio.dart';
import '../awake.dart';
import '../controller.dart';
import '../engine/game.dart';
import '../store.dart';
import 'actions.dart';
import 'card_view.dart';
import 'felt.dart';
import 'hand.dart';
import 'learn_screen.dart';
import 'result.dart';
import 'review_sheet.dart';
import 'score_board.dart';
import 'settings_screen.dart';
import 'style_screen.dart';
import 'theme.dart';

class TableScreen extends StatefulWidget {
  /// A match against the computer, which runs here.
  const TableScreen({
    super.key,
    required Game this.game,
    required this.store,
    this.think = thinkInBackground,
    this.audio = const GameAudio(),
  }) : controller = null,
       onInvite = null,
       leaving = 'It is saved. You can continue it any time.',
       music = true;

  /// A match with friends, run by [controller] outside of this screen.
  const TableScreen.friends({
    super.key,
    required TableController this.controller,
    required this.store,
    required this.leaving,
    this.audio = const GameAudio(),
    this.music = true,
    this.onInvite,
  }) : game = null,
       think = thinkInBackground;

  final Game? game;
  final TableController? controller;
  final Store store;
  final Think think;
  final GameAudio audio;

  /// Lets more phones find this table. Only the host can do that.
  final VoidCallback? onInvite;

  /// What happens to the match if you leave.
  final String leaving;

  /// Several phones round one table should not all play music.
  final bool music;

  @override
  State<TableScreen> createState() => _TableScreenState();
}

class _TableScreenState extends State<TableScreen> {
  late final TableController controller =
      widget.controller ??
      GameController(
        widget.game!,
        widget.store,
        think: widget.think,
        audio: widget.audio,
      );
  Rotation? _applied;

  /// A table with friends sees to this by itself.
  late final Awake? _awake = widget.controller == null ? Awake() : null;

  @override
  void initState() {
    super.initState();
    widget.store.addListener(_applyRotation);
    _applyRotation();
    if (widget.music) widget.audio.requestMusic(this);
    _awake?.start();
  }

  @override
  void dispose() {
    _awake?.stop();
    widget.audio.releaseMusic(this);
    widget.store.removeListener(_applyRotation);
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    if (widget.controller == null) controller.dispose();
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
    final own = widget.controller == null;
    final leave = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(own ? 'Leave the match?' : 'Leave the table?'),
        content: Text(widget.leaving),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Stay'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(own ? 'Save and leave' : 'Leave'),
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

  void _rules() => _sheet(
    FractionallySizedBox(
      heightFactor: 0.9,
      child: RulesList(match: controller.game.rules),
    ),
  );
  void _scores() =>
      _sheet(ScoreSheet(game: controller.game, seats: controller.seats));
  void _review() =>
      _sheet(ReviewSheet(game: controller.game, seats: controller.seats));
  void _settings() => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => SettingsScreen(store: widget.store, audio: widget.audio),
    ),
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
  void _mute() => widget.store.muted = !widget.store.muted;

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
    tooltip: controller.withFriends ? 'Leave table' : 'Leave match',
    icon: const Icon(Icons.arrow_back),
  );

  /// Buttons at the top right. Without [room] for it, mute goes in the menu.
  Widget _quick({required bool room}) {
    final mute = widget.store.muted ? 'Sound on' : 'Mute';
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (widget.store.hints) HintButton(controller: controller),
        if (room)
          IconButton(
            onPressed: _mute,
            tooltip: mute,
            icon: Icon(widget.store.muted ? Icons.volume_off : Icons.volume_up),
          ),
        PopupMenuButton<VoidCallback>(
          tooltip: 'Menu',
          color: context.look.panel,
          onSelected: (f) => f(),
          itemBuilder: (_) => [
            PopupMenuItem(
              value: _review,
              enabled: controller.game.tricks.isNotEmpty,
              child: const Text('Rounds so far'),
            ),
            PopupMenuItem(value: _scores, child: const Text('Score history')),
            PopupMenuItem(value: _rules, child: const Text('Rules')),
            PopupMenuItem(value: _looks, child: const Text('Change look')),
            PopupMenuItem(value: _rotate, child: const Text('Turn the table')),
            if (!room) PopupMenuItem(value: _mute, child: Text(mute)),
            if (widget.onInvite case final invite?)
              PopupMenuItem(
                value: invite,
                child: const Text('Let friends find this table'),
              ),
            PopupMenuItem(value: _settings, child: const Text('Settings')),
          ],
        ),
      ],
    );
  }

  /// Whether to show the result instead of the table. A misdeal needs none,
  /// it is dealt again right away.
  bool get _over => controller.handFinished && !controller.game.misdeal;

  Widget _board({required bool oneLine}) => ScoreBoard(
    game: controller.game,
    seats: controller.seats,
    onScores: _scores,
    onRounds: _review,
    oneLine: oneLine,
  );

  Widget _actions(AskStyle style) =>
      ActionArea(controller: controller, style: style);

  bool get _trump => TrumpTile.wanted(controller.game) && !controller.shuffling;

  Widget _middle({required bool sideways}) => _over
      ? HandOver(controller: controller, onHome: _leave, onReview: _review)
      : Felt(
          controller: controller,
          sideways: sideways,
          question: sideways && ActionArea.inTheMiddle(controller)
              ? _actions(AskStyle.middle)
              : null,
        );

  Widget _tall(BoxConstraints box) => Column(
    children: [
      Row(
        children: [
          _back,
          Expanded(
            child: Center(
              child: switch (controller.problem ?? controller.notice) {
                final note? => SizedBox(
                  height: 44,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Notice(note, maxWidth: box.maxWidth - 150),
                  ),
                ),
                null => ContractLine(
                  game: controller.game,
                  seats: controller.seats,
                ),
              },
            ),
          ),
          _quick(room: box.maxWidth > 340),
        ],
      ),
      SizedBox(
        height: (box.maxHeight * 0.115).clamp(70, 108),
        width: box.maxWidth - 16,
        child: _board(oneLine: false),
      ),
      const SizedBox(height: 4),
      Expanded(child: _middle(sideways: false)),
      if (!_over) ...[
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 116),
          child: Row(
            children: [
              if (_trump)
                Padding(
                  padding: const EdgeInsets.only(left: 10),
                  child: SizedBox(
                    width: 76,
                    height: 106,
                    child: TrumpTile(controller: controller),
                  ),
                ),
              Expanded(child: Center(child: _actions(AskStyle.below))),
            ],
          ),
        ),
        Hand(
          controller: controller,
          cardWidth: (min(box.maxWidth, 640) / 5).clamp(56, 104),
        ),
      ],
      const SizedBox(height: 10),
    ],
  );

  /// Sideways: the score along the top, the whole width for the table, and
  /// beside your cards trump on the left and the buttons on the right.
  Widget _wide(BoxConstraints box) {
    final bar = (box.maxHeight * 0.145).clamp(46.0, 80.0);
    final cardWidth = (box.maxHeight * 0.34 / CardView.ratio).clamp(
      50.0,
      150.0,
    );
    final corner = (box.maxWidth * 0.14).clamp(84.0, 170.0);
    final playing = !ActionArea.inTheMiddle(controller);
    final c = controller;
    return Column(
      children: [
        SizedBox(
          height: bar,
          child: Row(
            children: [
              _back,
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: _board(oneLine: true),
                ),
              ),
              _quick(room: box.maxWidth > 720),
            ],
          ),
        ),
        Expanded(child: _middle(sideways: true)),
        if (!_over)
          SizedBox(
            height: Hand.heightFor(cardWidth),
            child: Row(
              children: [
                SizedBox(
                  width: corner,
                  child: _trump
                      ? Padding(
                          padding: const EdgeInsets.fromLTRB(8, 2, 4, 2),
                          child: TrumpTile(controller: c),
                        )
                      : null,
                ),
                Expanded(
                  child: Hand(controller: c, cardWidth: cardWidth),
                ),
                SizedBox(
                  width: corner,
                  child: playing && !c.game.misdeal
                      ? Center(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: SizedBox(
                              width: corner - 8,
                              child: _actions(AskStyle.side),
                            ),
                          ),
                        )
                      : null,
                ),
              ],
            ),
          ),
        const SizedBox(height: 5),
      ],
    );
  }
}
