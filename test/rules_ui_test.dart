import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:twentynine/controller.dart';
import 'package:twentynine/engine/game.dart';
import 'package:twentynine/store.dart';
import 'package:twentynine/ui/card_view.dart';
import 'package:twentynine/ui/choice.dart';
import 'package:twentynine/ui/hand.dart';
import 'package:twentynine/ui/learn_screen.dart';
import 'package:twentynine/ui/rules_screen.dart';
import 'package:twentynine/ui/settings_screen.dart';
import 'package:twentynine/ui/table_screen.dart';

import 'support.dart';

/// One change to each of the usual rules.
const _changes = [
  Rules(pair: false),
  Rules(doubling: false),
  Rules(dealerMustBid: true),
  Rules(lastTrickPoint: false),
  Rules(seventh: false),
  Rules(single: false),
  Rules(highBids: true),
  Rules(halfPenalty: false),
  Rules(minPoints: MinPoints.off),
  Rules(minPoints: MinPoints.firstFour),
  Rules(trumpWaits: true),
  Rules(sweep: false),
  Rules(minBid: 15),
  Rules(minBid: 17),
  Rules(oneTurn: true),
  Rules(sameDealer: true),
  Rules(fourJacks: false),
  Rules(needTrumps: false),
  Rules(clockwise: true),
  Rules(seventhPoint: SeventhPoint.off),
  Rules(seventhPoint: SeventhPoint.another),
  Rules(openerTrumps: false),
  Rules(singlePoints: 6),
  Rules(singlePoints: 8),
  Rules(halfOfGoal: true),
  Rules(oneMore: true),
  Rules(lastOpens: false),
  Rules(pairWaits: true),
];

