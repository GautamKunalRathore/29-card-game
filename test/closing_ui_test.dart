import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:twentynine/audio.dart';
import 'package:twentynine/controller.dart';
import 'package:twentynine/engine/game.dart';
import 'package:twentynine/store.dart';
import 'package:twentynine/ui/result.dart';
import 'package:twentynine/ui/review_sheet.dart';
import 'package:twentynine/ui/table_screen.dart';

import 'support.dart';

/// Closing the round, and results that count double, as seen on the table.
void main() {
  bool yours(Game g) => g.actor == 0 && g.closing != null;

  /// One of every kind of screen, found once and used by several tests.
  late final Map<String, dynamic> plain, waives, theirs, rest, middle;
  late final Map<String, dynamic> swept, heavy, none;
  setUpAll(() async {
    await loadFonts();
    Map<String, dynamic> find(bool Function(Game) stop) => reach(stop).toJson();
    plain = find((g) => yours(g) && !g.closing!.waives && !g.closing!.rest);
    waives = find((g) => yours(g) && g.closing!.waives && g.closing!.made);
    theirs = find((g) => yours(g) && g.closing!.waives && !g.closing!.made);
    rest = find((g) => yours(g) && g.closing!.rest);
    middle = find((g) => yours(g) && g.trick.length == 2);
    swept = find((g) => g.phase == Phase.handOver && g.history.last.swept);
    heavy = find((g) => g.phase == Phase.handOver && g.history.last.heavy);
    none = find((g) => g.voidReason == VoidReason.noTrumpPoint);
  });

  late RecordingAudio audio;
  Future<Store> show(
    WidgetTester tester,
    Map<String, dynamic> state, {
    Size size = const Size(800, 360),
    double textScale = 1,
  }) async {
    setScreen(tester, size);
    audio = RecordingAudio();
    final store = await testStore({'speed': 'normal'});
    await tester.pumpWidget(
      app(
        store,
        textScale: textScale,
        home: TableScreen(
          game: Game.fromJson(state),
          store: store,
          think: thinkInline,
          audio: audio,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));
    return store;
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  }

  /// The button that leads on from a result. It may never be out of sight.
  Finder goOn() => find.byWidgetPredicate(
    (w) =>
        w is FilledButton &&
        switch (w.child) {
          Text(:final data) => const {
            'Next hand',
            'Deal again',
            'Play again',
          }.contains(data),
          _ => false,
        },
  );

  testWidgets('it is lit only when there is nothing left to play for', (
    tester,
  ) async {
    Finder lit() => find.byIcon(Icons.fast_forward_rounded);
    for (final size in const [Size(800, 360), Size(360, 720)]) {
      for (final (state, bright) in [
        (plain, true),
        (rest, true),
        (waives, false),
        (theirs, false),
      ]) {
        await show(tester, state, size: size);
        expect(find.text('Fast forward'), findsOneWidget);
        expect(lit(), bright ? findsOneWidget : findsNothing);
        await close(tester);
      }
    }
  });

  testWidgets('one tap ends a hand that is already decided', (tester) async {
    final g = Game.fromJson(plain), end = g.closing!;
    final store = await show(tester, plain);
    await tester.tap(find.text('Fast forward'));
    await tester.pump();
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.byType(HandOver), findsOneWidget);
    expect(find.textContaining('The round was closed early'), findsOneWidget);
    final saved = store.loadMatch() ?? g;
    expect(saved.history.last.closed, isTrue);
    expect(saved.history.last.delta, end.delta);
    final good = end.made == (teamOf(g.bidder) == 0);
    expect(audio.heard.where((s) => s == Sfx.handWon || s == Sfx.handLost), [
      good ? Sfx.handWon : Sfx.handLost,
    ]);
    // The cards nobody played can be looked at.
    await tester.tap(find.text('See every card'));
    await tester.pumpAndSettle();
    await tester.dragUntilVisible(
      find.text('Not played'),
      find.byType(ReviewSheet),
      const Offset(0, -200),
    );
    await close(tester);
  });

  testWidgets('giving up a double win or loss is asked first', (tester) async {
    for (final (state, text) in [
      (waives, 'could still take all 8 rounds'),
      (theirs, 'could still end below half'),
    ]) {
      await show(tester, state);
      await tester.tap(find.text('Fast forward'));
      await tester.pumpAndSettle();
      expect(find.textContaining(text), findsOneWidget);
      await tester.tap(find.text('Play on'));
      await tester.pumpAndSettle();
      expect(find.byType(HandOver), findsNothing);
      await tester.tap(find.text('Fast forward'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Fast forward'));
      await tester.pumpAndSettle();
      expect(find.byType(HandOver), findsOneWidget);
      expect(find.textContaining('instead of'), findsNothing);
      await close(tester);
    }
  });

  testWidgets('in the middle of a round, its cards go back', (tester) async {
    final store = await show(tester, middle);
    final before = Game.fromJson(middle);
    await tester.tap(find.text('Fast forward'));
    await tester.pumpAndSettle();
    final sure = find.widgetWithText(FilledButton, 'Fast forward');
    if (sure.evaluate().isNotEmpty) await tester.tap(sure);
    await tester.pumpAndSettle();
    expect(find.byType(HandOver), findsOneWidget);
    final after = store.loadMatch() ?? before;
    expect(after.trick, isEmpty);
    expect(after.hands.map((h) => h.length).toSet(), hasLength(1));
    await close(tester);
  });

  testWidgets('the hint says when there is nothing left to win', (
    tester,
  ) async {
    await show(tester, plain, size: const Size(360, 760));
    await tester.tap(find.byTooltip('Hint'));
    await tester.pump();
    expect(find.textContaining('certain. Fast forward'), findsOneWidget);
    await close(tester);
  });

  testWidgets('double results are explained, also in the history', (
    tester,
  ) async {
    for (final (state, text, short) in [
      (swept, 'took all 8 rounds, which wins', 'every round'),
      (heavy, 'less than half the bid, which costs', 'less than half'),
    ]) {
      final g = Game.fromJson(state);
      await show(tester, state);
      expect(find.textContaining(text), findsOneWidget);
      expect(g.history.last.delta.abs(), g.stake * 2);
      await tester.pumpWidget(
        app(
          await testStore(),
          home: Scaffold(
            body: ScoreSheet(game: g, seats: const Seats()),
          ),
        ),
      );
      expect(find.textContaining(short), findsAtLeastNWidgets(1));
      await close(tester);
    }
  });

  testWidgets('rules stored by version 1.4 move to the new usual ones', (
    tester,
  ) async {
    const old = <String, Object>{
      'rulePair': false,
      'ruleLastTrick': false,
      'ruleHalf': false,
      'ruleMinPoints': 'firstFour',
      'ruleHighBids': true,
    };
    final store = await testStore(old);
    expect(
      store.rules.toJson(),
      const Rules(pair: false, highBids: true).toJson(),
    );
    // Only once: what is chosen from now on stays.
    store.rules = store.rules.copyWith(
      lastTrickPoint: false,
      minPoints: MinPoints.firstFour,
    );
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getInt('rulesVersion'), 1);
    final again = (await Store.open()).rules;
    expect(
      (again.lastTrickPoint, again.minPoints, again.halfPenalty),
      (false, MinPoints.firstFour, true),
    );
  });

  // Anything that does not fit fails these tests by itself.
  for (final (size, scale) in [
    (const Size(568, 320), 1.0),
    (const Size(568, 320), 1.6),
    (const Size(320, 568), 1.0),
    (const Size(360, 640), 1.6),
    (const Size(1280, 800), 1.0),
    (const Size(800, 1280), 1.3),
  ]) {
    testWidgets('it all fits on ${size.width} x ${size.height} at $scale', (
      tester,
    ) async {
      for (final state in [plain, waives, theirs, rest, middle]) {
        await show(tester, state, size: size, textScale: scale);
        await tester.tap(find.text('Fast forward'));
        await tester.pumpAndSettle();
        final sure = find.widgetWithText(FilledButton, 'Fast forward');
        if (sure.evaluate().isNotEmpty) await tester.tap(sure);
        await tester.pumpAndSettle();
        expect(goOn().hitTestable(), findsOneWidget);
        await close(tester);
      }
      for (final state in [swept, heavy, none]) {
        await show(tester, state, size: size, textScale: scale);
        expect(goOn().hitTestable(), findsOneWidget);
        await close(tester);
      }
    });
  }
}
