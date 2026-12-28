import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:twentynine/engine/ai.dart';
import 'package:twentynine/engine/game.dart';
import 'package:twentynine/engine/move.dart';
import 'package:twentynine/friends/guest.dart';
import 'package:twentynine/friends/host.dart';
import 'package:twentynine/friends/protocol.dart';
import 'package:twentynine/friends/wireless.dart';
import 'package:twentynine/store.dart';
import 'package:twentynine/ui/friends_screen.dart';
import 'package:twentynine/ui/home_screen.dart';
import 'package:twentynine/ui/table_screen.dart';

import 'fake_wireless.dart';
import 'support.dart';

Future<Move> _think(Game g, Difficulty _, RiskStyle _) async =>
    Ai(Difficulty.easy, Random(g.playedMask ^ g.handNo)).decide(g);

/// Hosting and joining through the screens, against phones without a screen.
void main() {
  setUpAll(loadFonts);

  late FakeRoom room;
  setUp(() => room = FakeRoom());

  Future<Store> person(String name) async {
    SharedPreferences.setMockInitialValues({
      'playerName': name,
      'playerId': name.padRight(32, '0'),
      'speed': 'fast',
      'difficulty': 'easy',
      'haptics': false,
    });
    return Store.open();
  }

  Future<GuestTable> guest(String name, String host) async => GuestTable(
    room.phone(name),
    await person(name),
    address: host,
    phone: host,
    think: _think,
  );

  Future<void> settle(WidgetTester tester, [int ms = 600]) async {
    for (var i = 0; i < ms; i += 50) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  for (final size in [const Size(320, 568), const Size(800, 360)]) {
    testWidgets('hosting a table at ${size.width}', (tester) async {
      setScreen(tester, size);
      final radio = room.phone('Redmi');
      final store = await person('');
      await tester.pumpWidget(
        app(
          store,
          home: HomeScreen(store: store, think: _think, radio: radio),
        ),
      );
      Future<void> tap(String text) async {
        final f = find.text(text);
        await tester.scrollUntilVisible(
          f,
          120,
          scrollable: find.byType(Scrollable).first,
        );
        await settle(tester, 100);
        await tester.tap(f);
        await settle(tester);
      }

      await tap('Play with friends');
      // Without a name there is nothing to tell the others.
      await tester.tap(find.text('Host a table'), warnIfMissed: false);
      await settle(tester);
      expect(find.byType(HostScreen), findsNothing);
      await tester.enterText(find.byType(TextField), ' Gita ');
      await tester.pump();
      await tap('Host a table');
      expect(store.playerName, 'Gita');
      expect(find.text('Redmi'), findsOneWidget);
      expect(find.textContaining('New phones can find it for'), findsOne);
      expect((radio.listening, radio.awake), (true, true));

      final asha = await guest('Asha', 'Redmi');
      final ravi = await guest('Ravi', 'Redmi');
      await settle(tester);
      expect(asha.names, ['You', 'Computer', 'Gita', 'Ravi']);
      // Ravi would rather be the partner.
      await tap('Asha');
      expect(find.text('Send Asha away', skipOffstage: false), findsOneWidget);
      await tap('Ravi');
      await settle(tester);
      expect(asha.names, ['You', 'Ravi', 'Computer', 'Gita']);

      await tap('Deal the cards');
      expect(find.byType(TableScreen), findsOneWidget);
      expect(find.text('Ravi'), findsOneWidget);
      expect(find.text('Computer'), findsOneWidget);
      expect(ravi.controller!.seats.names, ['You', 'Computer', 'Gita', 'Asha']);

      for (var i = 0; i < 200; i++) {
        final mine = tester
            .widget<TableScreen>(find.byType(TableScreen))
            .controller!;
        for (final c in [mine, asha.controller!, ravi.controller!]) {
          if (c.yourTurn) c.act(await _think(c.game, .easy, .balanced));
        }
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(store.loadTable(), isNotNull);

      // Somebody comes late, when this phone can no longer be found.
      expect(radio.shown, 1);
      await tester.tap(find.byTooltip('Menu'));
      await settle(tester);
      await tester.tap(find.text('Let friends find this table'));
      await settle(tester);
      expect(radio.shown, 2);
      final late = await guest('Kiran', 'Redmi');
      await settle(tester);
      expect(late.controller!.seats.names, ['You', 'Gita', 'Asha', 'Ravi']);
      late.dispose();
      await settle(tester, 100);
      expect(asha.controller!.turn, greaterThan(4));

      // Going away stops it for everyone, but it can go on another day.
      await tester.binding.handlePopRoute();
      await settle(tester);
      expect(find.textContaining('it stops for everyone'), findsOneWidget);
      await tester.tap(find.text('Leave'));
      await settle(tester, 1500);
      expect(find.byType(FriendsScreen), findsOneWidget);
      expect((asha.ended, ravi.ended), (Goodbye.closed, Goodbye.closed));
      expect((radio.listening, radio.awake), (false, false));
      await tap('Host a table');
      await tester.scrollUntilVisible(
        find.textContaining('Continue ('),
        120,
        scrollable: find.byType(Scrollable).first,
      );
      for (final g in [asha, ravi]) {
        g.dispose();
      }
      await tester.pumpWidget(const SizedBox());
      await settle(tester, 6000);
    });

    testWidgets('joining a table at ${size.width}', (tester) async {
      setScreen(tester, size);
      final hostPhone = room.phone('Redmi');
      room.phone('Nokia');
      final host = HostTable(hostPhone, await person('Gita'), think: _think);
      await hostPhone.listen();
      final radio = room.phone('Mine');
      final store = await person('Asha');
      await tester.pumpWidget(
        app(
          store,
          home: JoinScreen(store: store, radio: radio, think: _think),
        ),
      );
      await settle(tester, 200);
      expect(find.text('Nokia'), findsOneWidget);

      // Somebody else's phone, without the game open.
      await tester.tap(find.text('Nokia'));
      await settle(tester, 200);
      expect(find.textContaining('no table on Nokia yet'), findsOneWidget);
      await tester.tap(find.text('Back to the phones'));
      await settle(tester, 200);

      await tester.tap(find.text('Redmi'));
      await settle(tester, 200);
      expect(find.text("Gita's table"), findsOneWidget);
      expect(find.text('Gita'), findsOneWidget);
      // The host sets the rules, and everybody can see which.
      expect(find.textContaining('House rules in this match'), findsNothing);
      host.store.rules = const Rules(clockwise: true, minBid: 15);
      await settle(tester, 200);
      expect(find.text('House rules in this match: own mix'), findsOneWidget);
      expect(find.text('• Bids start at 15'), findsOneWidget);
      expect(find.text('• Play goes to the left'), findsOneWidget);
      host.store.rules = const Rules(minBid: 17);
      await settle(tester, 200);
      expect(find.text('• Play goes to the left'), findsNothing);
      await tester.scrollUntilVisible(
        find.text('Waiting for Gita to deal the cards'),
        60,
        scrollable: find.byType(Scrollable).first,
      );
      expect(radio.awake, isTrue);

      host.start();
      await settle(tester);
      expect(find.byType(TableScreen), findsOneWidget);
      final played = tester.widget<TableScreen>(find.byType(TableScreen));
      expect(played.controller!.game.rules, const Rules(minBid: 17));
      expect(find.text('Gita'), findsWidgets);
      for (var i = 0; i < 600 && host.controller!.game.tricksDone < 1; i++) {
        final h = host.controller!;
        if (h.yourTurn) h.act(await _think(h.game, .easy, .balanced));
        if (h.handFinished) h.nextHand();
        final c = tester
            .widget<TableScreen>(find.byType(TableScreen))
            .controller!;
        if (c.yourTurn) c.act(await _think(c.game, .easy, .balanced));
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(host.controller!.game.tricksDone, greaterThan(0));

      // The host goes home while a sheet lies on top of the table.
      await tester.tap(find.byTooltip('Menu'));
      await settle(tester);
      await tester.tap(find.text('Rules'));
      await settle(tester);
      host.dispose();
      await settle(tester, 1500);
      expect(find.byType(TableScreen), findsNothing);
      expect(find.text('The table was closed'), findsOneWidget);
      await tester.tap(find.text('OK'));
      await settle(tester);
      expect(find.text('Nokia'), findsOneWidget);
      expect(radio.awake, isFalse);

      // The next evening, the table is listed without being found.
      hostPhone.hidden = true;
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        app(
          store,
          home: JoinScreen(store: store, radio: radio, think: _think),
        ),
      );
      await settle(tester, 200);
      expect(find.text('Redmi'), findsOneWidget);
      expect(find.text('You have played here with Gita'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await settle(tester, 6000);
    });
  }

  for (final (state, says, usable) in const [
    (WirelessState.unsupported, 'This phone has no Bluetooth', false),
    (WirelessState.denied, 'Nearby devices', false),
    (WirelessState.off, 'Bluetooth has to be on', false),
    (WirelessState.locationDenied, '29 never uses your location', true),
    (WirelessState.locationOff, 'location is switched on', true),
  ]) {
    testWidgets('what to do when Bluetooth is ${state.name}', (tester) async {
      setScreen(tester, const Size(320, 568));
      room.phone('Redmi');
      final radio = room.phone('Mine')..state = state;
      final store = await person('Asha');
      await tester.pumpWidget(
        app(
          store,
          textScale: 1.5,
          home: JoinScreen(store: store, radio: radio),
        ),
      );
      await settle(tester, 200);
      expect(find.textContaining(says), findsOneWidget);
      // Phones paired before can still be chosen without location.
      expect(
        find.text('Redmi', skipOffstage: false),
        usable ? findsOneWidget : findsNothing,
      );
      final again = find.text('Try again');
      if (state == WirelessState.off) {
        radio.switchOn();
        await settle(tester, 200);
        expect(find.textContaining(says), findsNothing);
        expect(find.text('Redmi'), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
        await settle(tester, 200);
        return;
      }
      if (state == WirelessState.unsupported) {
        expect(again, findsNothing);
      } else {
        radio.state = WirelessState.ready;
        await tester.ensureVisible(again);
        await tester.tap(again);
        await settle(tester, 200);
        expect(find.textContaining(says), findsNothing);
        expect(find.text('Redmi', skipOffstage: false), findsOneWidget);
      }
      await tester.pumpWidget(const SizedBox());
      await settle(tester, 200);
    });
  }

  testWidgets('a host who stays hidden can still be shown later', (
    tester,
  ) async {
    setScreen(tester, const Size(360, 760));
    final radio = room.phone('Mine')..visibleFor = 0;
    final store = await person('Gita');
    await tester.pumpWidget(
      app(
        store,
        home: HostScreen(store: store, radio: radio),
      ),
    );
    await settle(tester, 200);
    expect(radio.listening, isTrue, reason: 'paired phones can come');
    radio.visibleFor = 300;
    await tester.tap(find.text('Let new phones find it'));
    await settle(tester, 200);
    expect(find.textContaining('New phones can find it'), findsOneWidget);
    await tester.pump(const Duration(seconds: 301));
    await settle(tester, 200);
    expect(find.text('Let new phones find it'), findsOneWidget);

    // Switching Bluetooth off instead of on is not an answer.
    radio.visibleFor = -1;
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      app(
        store,
        home: HostScreen(store: store, radio: radio),
      ),
    );
    await settle(tester, 200);
    expect(find.textContaining('Bluetooth has to be on'), findsOneWidget);
    // It goes on by itself once Bluetooth is there, however that came about.
    radio
      ..visibleFor = 300
      ..switchOn();
    await settle(tester, 200);
    expect(find.textContaining('New phones can find it'), findsOneWidget);
    final shown = radio.shown;
    radio.switchOn();
    await settle(tester, 200);
    expect(radio.shown, shown, reason: 'nothing to do any more');
    await tester.pumpWidget(const SizedBox());
    await settle(tester, 200);
  });
}
