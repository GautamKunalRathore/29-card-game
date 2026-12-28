import 'dart:math';

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:twentynine/audio.dart';
import 'package:twentynine/controller.dart';
import 'package:twentynine/engine/ai.dart';
import 'package:twentynine/engine/cards.dart';
import 'package:twentynine/engine/game.dart';
import 'package:twentynine/store.dart';
import 'package:twentynine/ui/card_view.dart';
import 'package:twentynine/ui/felt.dart';
import 'package:twentynine/ui/learn_screen.dart';
import 'package:twentynine/ui/settings_screen.dart';
import 'package:twentynine/ui/style_screen.dart';
import 'package:twentynine/ui/table_screen.dart';
import 'package:twentynine/ui/theme.dart';

import 'support.dart';

/// No cards are too poor to play, so that a match can start anywhere.
const _anyDeal = Rules(minPoints: MinPoints.off);

void main() {
  setUpAll(loadFonts);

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
    await playUntil(tester, 'it  +');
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
    expect(find.byType(TrumpTile), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('hint, tap twice, card review and settings work in a match', (
    tester,
  ) async {
    setScreen(tester, const Size(800, 360));
    final store = await testStore({'tapTwice': true, 'speed': 'fast'});
    final g = Game(dealer: 3, rules: _anyDeal)..placeBid(17);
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
    await tester.tap(find.byTooltip('Hint'));
    await tester.pump();
    await tester.pump();
    expect(find.textContaining(RegExp('Hint: (make|take)')), findsOneWidget);

    final clubs = find.byKey(const ValueKey(Suit.clubs));
    await tester.tap(clubs);
    await tester.pump(const Duration(milliseconds: 300));
    expect(g.phase, Phase.chooseTrump);
    await tester.tap(clubs);
    await tester.pump();
    expect((g.trump, g.hands[0].length), (Suit.clubs, 4));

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
    expect(find.text('Sound'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('settings change the partner and the sound', (tester) async {
    setScreen(tester, const Size(320, 1800));
    final store = await testStore();
    final audio = RecordingAudio();
    await tester.pumpWidget(
      app(
        store,
        home: SettingsScreen(store: store, audio: audio),
      ),
    );
    await tester.tap(find.text('Bold'));
    expect(audio.owners, isEmpty);
    await tester.tap(find.text('Bossa'));
    await tester.pumpAndSettle();
    expect(audio.owners, hasLength(1));
    await tester.drag(find.byType(Slider).first, const Offset(-300, 0));
    await tester.tap(find.text('Sound'));
    await tester.pumpAndSettle();
    expect(find.byType(Slider), findsNothing);
    expect(
      (store.partner, store.music, store.effectsVolume, store.muted),
      (RiskStyle.bold, MusicTrack.bossa, 0, true),
    );
    await tester.pumpWidget(const SizedBox());
    expect(audio.owners, isEmpty);
  });

  for (final size in [const Size(320, 3000), const Size(800, 360)]) {
    testWidgets('every look can be chosen at ${size.width}', (tester) async {
      setScreen(tester, size);
      final store = await testStore();
      await tester.pumpWidget(app(store, home: StyleScreen(store: store)));
      Future<void> pick<T extends Object>(T choice) async {
        final tile = find.byKey(ValueKey<T>(choice));
        await tester.scrollUntilVisible(
          tile,
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await tester.tap(tile);
        await tester.pumpAndSettle();
      }

      for (final p in LookPreset.values) {
        await pick(p);
        expect(store.preset, p);
      }
      for (final c in CardStyle.values) {
        await pick(c);
        expect(store.cards, c);
      }
      for (final b in BackStyle.values) {
        await pick(b);
        expect(store.backStyle, b);
      }
      for (final c in BackColour.values) {
        await pick(c);
        expect(store.backColour, c);
      }
      for (final t in TableTheme.values) {
        await pick(t);
        expect(store.theme, t);
      }
      expect(store.preset, isNull);
    });
  }

  testWidgets('no deck paints outside its cards', (tester) async {
    setScreen(tester, const Size(300, 200));
    const table = Color(0xFF123456);
    for (final style in CardStyle.values) {
      await tester.pumpWidget(
        MaterialApp(
          key: ValueKey(style),
          theme: buildTheme(Look.of(TableTheme.night, cards: style)),
          home: RepaintBoundary(
            child: ColoredBox(
              color: table,
              child: Center(
                child: CardView(PlayingCard.parse('KH'), width: 80),
              ),
            ),
          ),
        ),
      );
      final boundary = tester.renderObject<RenderRepaintBoundary>(
        find
            .ancestor(
              of: find.byType(CardView),
              matching: find.byType(RepaintBoundary),
            )
            .first,
      );
      await tester.runAsync(() async {
        await precacheImage(
          const AssetImage('assets/cards/KH.webp'),
          tester.element(find.byType(CardView)),
        );
      });
      await tester.pump();
      final corner = await tester.runAsync(() async {
        final image = await boundary.toImage();
        final bytes = await image.toByteData();
        image.dispose();
        return bytes!.getUint32(0);
      });
      expect(corner, 0x123456FF, reason: style.label);
    }
  });

  testWidgets('sounds follow the play, and the table can mute them', (
    tester,
  ) async {
    setScreen(tester, const Size(800, 360));
    final store = await testStore({'speed': 'fast', 'target': 3});
    final audio = RecordingAudio();
    await tester.pumpWidget(
      app(
        store,
        home: TableScreen(
          game: Game(
            target: 3,
            random: Random(3),
            rules: const Rules(
              pair: false,
              single: false,
              minPoints: MinPoints.off,
            ),
          ),
          store: store,
          think: thinkInline,
          audio: audio,
        ),
      ),
    );
    expect(audio.heard, [Sfx.shuffle]);
    expect(audio.owners, hasLength(1));
    await playUntil(tester, 'the match');
    int count(Sfx s) => audio.heard.where((x) => x == s).length;
    // Eight rounds of four cards, and trump chosen once, in each played hand.
    final hands = count(Sfx.gather) ~/ 8;
    expect(hands, greaterThan(0));
    expect(count(Sfx.gather), hands * 8);
    expect(count(Sfx.card), greaterThanOrEqualTo(hands * 33));
    expect(count(Sfx.deal), hands);
    expect(count(Sfx.trump), hands);
    expect(
      count(Sfx.handWon) + count(Sfx.handLost) + count(Sfx.matchWon),
      hands,
    );

    await tester.tap(find.byTooltip('Mute'));
    await tester.pump();
    expect(store.muted, isTrue);
    await tester.tap(find.byTooltip('Menu'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('Change look'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('Palace'));
    await tester.pump();
    expect(store.preset, LookPreset.palace);
    await tester.pumpWidget(const SizedBox());
    expect(audio.owners, isEmpty);
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('the screen stays on while you play', (tester) async {
    const channel = MethodChannel('twentynine/screen');
    final asked = <Object?>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      channel,
      (call) async => asked.add(call.arguments),
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        null,
      ),
    );
    final store = await testStore();
    await tester.pumpWidget(
      app(
        store,
        home: TableScreen(
          game: Game(dealer: 3, rules: _anyDeal)..placeBid(17),
          store: store,
          think: thinkInline,
        ),
      ),
    );
    expect(asked, [true]);
    await tester.pump(const Duration(minutes: 2));
    await tester.tapAt(const Offset(200, 5));
    await tester.pump(const Duration(minutes: 2));
    expect(asked, [true], reason: 'still playing');
    await tester.pump(const Duration(minutes: 2));
    expect(asked, [true, false], reason: 'put away');
    await tester.tapAt(const Offset(200, 5));
    expect(asked, [true, false, true]);
    await tester.pumpWidget(const SizedBox());
    expect(asked, [true, false, true, false], reason: 'left the table');
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('continuing a match does not shuffle again', (tester) async {
    final store = await testStore();
    final audio = RecordingAudio();
    final c = GameController(
      Game(dealer: 3, rules: _anyDeal)..placeBid(17),
      store,
      think: thinkInline,
      audio: audio,
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(audio.heard, isEmpty);
    c.dispose();
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('house rules reach the new match', (tester) async {
    setScreen(tester, const Size(360, 760));
    final store = await testStore();
    await tester.pumpWidget(app(store));
    await tester.tap(find.text('Play'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('House rules: Usual'));
    await tester.tap(find.text('House rules: Usual'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Last round gives 1 point'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Last round gives 1 point'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.text('House rules: My rules'), findsOneWidget);
    await tester.ensureVisible(find.text('Deal the cards'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Deal the cards'));
    await playUntil(tester, 'it  +', orStopAt: 'Deal again');
    expect(store.loadMatch()!.maxBid, 28);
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
    final g = Game(dealer: 3, rules: _anyDeal)..placeBid(17);
    expect(Game.fromJson(g.toJson()).actor, 1);
  });
}
