import 'package:material_ui/material_ui.dart';

import '../audio.dart';
import '../engine/ai.dart';
import '../engine/game.dart';
import '../store.dart';
import 'style_screen.dart';
import 'theme.dart';

/// A titled row of options, with an optional line explaining the choice.
class Choice<T> extends StatelessWidget {
  const Choice({
    super.key,
    required this.title,
    required this.values,
    required this.value,
    required this.label,
    required this.onChanged,
    this.blurb,
  });
  final String title;
  final List<T> values;
  final T value;
  final String Function(T) label;
  final ValueChanged<T> onChanged;
  final String? blurb;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 20),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        SegmentedButton<T>(
          showSelectedIcon: false,
          segments: [
            for (final v in values)
              ButtonSegment(
                value: v,
                label: FittedBox(fit: BoxFit.scaleDown, child: Text(label(v))),
              ),
          ],
          selected: {value},
          onSelectionChanged: (s) => onChanged(s.first),
        ),
        if (blurb case final text?) ...[
          const SizedBox(height: 6),
          Text(text, style: TextStyle(color: context.look.soft)),
        ],
      ],
    ),
  );
}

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

/// All house rules, folded away until somebody wants them.
class HouseRules extends StatelessWidget {
  const HouseRules({super.key, required this.store});
  final Store store;

  @override
  Widget build(BuildContext context) => ExpansionTile(
    tilePadding: EdgeInsets.zero,
    shape: const Border(),
    title: const Text(
      'House rules',
      style: TextStyle(fontWeight: FontWeight.w700),
    ),
    children: [RuleSwitches(store: store)],
  );
}

class RuleSwitches extends StatelessWidget {
  const RuleSwitches({super.key, required this.store});
  final Store store;

  @override
  Widget build(BuildContext context) {
    final r = store.rules;
    return Column(
      children: [
        Choice(
          title: 'Shuffle again if someone has no points',
          values: MinPoints.values,
          value: r.minPoints,
          label: (m) => m.label,
          blurb: switch (r.minPoints) {
            MinPoints.off => 'The hand is played whatever the cards are.',
            MinPoints.firstFour =>
              'Everyone needs a J, 9, A or 10 among their first four cards. '
                  'If the 7th card is trump, the bidder needs one in that suit.',
            MinPoints.allEight =>
              'Everyone needs a J, 9, A or 10 once all cards are dealt. If '
                  'the 7th card is trump, the bidder needs one in that suit.',
          },
          onChanged: (m) => store.rules = r.copyWith(minPoints: m),
        ),
        _switch(
          '7th card trump',
          'The bidder may let their 7th card decide',
          r.seventh,
          (v) => store.rules = r.copyWith(seventh: v),
        ),
        _switch(
          'Single hand',
          'Play alone without trump for 3 points',
          r.single,
          (v) => store.rules = r.copyWith(single: v),
        ),
        _switch(
          'King and Queen pair',
          'Showing it moves the bid by 4, but not below 16',
          r.pair,
          (v) => store.rules = r.copyWith(pair: v),
        ),
        _switch(
          'Double and redouble',
          'Raises the stake to 2 or 4',
          r.doubling,
          (v) => store.rules = r.copyWith(doubling: v),
        ),
        _switch(
          'Dealer must bid',
          'Plays at 16 if the others pass',
          r.dealerMustBid,
          (v) => store.rules = r.copyWith(dealerMustBid: v),
        ),
        _switch(
          'Last round point',
          '1 extra point, so bids go up to 29',
          r.lastTrickPoint,
          (v) => store.rules = r.copyWith(lastTrickPoint: v),
        ),
        _switch(
          'High bids count double',
          'Bids of ${Rules.highBid} or more start at 2 points',
          r.highBids,
          (v) => store.rules = r.copyWith(highBids: v),
        ),
        _switch(
          'All 8 rounds',
          'Bidders who take every round win double',
          r.sweep,
          (v) => store.rules = r.copyWith(sweep: v),
        ),
        _switch(
          'Heavy loss',
          'Taking less than half the bid costs double',
          r.halfPenalty,
          (v) => store.rules = r.copyWith(halfPenalty: v),
        ),
        _switch(
          'Trump has to wait',
          "The bidder can't lead trump before it is open",
          r.trumpWaits,
          (v) => store.rules = r.copyWith(trumpWaits: v),
        ),
      ],
    );
  }
}

Widget _switch(
  String title,
  String? detail,
  bool value,
  ValueChanged<bool> onChanged,
) => SwitchListTile(
  contentPadding: EdgeInsets.zero,
  title: Text(title),
  subtitle: detail == null ? null : Text(detail),
  value: value,
  onChanged: onChanged,
);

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
                _switch(
                  'Hint button',
                  null,
                  store.hints,
                  (v) => store.hints = v,
                ),
                _switch(
                  'Tap twice to play',
                  'The first tap picks a card, the second plays it',
                  store.tapTwice,
                  (v) => store.tapTwice = v,
                ),
                _switch(
                  'Vibrate',
                  null,
                  store.haptics,
                  (v) => store.haptics = v,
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