void main() {
  setUpAll(loadFonts);

  test('every change to the rules is put into words', () {
    expect(ruleNotes(const Rules()), isEmpty);
    final notes = [for (final r in _changes) ruleNotes(r)];
    for (final (i, n) in notes.indexed) {
      expect(n, hasLength(1), reason: '${_changes[i].toJson()}');
    }
    expect({for (final n in notes) n.single}, hasLength(_changes.length));
    // Each of the rules is among them.
    final usual = const Rules().toJson();
    for (var i = 0; i < usual.length; i++) {
      expect(_changes.any((r) => r.toJson()[i] != usual[i]), isTrue);
    }
  });

  Future<void> tap(WidgetTester tester, Finder f) async {
    const step = Duration(milliseconds: 400);
    await tester.ensureVisible(f);
    await tester.pump();
    await tester.tap(f);
    await tester.pumpAndSettle(step);
  }

  testWidgets('settings lead to the house rules, which are kept', (
    tester,
  ) async {
    setScreen(tester, const Size(360, 720));
    final store = await testStore();
    await tester.pumpWidget(app(store, home: SettingsScreen(store: store)));
    await tester.pumpAndSettle();
    // In sight without scrolling.
    await tester.tap(find.text('House rules: Usual'));
    await tester.pumpAndSettle();
    // What was asked for is what a new player gets.
    Toggle toggle(String title) =>
        tester.widget(find.widgetWithText(Toggle, title));
    expect(toggle('Last round gives 1 point').value, isTrue);
    expect(toggle('Below half of the bid costs more').value, isTrue);
    expect(find.text('Nobody deals twice in a row.'), findsOneWidget);
    expect(find.textContaining('you still need 10 points'), findsOneWidget);
    expect(find.text('My rules'), findsNothing);

    await tap(tester, find.text('Last round gives 1 point'));
    await tap(tester, find.text('6 points'));
    const mine = Rules(lastTrickPoint: false, singlePoints: 6);
    expect(store.rules, mine);
    // Trying a preset does not lose them.
    await tap(tester, find.text('Bangladesh'));
    expect(store.rules, RulePreset.bangladesh.rules);
    expect(find.textContaining('first 4 cards'), findsWidgets);
    await tap(tester, find.text('My rules'));
    expect(store.rules, mine);
    await tap(tester, find.text('Rule book'));
    expect((await Store.open()).rules, RulePreset.ruleBook.rules);
    expect((await Store.open()).myRules, mine);

    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.text('House rules: Rule book'), findsOneWidget);
    expect(find.textContaining('more changes'), findsOneWidget);
  });

  test('rules set in version 1.5 become "My rules"', () async {
    final store = await testStore({'rulesVersion': 1, 'ruleLastTrick': false});
    const mine = Rules(lastTrickPoint: false);
    expect(store.rules, mine);
    store.rules = RulePreset.westBengal.rules;
    expect(store.myRules, mine);
    store.rules = RulePreset.usual.rules;
    expect(store.myRules, mine);
    expect((await testStore()).myRules, isNull);
    // The rule book chosen before trump could open by itself is still that.
    (await testStore()).rules = RulePreset.ruleBook.rules;
    for (final later in ['rulePairWaits', 'ruleLastOpens']) {
      await (await SharedPreferences.getInstance()).remove(later);
      expect((await Store.open()).rules.preset, RulePreset.ruleBook);
    }
    // One switch used to stand for both checks of points.
    final off = await testStore({'rulesVersion': 1, 'ruleMinPoints': 'off'});
    expect(off.rules.seventhPoint, SeventhPoint.off);
  });

  testWidgets('every rule can be changed on the screen', (tester) async {
    setScreen(tester, const Size(360, 720));
    final store = await testStore();
    await tester.pumpWidget(app(store, home: RulesScreen(store: store)));
    final seen = <Rules>{};
    final switches = find.byType(Toggle);
    for (var i = 0; i < switches.evaluate().length; i++) {
      await tap(tester, switches.at(i));
      seen.add(store.rules);
      store.rules = const Rules();
      await tester.pumpAndSettle();
    }
    final options = find.byWidgetPredicate((w) => w is SegmentedButton);
    for (var i = 0; i < options.evaluate().length; i++) {
      final labels = find.descendant(
        of: options.at(i),
        matching: find.byType(Text),
      );
      for (var j = 0; j < labels.evaluate().length; j++) {
        await tap(tester, labels.at(j));
        if (store.rules != const Rules()) seen.add(store.rules);
        store.rules = const Rules();
        await tester.pumpAndSettle();
      }
    }
    expect(seen, _changes.toSet());
  });

  for (final (size, scale) in [
    (const Size(320, 568), 1.0),
    (const Size(320, 568), 2.0),
    (const Size(568, 320), 1.3),
    (const Size(1280, 800), 1.0),
  ]) {
    testWidgets('house rules fit on ${size.width} at $scale', (tester) async {
      setScreen(tester, size);
      final store = await testStore();
      for (final p in RulePreset.values) {
        store.rules = p.rules;
        await tester.pumpWidget(
          app(
            store,
            home: SettingsScreen(store: store),
            textScale: scale,
          ),
        );
        await tester.pumpAndSettle();
        await tap(tester, find.text('House rules: ${p.label}'));
        await tester.drag(
          find.byType(SingleChildScrollView).last,
          const Offset(0, -9000),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.pageBack();
        await tester.pumpAndSettle();
      }
    });
  }

  for (final size in [const Size(360, 720), const Size(800, 360)]) {
    testWidgets('play to the left swaps the sides at ${size.width}', (
      tester,
    ) async {
      setScreen(tester, size);
      final store = await testStore({'speed': 'fast', 'haptics': false});
      Future<double> next(Rules rules, String name) async {
        final g = reach(
          (g) => g.phase == Phase.playing && g.trick.length == 2,
          rules: rules,
        );
        final trick = [...g.trick];
        await tester.pumpWidget(
          app(
            store,
            home: TableScreen(
              key: ValueKey(name),
              store: store,
              game: g,
              think: thinkInline,
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));
        final x = tester.getCenter(find.text(name)).dx;
        final other = tester.getCenter(
          find.text(name == 'Left' ? 'Right' : 'Left'),
        );
        expect(x < other.dx, name == 'Left');
        // A card lies on the side of whoever played it.
        final Play(:seat, :card) = trick.firstWhere((p) => p.seat.isOdd);
        final spot = tester.getCenter(find.byKey(ValueKey(card.id)).first).dx;
        final own = seat == 1 ? x : other.dx;
        expect((spot - size.width / 2).sign, (own - size.width / 2).sign);
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 5));
        return x;
      }

      final right = await next(const Rules(), 'Right');
      final left = await next(const Rules(clockwise: true), 'Left');
      expect(left, lessThan(right));
    });
  }

  testWidgets('cards fly in from the side the dealer sits on', (tester) async {
    setScreen(tester, const Size(800, 360));
    final store = await testStore({'speed': 'fast', 'haptics': false});
    for (final clockwise in [false, true]) {
      final g = reach(
        (g) => g.phase == Phase.chooseTrump && g.actor == 0 && g.dealer == 1,
        rules: Rules(clockwise: clockwise),
      );
      await tester.pumpWidget(
        app(
          store,
          home: TableScreen(
            key: ValueKey(clockwise),
            store: store,
            game: g,
            think: thinkInline,
          ),
        ),
      );
      final card = find.descendant(
        of: find.byType(Hand),
        matching: find.byKey(ValueKey(g.hands[0].first.id)),
      );
      double x() => tester
          .getCenter(find.descendant(of: card, matching: find.byType(CardView)))
          .dx;
      await tester.pump();
      final start = x();
      await tester.pump(const Duration(seconds: 1));
      expect((start - x()).sign, clockwise ? -1 : 1);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 5));
    }
  });

  testWidgets('the rules say what is different in this match', (tester) async {
    setScreen(tester, const Size(360, 720));
    final store = await testStore();
    await tester.pumpWidget(
      app(store, home: const Material(child: RulesList())),
    );
    expect(find.textContaining('House rules in this match'), findsNothing);
    await tester.pumpWidget(
      app(
        store,
        home: Material(child: RulesList(match: RulePreset.westBengal.rules)),
      ),
    );
    expect(find.text('House rules in this match: West Bengal'), findsOne);
    expect(find.text('• A single hand is worth 6'), findsOneWidget);
  });
}
