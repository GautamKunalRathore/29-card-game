import 'package:material_ui/material_ui.dart';

import '../audio.dart';
import '../engine/cards.dart';
import '../store.dart';
import 'card_back.dart';
import 'card_view.dart';
import 'settings_screen.dart';
import 'theme.dart';

/// Shows [child] as it would appear with another look.
class _WithLook extends StatelessWidget {
  const _WithLook({required this.look, required this.child});
  final Look look;
  final Widget child;

  @override
  Widget build(BuildContext context) => Theme(
    data: Theme.of(context).copyWith(extensions: [look]),
    child: child,
  );
}

/// A selectable picture with its name underneath.
class _Tile extends StatelessWidget {
  const _Tile({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    required this.child,
    this.width = 92,
  });
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Widget child;
  final double width;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    label: label,
    excludeSemantics: true,
    child: GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: SizedBox(
        width: width,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(15),
                border: Border.all(
                  color: selected ? Palette.us : Colors.transparent,
                  width: 3,
                ),
              ),
              child: child,
            ),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                style: TextStyle(
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w400,
                  color: selected ? Palette.us : Palette.text,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// The ready-made looks as small tables. Tapping one changes everything.
class PresetRow extends StatelessWidget {
  const PresetRow({super.key, required this.store});
  final Store store;

  @override
  Widget build(BuildContext context) => Wrap(
    alignment: WrapAlignment.center,
    spacing: 8,
    runSpacing: 12,
    children: [
      for (final p in LookPreset.values)
        _Tile(
          key: ValueKey(p),
          label: p.label,
          selected: p == store.preset,
          onTap: () => store.usePreset(p),
          width: 104,
          child: _PresetTable(
            look: Look.of(p.table, cards: p.cards, backStyle: p.back),
          ),
        ),
    ],
  );
}

class _PresetTable extends StatelessWidget {
  const _PresetTable({required this.look});
  final Look look;

  @override
  Widget build(BuildContext context) => _WithLook(
    look: look,
    child: Container(
      height: 66,
      decoration: BoxDecoration(
        gradient: look.felt,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: look.line),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const CardBack(width: 34),
          const SizedBox(width: 6),
          CardView(PlayingCard.parse('JH'), width: 34),
        ],
      ),
    ),
  );
}

class StyleScreen extends StatelessWidget {
  const StyleScreen({super.key, required this.store});
  final Store store;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Table and cards')),
    body: SafeArea(
      child: ListenableBuilder(
        listenable: store,
        builder: (context, _) => Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: Column(
              children: [
                const _Preview(),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                    children: _sections(context),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  List<Widget> _sections(BuildContext context) => [
    const _Heading('Ready-made looks', 'One tap changes everything'),
    PresetRow(store: store),
    const _Heading('Card faces', 'Mix your own from here down'),
    _wrap([
      for (final c in CardStyle.values)
        _Tile(
          key: ValueKey(c),
          label: c.label,
          selected: c == store.cards,
          onTap: () => store.cards = c,
          child: _WithLook(
            look: Look.of(
              store.theme,
              cards: c,
              fourColours: store.fourColours,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  widthFactor: 0.55,
                  child: CardView(PlayingCard.parse('QS'), width: 50),
                ),
                CardView(PlayingCard.parse('9H'), width: 50),
              ],
            ),
          ),
        ),
    ]),
    const SizedBox(height: 8),
    SwitchListTile(
      contentPadding: EdgeInsets.zero,
      title: const Text('Four suit colours'),
      subtitle: const Text(
        'Green clubs and blue diamonds, easier to tell apart',
      ),
      value: store.fourColours,
      onChanged: (v) => store.fourColours = v,
    ),
    const _Heading('Card backs'),
    _wrap([
      for (final b in BackStyle.values)
        _Tile(
          key: ValueKey(b),
          label: b.label,
          selected: b == store.backStyle,
          onTap: () => store.backStyle = b,
          child: Center(child: CardBack(width: 60, style: b)),
        ),
    ]),
    const _Heading('Back colour'),
    _wrap([
      for (final c in BackColour.values)
        _Tile(
          key: ValueKey(c),
          label: c.label,
          selected: c == store.backColour,
          onTap: () => store.backColour = c,
          child: Container(
            height: 34,
            decoration: BoxDecoration(
              color: c.value == null
                  ? Look.of(store.theme).back
                  : Color(c.value!),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: context.look.line),
            ),
          ),
        ),
    ]),
    const _Heading('Table'),
    _wrap([
      for (final t in TableTheme.values)
        _Tile(
          key: ValueKey(t),
          label: t.label,
          selected: t == store.theme,
          onTap: () => store.theme = t,
          child: Container(
            height: 52,
            decoration: BoxDecoration(
              gradient: Look.of(t).felt,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Look.of(t).line),
            ),
          ),
        ),
    ]),
  ];

