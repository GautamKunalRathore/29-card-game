import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:twentynine/engine/cards.dart';
import 'package:twentynine/engine/game.dart';
import 'package:twentynine/ui/card_view.dart';
import 'package:twentynine/ui/learn_screen.dart';

import 'support.dart';

/// Taps through whatever the table asks until [until] text appears.
Future<void> playUntil(WidgetTester tester, String until) async {
  for (var i = 0; i < 4000; i++) {
    if (find.textContaining(until).evaluate().isNotEmpty) return;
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
  ]) {
    testWidgets('a whole match can be played on a $name', (tester) async {
      setScreen(tester, size);
      final store = await testStore({'target': 3, 'speed': 'fast'});
      await tester.pumpWidget(app(store, textScale: scale));
      await tester.tap(find.text('Play'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Deal the cards'));
      await tester.tap(find.text('Deal the cards'));
      await tester.pump();
      await playUntil(tester, 'the match');
      expect(store.played, 1);
      expect(store.loadMatch(), isNull);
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
    await playUntil(tester, 'Last trick');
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
