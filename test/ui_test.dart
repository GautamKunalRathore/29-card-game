import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:twentynine/controller.dart';
import 'package:twentynine/engine/ai.dart';
import 'package:twentynine/engine/cards.dart';
import 'package:twentynine/engine/game.dart';
import 'package:twentynine/store.dart';
import 'package:twentynine/ui/card_view.dart';
import 'package:twentynine/ui/learn_screen.dart';
import 'package:twentynine/ui/settings_screen.dart';
import 'package:twentynine/ui/table_screen.dart';

import 'support.dart';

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

void main() {
  setUpAll(loadFonts);

  for (final (name, size, scale) in [
    ('small phone', const Size(320, 568), 1.0),
    ('normal phone, large text', const Size(360, 760), 1.4),
    ('tablet', const Size(800, 1280), 1.0),
    ('small phone sideways', const Size(568, 320), 1.0),
    ('phone sideways, large text', const Size(800, 360), 1.3),
    ('tablet sideways', const Size(1280, 800), 1.0),
  ]) {
    testWidgets('a whole match can be played on a $name', (tester) async {
      setScreen(tester, size);
      final store = await testStore({'target': 3, 'speed': 'fast'});
      await tester.pumpWidget(app(store, textScale: scale));
      await tester.ensureVisible(find.text('Play'));
      await tester.pump();
      await tester.tap(find.text('Play'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Deal the cards'));
      await tester.tap(find.text('Deal the cards'));
      await tester.pump();
      await playUntil(tester, 'the match');
      expect(store.played, 1);
      expect(store.loadMatch(), isNull);
      await tester.ensureVisible(find.text('Back to home'));
      await tester.pump();
      await tester.tap(find.text('Back to home'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Matches won'), findsOneWidget);
    });
  }

  testWidgets('back asks first, and the match can be continued', (
    tester,
  ) async {
    setScreen(tester, const Size(360, 760));
    final store = await testStore();
    await tester.pumpWidget(app(store));
    await tester.tap(find.text('Play'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Deal the cards'));
    await tester.pump();
    await playUntil(tester, 'Tricks');
    final saved = store.loadMatch()!;

    await tester.binding.handlePopRoute();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Leave the match?'), findsOneWidget);
    await tester.tap(find.text('Stay'));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Leave the match?'), findsNothing);

    await tester.binding.handlePopRoute();
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('Save and leave'));
    await tester.pumpAndSettle();
    expect(store.loadMatch()!.handNo, saved.handNo);
    expect(store.loadMatch()!.tricksDone, greaterThan(0));
    await tester.tap(find.textContaining('Continue match'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Trump'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('hint, tap twice, card review and settings work in a match', (
    tester,
  ) async {
    setScreen(tester, const Size(800, 360));
    final store = await testStore({'tapTwice': true, 'speed': 'fast'});
    final g = Game(dealer: 3)..placeBid(17);
    for (var i = 0; i < 3; i++) {
      g.pass();
    }
    await tester.pumpWidget(
      app(
        store,
        home: TableScreen(game: g, store: store, think: thinkInline),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('Hint'));
    await tester.pump();
    await tester.pump();
    expect(find.textContaining('Hint: make'), findsOneWidget);

    final card = find.byWidgetPredicate(
      (w) => w is GestureDetector && w.onTap != null && w.child is CardView,
    );
    await tester.tap(card.first);
    await tester.pump(const Duration(milliseconds: 300));
    expect(g.phase, Phase.chooseTrump);
    await tester.tap(card.first);
    await tester.pump();
    expect(g.indicator, isNotNull);

    store.tapTwice = false;
    await playUntil(tester, 'See every card', orStopAt: 'Deal again');
    if (find.text('See every card').evaluate().isNotEmpty) {
      await tester.tap(find.text('See every card'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Every card of this hand'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pump(const Duration(seconds: 1));
    }
    await tester.tap(find.byTooltip('Menu'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('Settings'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Table'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('settings change the look and the partner', (tester) async {
    setScreen(tester, const Size(320, 1800));
    final store = await testStore();
    await tester.pumpWidget(app(store, home: SettingsScreen(store: store)));
    for (final t in TableTheme.values) {
      await tester.tap(find.text(t.label));
      await tester.pumpAndSettle();
      expect(store.theme, t);
    }
    await tester.tap(find.text('Large print'));
    await tester.tap(find.text('Bold'));
    await tester.tap(find.text('Four suit colours'));
    await tester.pumpAndSettle();
    expect(
      (store.cards, store.partner, store.fourColours),
      (CardStyle.large, RiskStyle.bold, true),
    );
  });

  testWidgets('house rules reach the new match', (tester) async {
    setScreen(tester, const Size(360, 760));
    final store = await testStore();
    await tester.pumpWidget(app(store));
    await tester.tap(find.text('Play'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('House rules'));
    await tester.tap(find.text('House rules'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Last trick point'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Last trick point'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Deal the cards'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Deal the cards'));
    await playUntil(tester, 'Tricks', orStopAt: 'Deal again');
    expect(store.loadMatch()!.maxBid, 29);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('a damaged save does not stop the app', (tester) async {
    final store = await testStore({'match': '{"v":1,"target":"oops"}'});
    await tester.pumpWidget(app(store));
    expect(find.text('Play'), findsOneWidget);
  });

  testWidgets('every lesson can be completed on a small phone', (tester) async {
    setScreen(tester, const Size(320, 568));
    final store = await testStore();
    await tester.pumpWidget(app(store, home: const LearnScreen()));
    for (final lesson in lessons) {
      expect(find.text(lesson.title), findsOneWidget);
      for (final code in [
        lesson.cards.firstWhere((c) => !lesson.right.contains(c)),
        ...lesson.right,
      ]) {
        final card = find.byWidgetPredicate(
          (w) =>
              w is GestureDetector &&
              w.child is CardView &&
              (w.child! as CardView).card == PlayingCard.parse(code),
        );
        await tester.ensureVisible(card);
        await tester.tap(card);
        await tester.pump();
      }
      expect(find.textContaining(lesson.why), findsOneWidget);
      final next = find.byType(FilledButton);
      await tester.ensureVisible(next);
      await tester.tap(next);
      await tester.pump();
    }
  });

  test('a saved match keeps its place', () {
    final g = Game(dealer: 3)..placeBid(17);
    expect(Game.fromJson(g.toJson()).actor, 1);
  });
}