  static Widget _wrap(List<Widget> tiles) => Wrap(
    alignment: WrapAlignment.center,
    spacing: 10,
    runSpacing: 12,
    children: tiles,
  );
}

class _Heading extends StatelessWidget {
  const _Heading(this.title, [this.detail]);
  final String title;
  final String? detail;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 24, bottom: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
        ),
        if (detail case final text?)
          Text(text, style: TextStyle(color: context.look.soft)),
      ],
    ),
  );
}

/// The current mix, always in view while choosing.
class _Preview extends StatelessWidget {
  const _Preview();

  @override
  Widget build(BuildContext context) {
    final look = context.look;
    final short = MediaQuery.sizeOf(context).height < 480;
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: EdgeInsets.all(short ? 6 : 14),
      height: short ? 84 : 132,
      width: double.infinity,
      decoration: BoxDecoration(
        gradient: look.felt,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: look.line),
      ),
      child: FittedBox(
        child: Row(
          children: [
            const CardBack(width: 66),
            const SizedBox(width: 14),
            for (final code in ['JS', '9H', 'AC', '10D', 'KH'])
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                child: CardView(PlayingCard.parse(code), width: 66),
              ),
          ],
        ),
      ),
    );
  }
}

/// Quick switcher used at the table.
class LookSheet extends StatelessWidget {
  const LookSheet({super.key, required this.store, required this.onMore});
  final Store store;
  final VoidCallback onMore;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            PresetRow(store: store),
            const SizedBox(height: 8),
            TextButton(
              onPressed: onMore,
              child: const Text('Choose cards, backs and table'),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Volume and music choices, shared by Settings.
class SoundSettings extends StatelessWidget {
  const SoundSettings({super.key, required this.store, required this.audio});
  final Store store;
  final GameAudio audio;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('Sound'),
        value: !store.muted,
        onChanged: (v) => store.muted = !v,
      ),
      if (!store.muted) ...[
        _volume(
          'Card sounds',
          store.effectsVolume,
          (v) => store.effectsVolume = v,
          // Hear the level just chosen.
          onDone: () => audio.play(Sfx.card),
        ),
        Choice(
          title: 'Background music',
          values: MusicTrack.values,
          value: store.music,
          label: (m) => m.label,
          onChanged: (m) => store.music = m,
        ),
        if (store.music != MusicTrack.off)
          _volume(
            'Music volume',
            store.musicVolume,
            (v) => store.musicVolume = v,
          ),
      ],
    ],
  );

  static Widget _volume(
    String title,
    double value,
    ValueChanged<double> onChanged, {
    VoidCallback? onDone,
  }) => Row(
    children: [
      Expanded(flex: 2, child: Text(title)),
      Expanded(
        flex: 3,
        child: Slider(
          value: value,
          divisions: 10,
          label: '${(value * 100).round()}%',
          semanticFormatterCallback: (v) =>
              '$title ${(v * 100).round()} percent',
          onChanged: onChanged,
          onChangeEnd: onDone == null ? null : (_) => onDone(),
        ),
      ),
    ],
  );
}
