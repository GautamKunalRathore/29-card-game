import 'package:material_ui/material_ui.dart';

import '../audio.dart';
import '../engine/ai.dart';
import '../store.dart';
import 'choice.dart';
import 'rules_screen.dart';
import 'style_screen.dart';
import 'theme.dart';

class PartnerChoice extends StatelessWidget {
  const PartnerChoice({super.key, required this.store});
  final Store store;

  @override
  Widget build(BuildContext context) => Choice(
    title: 'Your partner',
    values: RiskStyle.values,
    value: store.partner,
    label: (s) => s.label,
    blurb: '${store.partner.blurb}.',
    onChanged: (s) => store.partner = s,
  );
}

class MatchLength extends StatelessWidget {
  const MatchLength({super.key, required this.store});
  final Store store;

  @override
  Widget build(BuildContext context) => Choice(
    title: 'Match length',
    values: const [3, 6],
    value: store.target,
    label: (t) => t == 3 ? 'Quick (±3)' : 'Classic (±6)',
    onChanged: (t) => store.target = t,
  );
}

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    required this.store,
    this.audio = const GameAudio(),
  });
  final Store store;
  final GameAudio audio;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  Store get store => widget.store;

  /// Music starts here only once it is being chosen or turned up or down.
  late final _before = (store.music, store.musicVolume);

  @override
  void initState() {
    super.initState();
    _before;
    store.addListener(_preview);
  }

  @override
  void dispose() {
    store.removeListener(_preview);
    widget.audio.releaseMusic(this);
    super.dispose();
  }

  void _preview() {
    if ((store.music, store.musicVolume) != _before) {
      widget.audio.requestMusic(this);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Settings')),
    body: SafeArea(
      child: ListenableBuilder(
        listenable: store,
        builder: (context, _) => Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
              children: [
                HouseRules(store: store),
                SoundSettings(store: store, audio: widget.audio),
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => StyleScreen(store: store),
                    ),
                  ),
                  child: const Text('Table and cards'),
                ),
                const SizedBox(height: 24),
                Choice(
                  title: 'Screen during a match',
                  values: Rotation.values,
                  value: store.rotation,
                  label: (r) => r.label,
                  onChanged: (r) => store.rotation = r,
                ),
                PartnerChoice(store: store),
                Choice(
                  title: 'Opponents',
                  values: Difficulty.values,
                  value: store.difficulty,
                  label: (d) => d.label,
                  blurb: '${store.difficulty.blurb}.',
                  onChanged: (d) => store.difficulty = d,
                ),
                Choice(
                  title: 'Game speed',
                  values: Speed.values,
                  value: store.speed,
                  label: (s) => s.label,
                  onChanged: (s) => store.speed = s,
                ),
                Toggle(
                  'Hint button',
                  value: store.hints,
                  onChanged: (v) => store.hints = v,
                ),
                Toggle(
                  'Tap twice to play',
                  detail: 'The first tap picks a card, the second plays it',
                  value: store.tapTwice,
                  onChanged: (v) => store.tapTwice = v,
                ),
                Toggle(
                  'Vibrate',
                  value: store.haptics,
                  onChanged: (v) => store.haptics = v,
                ),
                const SizedBox(height: 16),
                Text(
                  'Works offline. No ads, no accounts, and nothing is sent to '
                  'us or anyone on the internet. Your match and settings stay '
                  'on this phone.',
                  style: TextStyle(color: context.look.soft),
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
        ),
      ),
    ),
  );
}
