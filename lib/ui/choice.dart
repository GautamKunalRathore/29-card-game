import 'package:material_ui/material_ui.dart';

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

/// Something to switch on or off, with an optional line explaining it.
class Toggle extends StatelessWidget {
  const Toggle(
    this.title, {
    super.key,
    this.detail,
    required this.value,
    required this.onChanged,
  });
  final String title;
  final String? detail;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => SwitchListTile(
    contentPadding: EdgeInsets.zero,
    title: Text(title),
    subtitle: detail == null ? null : Text(detail!),
    value: value,
    onChanged: onChanged,
  );
}
