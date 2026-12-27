import 'package:material_ui/material_ui.dart';

import '../controller.dart';
import '../engine/ai.dart';
import '../engine/cards.dart';
import '../engine/game.dart';
import '../store.dart';
import 'card_view.dart';
import 'learn_screen.dart';
import 'table_screen.dart';
import 'theme.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.store,
    this.think = thinkInBackground,
  });
  final Store store;
  final Think think;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  Store get store => widget.store;

  Future<void> _open(Widget screen) async {
    await Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => screen));
    if (mounted) setState(() {});
  }

  void _play(Game game) =>
      _open(TableScreen(game: game, store: store, think: widget.think));

  Future<void> _newMatch() async {
    final start = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _NewMatchSheet(store: store),
    );
    if (start == true && mounted) _play(Game(target: store.target));
  }

  @override
  Widget build(BuildContext context) {
    final saved = store.loadMatch();
    return Scaffold(
      body: SafeArea(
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
                  const Text(
                    'The Indian card game',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 18, color: Palette.soft),
                  ),
                  const SizedBox(height: 40),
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
                    onPressed: () => _open(const LearnScreen()),
                    child: const Text('How to play'),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton(
                    onPressed: () => showModalBottomSheet<void>(
                      context: context,
                      isScrollControlled: true,
                      builder: (_) => SettingsSheet(store: store),
                    ),
                    child: const Text('Settings'),
                  ),
                  if (store.played > 0) ...[
                    const SizedBox(height: 28),
                    Text(
                      'Matches won: ${store.won} of ${store.played}',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Palette.soft),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Scores are shown the way players say them: +3, 0, −2.
String signed(int n) => n > 0 ? '+$n' : (n < 0 ? '−${-n}' : '0');

class _Fan extends StatelessWidget {
  const _Fan();

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox(
      height: 130,
      child: Stack(
        alignment: Alignment.bottomCenter,
        children: [
          for (var i = 0; i < 4; i++)
            Transform.translate(
              offset: Offset((i - 1.5) * 46, (i - 1.5).abs() * 6),
              child: Transform.rotate(
                angle: (i - 1.5) * 0.16,
                child: CardView(
                  PlayingCard.of(Suit.values[i], PlayingCard.jack),
                  width: 78,
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

class _Choice<T> extends StatelessWidget {
  const _Choice({
    required this.title,
    required this.values,
    required this.value,
    required this.label,
    required this.onChanged,
  });
  final String title;
  final List<T> values;
  final T value;
  final String Function(T) label;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
      const SizedBox(height: 8),
      SegmentedButton<T>(
        showSelectedIcon: false,
        segments: [
          for (final v in values)
            ButtonSegment(value: v, label: Text(label(v))),
        ],
        selected: {value},
        onSelectionChanged: (s) => onChanged(s.first),
        style: SegmentedButton.styleFrom(
          selectedBackgroundColor: Palette.us,
          selectedForegroundColor: Palette.deep,
          foregroundColor: Palette.text,
          side: const BorderSide(color: Palette.line),
        ),
      ),
    ],
  );
}

class _NewMatchSheet extends StatefulWidget {
  const _NewMatchSheet({required this.store});
  final Store store;

  @override
  State<_NewMatchSheet> createState() => _NewMatchSheetState();
}

class _NewMatchSheetState extends State<_NewMatchSheet> {
  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Choice(
              title: 'Computer players',
              values: Difficulty.values,
              value: store.difficulty,
              label: (d) => d.label,
              onChanged: (d) => setState(() => store.difficulty = d),
            ),
            const SizedBox(height: 8),
            Text(
              store.difficulty.blurb,
              style: const TextStyle(color: Palette.soft),
            ),
            const SizedBox(height: 20),
            _Choice(
              title: 'Match length',
              values: const [3, 6],
              value: store.target,
              label: (t) => t == 3 ? 'Quick (±3)' : 'Classic (±6)',
              onChanged: (t) => setState(() => store.target = t),
            ),
            if (store.loadMatch() != null) ...[
              const SizedBox(height: 16),
              const Text(
                'This replaces your unfinished match.',
                style: TextStyle(color: Palette.them),
              ),
            ],
            const SizedBox(height: 24),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Deal the cards'),
            ),
          ],
        ),
      ),
    );
  }
}

class SettingsSheet extends StatefulWidget {
  const SettingsSheet({super.key, required this.store});
  final Store store;

  @override
  State<SettingsSheet> createState() => _SettingsSheetState();
}

class _SettingsSheetState extends State<SettingsSheet> {
  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Choice(
              title: 'Game speed',
              values: Speed.values,
              value: store.speed,
              label: (s) => s.label,
              onChanged: (s) => setState(() => store.speed = s),
            ),
            const SizedBox(height: 12),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Vibrate on tap'),
              value: store.haptics,
              onChanged: (v) => setState(() => store.haptics = v),
            ),
            const SizedBox(height: 8),
            const Text(
              'Works offline. No ads, no accounts, no data collected. '
              'Your match and settings stay on this phone.',
              style: TextStyle(color: Palette.soft),
            ),
            TextButton(
              onPressed: () => showLicensePage(
                context: context,
                applicationName: '29 Card Game',
              ),
              child: const Text('Open-source licences'),
            ),
          ],
        ),
      ),
    );
  }
}
