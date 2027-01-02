import 'dart:convert';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:twentynine/audio.dart';
import 'package:twentynine/controller.dart';
import 'package:twentynine/engine/ai.dart';
import 'package:twentynine/engine/cards.dart';
import 'package:twentynine/engine/game.dart';
import 'package:twentynine/store.dart';
import 'package:twentynine/ui/hand.dart';
import 'package:twentynine/ui/home_screen.dart';
import 'package:twentynine/ui/theme.dart';

import 'dice.dart';

/// Plays until [stop] is true for a match started from the seed [from], or the
/// next seed in which that ever happens. Moves are made at random, which is
/// quick, unless computers of some [level] should think about them.
Game reach(
  bool Function(Game) stop, {
  Difficulty? level,
  Rules rules = const Rules(),
  int from = 1,
}) {
  for (var seed = from; ; seed++) {
    final r = Random(seed);
    final ai = level == null ? null : Ai(level, r);
    final g = Game(random: r, rules: rules);
    while (true) {
      if (stop(g)) return g;
      if (g.phase == Phase.matchOver) break;
      if (g.actor < 0) {
        g.nextHand();
      } else if (ai != null) {
        ai.act(g);
      } else {
        randomMove(g, r).apply(g);
      }
    }
  }
}

/// Whether a pair comes out if you show trump now. [holder] is who has it.
bool pairComes(Game g, [int? holder]) {
  if (g.actor != 0 || !g.canReveal) return false;
  final seat = (g.copy(Random(0))..revealTrump()).pairSeat;
  return holder == null ? seat >= 0 : seat == holder;
}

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
    for (final label in ['Next hand', 'Deal again', 'No', 'Show trump']) {
      final f = find.text(label);
      if (f.evaluate().isNotEmpty) target = f;
    }
    if (target == null) {
      final trump = find.byKey(const ValueKey(Suit.hearts));
      final bid = find.textContaining(RegExp(r'^Bid 1[678]$'));
      final buttons = find.descendant(
        of: find.byType(FilledButton),
        matching: bid,
      );
      if (trump.evaluate().isNotEmpty) {
        target = trump;
      } else if (buttons.evaluate().isNotEmpty) {
        target = buttons;
      } else if (find
          .widgetWithText(OutlinedButton, 'Pass')
          .evaluate()
          .isNotEmpty) {
        target = find.widgetWithText(OutlinedButton, 'Pass');
      } else {
        final cards = find.descendant(
          of: find.descendant(
            of: find.byType(Hand),
            matching: find.byType(AnimatedPositioned),
          ),
          matching: find.byWidgetPredicate(
            (w) => w is Semantics && w.properties.button == true,
          ),
        );
        if (cards.evaluate().isNotEmpty) {
          // The next card may cover all but its left edge.
          await tester.tapAt(
            tester.getTopLeft(cards.last) + const Offset(12, 24),
          );
        }
      }
    }
    if (target != null) await tester.tap(target.first, warnIfMissed: false);
    await tester.pump(const Duration(milliseconds: 400));
  }
  final shown = find.byType(Text).evaluate().map((e) {
    final text = e.widget as Text;
    return text.data ?? text.textSpan?.toPlainText();
  });
  fail('Never saw "$until", only ${shown.join(' | ')}');
}

ThemeData buildThemeForTest() => buildTheme(Look.of(TableTheme.night));
