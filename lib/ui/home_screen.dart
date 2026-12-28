import 'package:material_ui/material_ui.dart';

import '../audio.dart';
import '../controller.dart';
import '../engine/ai.dart';
import '../engine/cards.dart';
import '../engine/game.dart';
import '../friends/wireless.dart';
import '../store.dart';
import 'card_view.dart';
import 'friends_screen.dart';
import 'learn_screen.dart';
import 'score_board.dart';
import 'choice.dart';
import 'rules_screen.dart';
import 'settings_screen.dart';
import 'style_screen.dart';
import 'table_screen.dart';
import 'theme.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.store,
    this.think = thinkInBackground,
    this.audio = const GameAudio(),
    this.radio,
  });
  final Store store;
  final Think think;
  final GameAudio audio;

  /// How to reach other phones. Bluetooth unless a test says otherwise.
  final Wireless? radio;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  Store get store => widget.store;
  late final Wireless radio = widget.radio ?? BluetoothWireless();

  Future<void> _open(Widget screen) async {
    await Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => screen));
    if (mounted) setState(() {});
  }

  void _play(Game game) => _open(
    TableScreen(
      game: game,
      store: store,
      think: widget.think,
      audio: widget.audio,
    ),
  );

  Future<void> _newMatch() async {
    final start = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _NewMatchSheet(store: store),
    );
    if (start == true && mounted) {
      _play(Game(target: store.target, rules: store.rules));
    }
  }

  @override
  Widget build(BuildContext context) {
    final saved = store.loadMatch();
    final look = context.look;
    return Scaffold(
      body: DecoratedBox(
        decoration: BoxDecoration(gradient: look.felt),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(28),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const _Fan(),
                    const SizedBox(height: 28),
                    const Text(
                      '29',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 84,
                        height: 1,
                        fontWeight: FontWeight.w800,
                        color: Palette.us,
                      ),
                    ),
                    Text(
                      'The Indian card game',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 18, color: look.soft),
                    ),
                    const SizedBox(height: 36),
                    if (saved != null) ...[
                      FilledButton(
                        onPressed: () => _play(saved),
                        child: Text(
                          'Continue match  '
                          '(${signed(saved.scores[0])} : ${signed(saved.scores[1])})',
                        ),
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton(
                        onPressed: _newMatch,
                        child: const Text('New match'),
                      ),
                    ] else
                      FilledButton(
                        onPressed: _newMatch,
                        child: const Text('Play'),
                      ),
                    const SizedBox(height: 12),
                    OutlinedButton(
                      onPressed: () => _open(
                        FriendsScreen(
                          store: store,
                          radio: radio,
                          think: widget.think,
                          audio: widget.audio,
                        ),
                      ),
                      child: const Text('Play with friends'),
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton(
                      onPressed: () => _open(const LearnScreen()),
                      child: const Text('How to play'),
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton(
                      onPressed: () => _open(StyleScreen(store: store)),
                      child: const Text('Table and cards'),
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton(
                      onPressed: () => _open(
                        SettingsScreen(store: store, audio: widget.audio),
                      ),
                      child: const Text('Settings'),
                    ),
                    const SizedBox(height: 24),
                    Text(
                      store.played > 0
                          ? 'Matches won: ${store.won} of ${store.played}'
                                '${store.streak > 1 ? ', ${store.streak} in a row' : ''}'
                          : 'Offline and free, with no ads',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: look.soft),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Fan extends StatelessWidget {
  const _Fan();

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox(
      height: 146,
      child: Stack(
        alignment: Alignment.bottomCenter,
        children: [
          for (var i = 0; i < 4; i++)
            Transform.translate(
              offset: Offset((i - 1.5) * 48, (i - 1.5).abs() * 7),
              child: Transform.rotate(
                angle: (i - 1.5) * 0.16,
                child: CardView(
                  PlayingCard.of(Suit.values[i], PlayingCard.jack),
                  width: 88,
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

class _NewMatchSheet extends StatelessWidget {
  const _NewMatchSheet({required this.store});
  final Store store;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PartnerChoice(store: store),
            Choice(
              title: 'Opponents',
              values: Difficulty.values,
              value: store.difficulty,
              label: (d) => d.label,
              blurb: '${store.difficulty.blurb}.',
              onChanged: (d) => store.difficulty = d,
            ),
            MatchLength(store: store),
            HouseRules(store: store),
            if (store.loadMatch() != null) ...[
              const SizedBox(height: 8),
              const Text(
                'This replaces your unfinished match.',
                style: TextStyle(color: Palette.them),
              ),
            ],
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Deal the cards'),
            ),
          ],
        ),
      ),
    ),
  );
}
