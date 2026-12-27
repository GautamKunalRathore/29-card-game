import 'package:material_ui/material_ui.dart';

import '../engine/ai.dart';
import '../engine/cards.dart';
import '../store.dart';
import 'card_view.dart';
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

class RuleSwitches extends StatelessWidget {
  const RuleSwitches({super.key, required this.store});
  final Store store;

  @override
  Widget build(BuildContext context) {
    final r = store.rules;
    return Column(
      children: [
        _switch(
          'King and Queen pair',
          'Moves the target by 4',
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
          'Last trick point',
          '1 extra point, so bids go up to 29',
          r.lastTrickPoint,
          (v) => store.rules = r.copyWith(lastTrickPoint: v),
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

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key, required this.store});
  final Store store;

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
                const _Preview(),
                const SizedBox(height: 20),
                const Text(
                  'Table',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    for (final t in TableTheme.values)
                      Expanded(
                        child: _Swatch(
                          theme: t,
                          selected: t == store.theme,
                          onTap: () => store.theme = t,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 20),
                Choice(
                  title: 'Cards',
                  values: CardStyle.values,
                  value: store.cards,
                  label: (c) => c.label,
                  onChanged: (c) => store.cards = c,
                ),
                _switch(
                  'Four suit colours',
                  'Blue diamonds and green clubs, easier to tell apart',
                  store.fourColours,
                  (v) => store.fourColours = v,
                ),
                const SizedBox(height: 16),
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
                  'Works offline. No ads, no accounts, no data collected. '
                  'Your match and settings stay on this phone.',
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

class _Preview extends StatelessWidget {
  const _Preview();

  @override
  Widget build(BuildContext context) => Center(
    child: FittedBox(
      child: Row(
        children: [
          for (final code in ['JS', '9H', 'AC', 'QD'])
            Padding(
              padding: const EdgeInsets.all(4),
              child: CardView(PlayingCard.parse(code)),
            ),
          const Padding(padding: EdgeInsets.all(4), child: CardBack()),
        ],
      ),
    ),
  );
}

class _Swatch extends StatelessWidget {
  const _Swatch({
    required this.theme,
    required this.selected,
    required this.onTap,
  });
  final TableTheme theme;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final look = Look.of(theme);
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: Column(
            children: [
              Container(
                height: 48,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  gradient: RadialGradient(colors: [look.panel, look.deep]),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: selected ? Palette.us : look.line,
                    width: selected ? 3 : 1,
                  ),
                ),
                child: Container(width: 16, height: 23, color: look.back),
              ),
              const SizedBox(height: 4),
              FittedBox(child: Text(theme.label)),
            ],
          ),
        ),
      ),
    );
  }
}
