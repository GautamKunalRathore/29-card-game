import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:twentynine/controller.dart';
import 'package:twentynine/engine/ai.dart';
import 'package:twentynine/engine/cards.dart';
import 'package:twentynine/engine/game.dart';
import 'package:twentynine/engine/move.dart';
import 'package:twentynine/friends/guest.dart';
import 'package:twentynine/friends/host.dart';
import 'package:twentynine/friends/protocol.dart';
import 'package:twentynine/store.dart';

import 'fake_wireless.dart';

/// Quick decisions, so that whole matches fit in a test.
Future<Move> _think(Game g, Difficulty _, RiskStyle _) async =>
    Ai(Difficulty.easy, Random(g.playedMask ^ g.handNo)).decide(g);

void main() {
  late FakeRoom room;
  late HostTable host;
  late FakeWireless hostPhone;
  final guests = <String, GuestTable>{};
  final phones = <String, FakeWireless>{};

  /// A phone of its own for every player. They share the test's preferences
  /// otherwise, so each gets its own [Store].
  Future<Store> store(
    String name, [
    Map<String, Object> more = const {},
  ]) async {
    SharedPreferences.setMockInitialValues({
      'playerName': name,
      'playerId': name.padRight(32, '0'),
      'speed': 'fast',
      'difficulty': 'easy',
      'target': 3,
      'haptics': false,
      ...more,
    });
    return Store.open();
  }

  Future<void> open(
    WidgetTester tester, [
    Map<String, Object> more = const {},
  ]) async {
    room = FakeRoom();
    guests.clear();
    phones.clear();
    hostPhone = room.phone('host');
    host = HostTable(hostPhone, await store('Gita', more), think: _think);
    await hostPhone.listen();
  }

  Future<GuestTable> join(
    WidgetTester tester,
    String name, {
    String? called,
  }) async {
    final phone = phones[name] = room.phone(name);
    final table = guests[name] = GuestTable(
      phone,
      await store(called ?? name, {'playerId': name.padRight(32, '0')}),
      address: 'host',
      phone: 'host',
      think: _think,
    );
    await tester.pump(const Duration(milliseconds: 200));
    return table;
  }

  Future<void> close(WidgetTester tester) async {
    for (final g in guests.values) {
      g.dispose();
    }
    host.dispose();
    await tester.pump(const Duration(seconds: 6));
  }

  /// Lets everyone in [who] play one move if it is their turn.
  Future<void> everyonePlays(
    WidgetTester tester, {
    Iterable<TableController>? who,
  }) async {
    final all =
        who ?? [host.controller!, for (final g in guests.values) ?g.controller];
    for (final c in all) {
      if (c.yourTurn) c.act(await _think(c.game, Difficulty.easy, .balanced));
    }
    final h = host.controller!;
    if (h.handFinished && h.game.phase != Phase.matchOver) h.nextHand();
    await tester.pump(const Duration(milliseconds: 100));
  }

  /// What the host's table looks like from the seat of [name].
  String seenFromHost(String name) {
    final seat = host.friends.entries
        .singleWhere((e) => e.value.id.startsWith(name))
        .key;
    return jsonEncode(host.controller!.game.view(seat).toJson());
  }

  testWidgets('four friends play a whole match, each from their own seat', (
    tester,
  ) async {
    await open(tester);
    expect(host.friends, isEmpty);
    host.start();
    expect(host.controller, isNull, reason: 'nobody has come yet');
    await join(tester, 'Asha');
    await join(tester, 'Ravi');
    await join(tester, 'Kiran');
    // The first to come is the host's partner.
    expect(host.names, ['Gita', 'Ravi', 'Asha', 'Kiran']);
    expect(guests['Ravi']!.names, ['You', 'Asha', 'Kiran', 'Gita']);
    expect(guests['Ravi']!.host, 'Gita');

    // A fifth one finds the table full.
    final late = await join(tester, 'Late');
    await tester.pump(const Duration(milliseconds: 200));
    expect(late.ended, Goodbye.full);
    guests.remove('Late')!.dispose();

    host.start();
    await tester.pump(const Duration(milliseconds: 100));
    var steps = 0, compared = 0;
    while (host.controller!.game.phase != Phase.matchOver) {
      await everyonePlays(tester);
      expect(++steps, lessThan(6000));
      // Unless news is under way, all four screens agree with the host.
      for (final name in guests.keys) {
        final c = guests[name]!.controller!;
        if (c.turn != host.controller!.turn) continue;
        compared++;
        expect(jsonEncode(c.game.toJson()), seenFromHost(name));
      }
    }
    expect(compared, greaterThan(steps));
    await tester.pump(const Duration(seconds: 3));
    final won = host.controller!.game.winner;
    expect(guests['Asha']!.controller!.game.winner, won);
    expect(guests['Ravi']!.controller!.game.winner, 1 - won!);
    expect(host.store.loadTable(), isNull, reason: 'nothing left to finish');

    // The host can start another match with the same people.
    host.controller!.playAgain();
    await tester.pump(const Duration(milliseconds: 200));
    expect(guests['Kiran']!.controller!.game.scores, [0, 0]);
    await close(tester);
  });

  testWidgets('a guest can close the round for everyone', (tester) async {
    await open(tester);
    final table = await join(tester, 'Asha');
    host.start();
    await tester.pump(const Duration(milliseconds: 200));
    final guest = table.controller!, h = host.controller!;
    for (
      var step = 0;
      !(guest.yourTurn && guest.game.closing != null);
      step++
    ) {
      expect(step, lessThan(6000));
      if (h.game.phase == Phase.matchOver) h.playAgain();
      // Before that, closing is refused and the table simply goes on.
      if (guest.yourTurn && guest.game.phase == Phase.playing) {
        guest.act(const Move.close());
        await tester.pump(const Duration(milliseconds: 100));
        expect(h.game.history.where((r) => r.closed), isEmpty);
      }
      await everyonePlays(tester);
    }
    final end = guest.game.closing!, hand = h.game.history.length;
    guest.act(const Move.close());
    await tester.pump(const Duration(milliseconds: 100));
    for (final c in [h, guest]) {
      expect((c.handFinished, c.game.history.length), (true, hand + 1));
      expect(c.game.history.last.closed, isTrue);
      expect(c.game.history.last.delta, end.delta);
    }
    expect(h.notice, 'Asha closes the round');
    expect(guest.notice, isNull);
    expect(jsonEncode(guest.game.toJson()), seenFromHost('Asha'));
    await close(tester);
  });

  testWidgets('no phone is ever sent a card its player may not see', (
    tester,
  ) async {
    await open(tester);
    for (final name in ['Asha', 'Ravi', 'Kiran']) {
      await join(tester, name);
    }
    // Ravi sits in seat 1 of the host's table and so on.
    final seats = {for (final e in host.friends.entries) e.value.name: e.key};
    host.start();
    var checked = 0;
    final read = {
      for (final name in phones.keys) name: phones[name]!.heard.length,
    };
    for (var step = 0; checked < 1000; step++) {
      expect(step, lessThan(6000));
      await everyonePlays(tester);
      final g = host.controller!.game;
      if (g.phase == Phase.matchOver) host.controller!.playAgain();
      for (final name in phones.keys) {
        final heard = phones[name]!.heard;
        for (final text in heard.skip(read[name]!)) {
          final m = jsonDecode(text) as Map<String, dynamic>;
          if (m['t'] != 'view') continue;
          final v = m['g'] as Map<String, dynamic>;
          final hands = (v['hands'] as List).cast<List<dynamic>>();
          if (v['actor'] as int >= 0) {
            expect(hands.skip(1).expand((h) => h), everyElement(-1));
            expect({-1, ...v['stock'] as List}, {-1});
            if (!(v['trumpOpen'] as bool) && v['bidder'] != 0) {
              expect(v['trump'], isNull);
              expect(v['indicator'], anyOf(isNull, -1));
            }
            checked++;
          }
          // Nor does it say anywhere else who has what.
          expect(m.keys, everyElement(isIn(_viewKeys)));
          expect(v.keys, everyElement(isIn(g.toJson().keys)));
        }
        read[name] = heard.length;
      }
    }
    expect(seats.values.toSet(), {1, 2, 3});
    await close(tester);
  });

  testWidgets('a guest shows trump with a tap, and everybody sees who did', (
    tester,
  ) async {
    await open(tester);
    for (final name in ['Asha', 'Ravi', 'Kiran']) {
      await join(tester, name);
    }
    host.start();
    await tester.pump(const Duration(milliseconds: 100));
    final everyone = [
      host.controller!,
      for (final g in guests.values) g.controller!,
    ];
    GuestController? shower;
    for (var i = 0; shower == null; i++) {
      expect(i, lessThan(6000));
      final g = host.controller!.game;
      if (g.phase == Phase.matchOver) host.controller!.playAgain();
      for (final c in guests.values.map((g) => g.controller!)) {
        if (c.mayShowTrump) shower = c;
      }
      if (shower == null) await everyonePlays(tester);
    }
    expect(shower.game.trumpOpen, isFalse);
    // A tap where it is not allowed only says so.
    final other = everyone.firstWhere((c) => c != shower);
    other.tapTrump();
    expect(other.notice, isNotNull);
    expect(host.controller!.game.trumpOpen, isFalse);

    shower.tapTrump();
    await tester.pump(const Duration(milliseconds: 100));
    for (final c in everyone) {
      expect((c.game.trumpOpen, c.showingTrump), (true, true));
      expect(c.yourTurn, isFalse, reason: 'everybody looks first');
      expect(
        c.seats.name(c.trumpShownBy),
        c == shower ? 'You' : host.names[_seatOf(host, shower, guests)],
      );
    }
    await tester.pump(const Duration(seconds: 2));
    expect(everyone.map((c) => c.showingTrump), everyElement(isFalse));
    await close(tester);
  });

  testWidgets('with one friend, the computer takes the empty seats', (
    tester,
  ) async {
    await open(tester);
    final asha = await join(tester, 'Asha');
    expect(host.names, ['Gita', 'Computer 1', 'Asha', 'Computer 2']);
    host.swap(2, 3);
    await tester.pump(const Duration(milliseconds: 100));
    expect(host.names, ['Gita', 'Computer 1', 'Computer 2', 'Asha']);
    expect(asha.names, ['You', 'Gita', 'Computer 1', 'Computer 2']);
    expect(asha.people, [true, true, false, false]);
    host.start();
    for (var i = 0; host.controller!.game.history.length < 2; i++) {
      await everyonePlays(tester);
      expect(i, lessThan(2000));
    }
    expect(asha.controller!.seats.name(1), 'Gita');
    expect(host.store.loadTable()!.friends, {host.friends[3]!.id: 3});
    expect(host.store.loadMatch(), isNull, reason: 'your own match is safe');
    await close(tester);
  });

  testWidgets('a lost friend comes back to the same seat and cards', (
    tester,
  ) async {
    await open(tester);
    final asha = await join(tester, 'Asha');
    await join(tester, 'Ravi');
    host.start();
    while (host.controller!.game.tricksDone < 2) {
      await everyonePlays(tester);
    }
    phones['Asha']!.inReach = false;
    phones['Asha']!.breakLinks();
    await tester.pump(const Duration(milliseconds: 100));
    expect(host.controller!.problem, contains('Lost Asha'));
    expect(guests['Ravi']!.controller, isNotNull);
    await tester.pump(const Duration(milliseconds: 100));
    expect(guests['Ravi']!.controller!.problem, contains('Lost Asha'));
    expect(asha.controller!.problem, contains('Lost the connection to Gita'));
    expect(asha.controller!.yourTurn, isFalse);

    // Nobody plays for her until she had the time to come back.
    final others = [host.controller!, guests['Ravi']!.controller!];
    while (host.controller!.game.actor != 2) {
      await everyonePlays(tester, who: others);
    }
    final turn = host.controller!.turn;
    await tester.pump(const Duration(seconds: 4));
    expect(host.controller!.turn, turn);
    await tester.pump(const Duration(seconds: 12));
    expect(host.controller!.turn, greaterThan(turn), reason: 'computer plays');

    for (var i = 0; i < 40; i++) {
      await everyonePlays(tester, who: others);
    }
    phones['Asha']!.inReach = true;
    await tester.pump(const Duration(seconds: 4));
    expect(host.friends[2]!.name, 'Asha');
    expect(host.controller!.problem, isNull);
    expect(host.controller!.friends, {1, 2});
    await tester.pump(const Duration(milliseconds: 100));
    expect(asha.controller!.problem, isNull);
    expect(jsonEncode(asha.controller!.game.toJson()), seenFromHost('Asha'));
    // And she is asked again.
    for (var i = 0; !asha.controller!.yourTurn; i++) {
      await everyonePlays(tester, who: others);
      expect(i, lessThan(400));
    }
    await close(tester);
  });

  testWidgets('a phone that goes quiet is noticed on both sides', (
    tester,
  ) async {
    await open(tester);
    final asha = await join(tester, 'Asha');
    host.start();
    await tester.pump(const Duration(seconds: 2));
    hostPhone.goSilent();
    phones['Asha']!.goSilent();
    await tester.pump(const Duration(seconds: 17));
    await tester.pump(const Duration(seconds: 4));
    // They noticed, hung up, and found each other again.
    await tester.pump(const Duration(seconds: 4));
    expect(asha.connected, isTrue);
    expect(host.controller!.problem, isNull);
    await close(tester);
  });

  testWidgets('leaving hands the seat to the computer, and it can be retaken', (
    tester,
  ) async {
    await open(tester);
    await join(tester, 'Ravi');
    await join(tester, 'Asha');
    host.start();
    await tester.pump(const Duration(seconds: 2));
    guests.remove('Asha')!.dispose();
    await tester.pump(const Duration(milliseconds: 300));
    expect(host.friends.keys, [2]);
    expect(host.controller!.notice, 'Asha left. The computer plays on');
    expect(host.controller!.seats.name(1), 'Computer 1');
    guests.remove('Ravi')!.dispose();
    await tester.pump(const Duration(milliseconds: 300));
    // Both seats are free now, and Asha still gets her own.
    await join(tester, 'Asha');
    expect(host.friends[1]!.name, 'Asha');
    expect(guests['Asha']!.controller, isNotNull);
    await close(tester);
  });

  testWidgets('the host leaving ends it, and the match can go on later', (
    tester,
  ) async {
    await open(tester);
    await join(tester, 'Asha');
    await join(tester, 'Ravi');
    host.swap(2, 3);
    host.start();
    while (host.controller!.game.history.isEmpty) {
      await everyonePlays(tester);
    }
    await tester.pump(const Duration(seconds: 2));
    final scores = host.controller!.game.scores.toList();
    final kept = host.store;
    host.dispose();
    await tester.pump(const Duration(milliseconds: 300));
    expect(guests['Asha']!.ended, Goodbye.closed);
    expect(guests['Asha']!.host, 'Gita');
    for (final g in guests.values) {
      g.dispose();
    }
    guests.clear();

    // Next evening. Somebody new comes first and gets a seat that is free
    // until its owner arrives.
    host = HostTable(hostPhone, kept, think: _think);
    await hostPhone.listen();
    expect(host.resume, isTrue);
    expect(host.saved!.game.scores, scores);
    await join(tester, 'Meena');
    await join(tester, 'Asha');
    expect((host.friends[2]!.name, host.friends[3]!.name), ('Meena', 'Asha'));
    await join(tester, 'Ravi');
    expect(host.friends[1]!.name, 'Ravi');
    host.start();
    expect(host.controller!.game.scores, scores);
    await close(tester);
  });

  testWidgets('a slow friend can be helped with one move', (tester) async {
    await open(tester);
    final asha = await join(tester, 'Asha');
    host.start();
    final c = host.controller!;
    while (c.game.actor != 2 || c.shuffling) {
      if (c.yourTurn) c.act(await _think(c.game, .easy, .balanced));
      if (c.handFinished) c.nextHand();
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(c.waitingLong, isFalse);
    await tester.pump(const Duration(seconds: 20));
    expect(c.waitingLong, isFalse);
    await tester.pump(const Duration(seconds: 16));
    expect(c.waitingLong, isTrue);
    final turn = c.turn;
    c.playForFriend();
    await tester.pump(const Duration(seconds: 1));
    expect(c.turn, greaterThan(turn));
    expect(c.friends, {2}, reason: 'only this one move');
    expect(asha.controller!.turn, c.turn);
    await close(tester);
  });

  testWidgets('moves out of turn, twice, or against the rules do nothing', (
    tester,
  ) async {
    await open(tester);
    final asha = await join(tester, 'Asha');
    host.start();
    await tester.pump(const Duration(milliseconds: 100));
    final c = host.controller!;
    while (!asha.controller!.yourTurn) {
      if (c.yourTurn) c.act(await _think(c.game, .easy, .balanced));
      if (c.handFinished) c.nextHand();
      await tester.pump(const Duration(milliseconds: 100));
    }
    final turn = c.turn;
    expect(c.remoteMove(1, const Move.pass(), turn), isFalse);
    expect(c.remoteMove(2, const Move.pass(), turn - 1), isFalse);
    expect(c.remoteMove(2, const Move.open(), turn), isFalse);
    expect(c.turn, turn);
    // A double tap arrives once.
    final move = await _think(asha.controller!.game, .easy, .balanced);
    asha.controller!
      ..act(move)
      ..act(move);
    expect(asha.controller!.yourTurn, isFalse);
    await tester.pump(const Duration(milliseconds: 45));
    expect(c.turn, turn + 1);
    // Rubbish from a guest is not worth a crash.
    final link = host.friends[2]!.link!;
    for (final junk in [
      '{"t":"move"}',
      '{"t":"move","m":[1],"n":"x"}',
      '{"t":"move","m":[10,31],"n":${c.turn}}',
      '{"t":"what"}',
    ]) {
      phones['Asha']!.send(asha.debugLink!, junk);
    }
    await tester.pump(const Duration(milliseconds: 100));
    expect(host.friends[2]!.link, link);
    await close(tester);
  });

  testWidgets('other versions and strangers are turned away', (tester) async {
    await open(tester);
    final stranger = room.phone('stranger');
    Future<void> say(String text) async {
      unawaited(
        stranger.connect('host').then((link) => stranger.send(link!, text)),
      );
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pump(const Duration(milliseconds: 300));
    }

    await say(encode('hello', {'v': 99, 'id': 'x' * 32}));
    expect(stranger.heard.single, contains(Goodbye.version.name));
    for (final text in ['not json', '[1]', '{"t":"move"}', '{"t":"hello"}']) {
      await say(text);
    }
    expect((host.friends.length, hostPhone.links), (0, 0));

    // A guest says why it did not work.
    await hostPhone.stopListening();
    final nobody = await join(tester, 'Asha');
    expect(nobody.ended, Goodbye.unreachable);
    expect(nobody.names, isEmpty);
    await close(tester);
  });

  testWidgets('names are kept short, single-line and distinct', (tester) async {
    expect(cleanName('  Asha\n\u202e Devi  '), 'Asha Devi');
    expect(cleanName('A name that never ends'), 'A name that');
    expect(cleanName('👨‍👩‍👧 family'), '👨‍👩‍👧 family');
    expect((cleanName(' \u0000 '), cleanName(7)), ('Friend', 'Friend'));
    await open(tester);
    await join(tester, 'one', called: 'Gita');
    await join(tester, 'two', called: 'Gita');
    expect(host.names, ['Gita', 'Gita 3', 'Gita 2', 'Computer']);
    host.remove(2);
    await tester.pump(const Duration(milliseconds: 200));
    expect(guests['one']!.ended, Goodbye.removed);
    await close(tester);
  });

  test('the last tables are remembered, each once', () async {
    final s = await store('Asha', {'tables': 'rubbish'});
    expect(s.knownTables, isEmpty);
    for (var i = 0; i < 9; i++) {
      s.rememberTable(KnownTable('$i', 'Phone $i', 'Host $i'));
    }
    s.rememberTable(const KnownTable('6', 'New name', 'Ravi'));
    expect([for (final t in s.knownTables) t.address], [...'687543'.split('')]);
    expect(s.knownTables.first.phone, 'New name');
  });

  test('the cards named in a view are only your own and those played', () {
    final g = Game(dealer: 3, random: Random(1));
    final v = g.view(1);
    expect(v.hands[0], g.hands[1]);
    expect(v.stock.toSet(), {PlayingCard.hidden});
  });
}

/// Where the player with the table [c] sits at the host's table.
int _seatOf(HostTable host, GuestController c, Map<String, GuestTable> guests) {
  final name = guests.entries.singleWhere((e) => e.value.controller == c).key;
  return host.friends.entries
      .singleWhere((e) => e.value.id.startsWith(name))
      .key;
}

const _viewKeys = {
  't',
  'n',
  'host',
  'g',
  'names',
  'shuffle',
  'rest',
  'gather',
  'pair',
  'trump',
  'problem',
};
