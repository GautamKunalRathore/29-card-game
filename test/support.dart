import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:twentynine/audio.dart';
import 'package:twentynine/controller.dart';
import 'package:twentynine/store.dart';
import 'package:twentynine/ui/card_view.dart';
import 'package:twentynine/ui/home_screen.dart';
import 'package:twentynine/ui/theme.dart';

Future<void> loadFonts() async {
  final manifest =
      jsonDecode(await rootBundle.loadString('FontManifest.json')) as List;
  for (final family in manifest.cast<Map<String, dynamic>>()) {
    final loader = FontLoader(family['family'] as String);
    for (final font in family['fonts'] as List) {
      loader.addFont(rootBundle.load((font as Map)['asset'] as String));
    }
    await loader.load();
  }
}

Future<Store> testStore([Map<String, Object> values = const {}]) async {
  SharedPreferences.setMockInitialValues({'difficulty': 'easy', ...values});
  return Store.open();
}

void setScreen(WidgetTester tester, Size size, {double ratio = 1}) {
  tester.view
    ..physicalSize = size * ratio
    ..devicePixelRatio = ratio;
  addTearDown(tester.view.reset);
}

Widget app(Store store, {Widget? home, double textScale = 1}) =>
    ListenableBuilder(
      listenable: store,
      builder: (context, _) => MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildTheme(Look.from(store)),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: home ?? HomeScreen(store: store, think: thinkInline),
      ),
    );

/// Remembers what would have been played.
class RecordingAudio extends GameAudio {
  final heard = <Sfx>[];
  final owners = <Object>{};

  @override
  void play(Sfx sound) => heard.add(sound);
  @override
  void requestMusic(Object owner) => owners.add(owner);
  @override
  void releaseMusic(Object owner) => owners.remove(owner);
}

/// Taps through whatever the table asks until [until] text appears.
Future<void> playUntil(
  WidgetTester tester,
  String until, {
  String? orStopAt,
}) async {
  for (var i = 0; i < 4000; i++) {
    if (find.textContaining(until).evaluate().isNotEmpty) return;
    if (orStopAt != null && find.text(orStopAt).evaluate().isNotEmpty) return;
    Finder? target;
    for (final label in ['Next hand', 'Deal again', 'No', 'Open trump']) {
      final f = find.text(label);
      if (f.evaluate().isNotEmpty) target = f;
    }
    if (target == null) {
      final bid = find.textContaining(RegExp(r'^Bid 1[678]$'));
      final buttons = find.descendant(
        of: find.byType(FilledButton),
        matching: bid,
      );
      if (buttons.evaluate().isNotEmpty) {
        target = buttons;
      } else if (find
          .widgetWithText(OutlinedButton, 'Pass')
          .evaluate()
          .isNotEmpty) {
        target = find.widgetWithText(OutlinedButton, 'Pass');
      } else {
        final cards = find.byWidgetPredicate(
          (w) => w is GestureDetector && w.onTap != null && w.child is CardView,
        );
        if (cards.evaluate().isNotEmpty) target = cards.last;
      }
    }
    if (target != null) await tester.tap(target.first, warnIfMissed: false);
    await tester.pump(const Duration(milliseconds: 400));
  }
  fail('Never saw "$until"');
}
