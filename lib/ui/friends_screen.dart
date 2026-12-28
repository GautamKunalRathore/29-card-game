import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../audio.dart';
import '../controller.dart';
import '../engine/game.dart';
import '../friends/guest.dart';
import '../friends/host.dart';
import '../friends/protocol.dart';
import '../friends/wireless.dart';
import '../store.dart';
import 'choice.dart';
import 'rules_screen.dart';
import 'score_board.dart';
import 'settings_screen.dart';
import 'table_screen.dart';
import 'theme.dart';

/// Where a game with friends begins: your name, then host or join.
class FriendsScreen extends StatefulWidget {
  const FriendsScreen({
    super.key,
    required this.store,
    required this.radio,
    this.think = thinkInBackground,
    this.audio = const GameAudio(),
  });
  final Store store;
  final Wireless radio;
  final Think think;
  final GameAudio audio;

  @override
  State<FriendsScreen> createState() => _FriendsScreenState();
}

class _FriendsScreenState extends State<FriendsScreen> {
  late final _name = TextEditingController(text: widget.store.playerName);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  bool get _named => cleanName(_name.text, otherwise: '').isNotEmpty;

  void _open(Widget screen) {
    widget.store.playerName = cleanName(_name.text);
    FocusScope.of(context).unfocus();
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));
  }

  @override
  Widget build(BuildContext context) => _Page(
    title: 'Play with friends',
    children: [
      const Text(
        'Two to four of you in the same room, each with this game on their '
        'own Android phone. The phones are linked by Bluetooth, so nobody '
        'needs internet. The computer takes the empty seats.',
        style: TextStyle(fontSize: 16, height: 1.5),
      ),
      const SizedBox(height: 24),
      TextField(
        controller: _name,
        maxLength: 12,
        textCapitalization: TextCapitalization.words,
        onChanged: (_) => setState(() {}),
        decoration: const InputDecoration(
          labelText: 'Your name at the table',
          border: OutlineInputBorder(),
        ),
      ),
      const SizedBox(height: 16),
      FilledButton(
        onPressed: _named
            ? () => _open(
                HostScreen(
                  store: widget.store,
                  radio: widget.radio,
                  think: widget.think,
                  audio: widget.audio,
                ),
              )
            : null,
        child: const Text('Host a table'),
      ),
      const SizedBox(height: 12),
      OutlinedButton(
        onPressed: _named
            ? () => _open(
                JoinScreen(
                  store: widget.store,
                  radio: widget.radio,
                  think: widget.think,
                  audio: widget.audio,
                ),
              )
            : null,
        child: const Text('Join a table'),
      ),
      const SizedBox(height: 28),
      Text(
        'One of you hosts and the others join. The match runs on the '
        "host's phone, so that one should stay in the room. Each phone only "
        'ever gets the cards its player may see.',
        style: TextStyle(height: 1.5, color: context.look.soft),
      ),
    ],
  );
}

/// Your own table: who has come, who sits where, and the rules.
class HostScreen extends StatefulWidget {
  const HostScreen({
    super.key,
    required this.store,
    required this.radio,
    this.think = thinkInBackground,
    this.audio = const GameAudio(),
  });
  final Store store;
  final Wireless radio;
  final Think think;
  final GameAudio audio;

  @override
  State<HostScreen> createState() => _HostScreenState();
}

class _HostScreenState extends State<HostScreen> {
  late final table = HostTable(
    widget.radio,
    widget.store,
    think: widget.think,
    audio: widget.audio,
  );

  /// Null while the phone is still being asked.
  WirelessState? _state;
  String _phone = '';

  /// Seconds left in which others can find this phone.
  int _visible = 0;
  Timer? _countdown;
  late final StreamSubscription<WirelessEvent> _events;

  @override
  void initState() {
    super.initState();
    table.addListener(_changed);
    _events = widget.radio.events.listen((event) {
      if (event is SwitchedOn && _state == WirelessState.off) _open();
    });
    _open();
  }

  @override
  void dispose() {
    _countdown?.cancel();
    _events.cancel();
    table
      ..removeListener(_changed)
      ..dispose();
    super.dispose();
  }

  void _changed() => setState(() {});

  Future<void> _open() async {
    setState(() => _state = null);
    var state = await widget.radio.prepare(search: false);
    if (!mounted) return;
    if (state == WirelessState.ready && !await _show()) {
      state = WirelessState.off;
    }
    if (!mounted) return;
    if (state == WirelessState.ready) {
      final phone = await widget.radio.name();
      if (!mounted) return;
      _phone = phone;
      if (!await widget.radio.listen()) state = WirelessState.off;
      if (!mounted) return;
      // A phone that falls asleep cannot be joined.
      widget.radio.keepAwake(on: true);
    }
    setState(() => _state = state);
  }

  /// Makes this phone visible. False if Bluetooth is off.
  Future<bool> _show() async {
    final seconds = await widget.radio.show();
    if (!mounted || seconds < 0) return false;
    _countdown?.cancel();
    setState(() => _visible = seconds);
    if (seconds > 0) {
      _countdown = Timer.periodic(const Duration(seconds: 1), (timer) {
        if (--_visible <= 0) timer.cancel();
        setState(() {});
      });
    }
    return true;
  }

  Future<void> _start() async {
    table.start();
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => TableScreen.friends(
          controller: table.controller!,
          store: widget.store,
          audio: widget.audio,
          onInvite: _show,
          leaving:
              'The match runs on your phone, so it stops for everyone. You '
              'can continue it the next time you host.',
        ),
      ),
    );
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    if (_state != WirelessState.ready) {
      return _Page(
        title: 'Your table',
        children: [
          _Trouble(state: _state, radio: widget.radio, onRetry: _open),
        ],
      );
    }
    final store = widget.store, look = context.look;
    final minutes =
        '${_visible ~/ 60}:${(_visible % 60).toString().padLeft(2, '0')}';
    final saved = table.saved;
    return _Page(
      title: 'Your table',
      children: [
        const Text(
          'Ask your friends to open 29, tap "Play with friends", then "Join a '
          'table", and choose this phone:',
          style: TextStyle(fontSize: 16, height: 1.45),
        ),
        const SizedBox(height: 8),
        Text(
          _phone,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.w800,
            color: Palette.us,
          ),
        ),
        const SizedBox(height: 4),
        if (_visible > 0)
          Text(
            'New phones can find it for $minutes',
            textAlign: TextAlign.center,
            style: TextStyle(color: look.soft),
          )
        else
          Center(
            child: TextButton(
              onPressed: _show,
              child: const Text('Let new phones find it'),
            ),
          ),
        const SizedBox(height: 16),
        ListenableBuilder(
          listenable: store,
          builder: (context, _) => _SeatMap(
            names: table.names,
            people: [
              for (var s = 0; s < 4; s++)
                s == 0 || table.friends.containsKey(s),
            ],
            clockwise: table.rules.clockwise,
            onSwap: table.friends.isEmpty ? null : table.swap,
            onRemove: table.remove,
          ),
        ),
        const SizedBox(height: 20),
        if (saved != null)
          Choice(
            title: 'Match',
            values: const [true, false],
            value: table.resume,
            label: (resume) => resume
                ? 'Continue (${signed(saved.game.scores[0])} : '
                      '${signed(saved.game.scores[1])})'
                : 'Start a new one',
            onChanged: (v) => table.chooseResume(yes: v),
          ),
        if (!table.resume)
          ListenableBuilder(
            listenable: store,
            builder: (context, _) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                MatchLength(store: store),
                HouseRules(store: store),
              ],
            ),
          ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: table.friends.isEmpty ? null : _start,
          child: Text(
            table.friends.isEmpty
                ? 'Waiting for the first friend'
                : 'Deal the cards',
          ),
        ),
      ],
    );
  }
}

/// Finding a friend's table and waiting for the match to begin.
class JoinScreen extends StatefulWidget {
  const JoinScreen({
    super.key,
    required this.store,
    required this.radio,
    this.think = thinkInBackground,
    this.audio = const GameAudio(),
  });
  final Store store;
  final Wireless radio;
  final Think think;
  final GameAudio audio;

  @override
  State<JoinScreen> createState() => _JoinScreenState();
}

class _JoinScreenState extends State<JoinScreen> {
  WirelessState? _state;
  final _found = <String, PhoneFound>{};
  bool _searching = false;
  late final StreamSubscription<WirelessEvent> _events;

  GuestTable? _table;
  bool _playing = false, _remembered = false;

  @override
  void initState() {
    super.initState();
    _events = widget.radio.events.listen((event) {
      switch (event) {
        case PhoneFound():
          setState(() => _found[event.address] = event);
        case SearchEnded():
          setState(() => _searching = false);
        case SwitchedOn():
          if (_state == WirelessState.off) _open();
        case LinkMessage() || LinkClosed():
          break;
      }
    });
    _open();
  }

  @override
  void dispose() {
    _events.cancel();
    widget.radio.stopSearch();
    _table
      ?..removeListener(_changed)
      ..dispose();
    super.dispose();
  }

  Future<void> _open() async {
    setState(() => _state = null);
    final state = await widget.radio.prepare(search: true);
    if (!mounted) return;
    setState(() => _state = state);
    await _search();
  }

  Future<void> _search() async {
    setState(() {
      _found.clear();
      _searching = true;
    });
    final searching = await widget.radio.search();
    if (mounted && !searching) setState(() => _searching = false);
  }

  void _join(PhoneFound phone) {
    widget.radio.keepAwake(on: true);
    setState(() {
      _searching = _remembered = false;
      _table = GuestTable(
        widget.radio,
        widget.store,
        address: phone.address,
        phone: phone.name,
        think: widget.think,
        audio: widget.audio,
      )..addListener(_changed);
    });
  }

  /// Back to the list of phones.
  void _drop() {
    _table
      ?..removeListener(_changed)
      ..dispose();
    setState(() => _table = null);
  }

  void _changed() {
    final table = _table!;
    setState(() {});
    if (table.names.isNotEmpty && !_remembered) {
      _remembered = true;
      widget.store.rememberTable(
        KnownTable(table.address, table.phone, table.host),
      );
    }
    if (table.controller != null && !_playing && table.ended == null) {
      _play(table);
    } else if (table.ended case final why? when _playing) {
      // Away from the table and whatever was open on top of it.
      final here = ModalRoute.of(context);
      Navigator.of(context).popUntil((route) => route == here);
      showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(why.label),
          content: Text(
            why == Goodbye.closed
                ? '${table.host} has left the table, so the match has stopped. '
                      'It can go on the next time ${table.host} hosts.'
                : 'Join again as soon as the table is back.',
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('OK'),
            ),
          ],
        ),
      );
    }
  }

  Future<void> _play(GuestTable table) async {
    _playing = true;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => TableScreen.friends(
          controller: table.controller!,
          store: widget.store,
          audio: widget.audio,
          music: false,
          leaving:
              'The computer plays on for you. You can come back to your seat '
              'with "Join a table".',
        ),
      ),
    );
    if (!mounted) return;
    _playing = false;
    if (table.ended == null) {
      Navigator.of(context).pop();
    } else {
      _drop();
      unawaited(_search());
    }
  }

  @override
  Widget build(BuildContext context) {
    final table = _table;
    if (table != null) return _waiting(table);
    final state = _state, look = context.look;
    final usable = switch (state) {
      WirelessState.ready ||
      WirelessState.locationDenied ||
      WirelessState.locationOff => true,
      _ => false,
    };
    // Tables you have been to come first, whether they can be found or not,
    // then paired phones.
    final known = {for (final t in widget.store.knownTables) t.address: t};
    final phones = [
      for (final t in known.values)
        _found[t.address] ?? PhoneFound(t.address, t.phone),
      ..._found.values.where((p) => p.paired && !known.containsKey(p.address)),
      ..._found.values.where((p) => !p.paired && !known.containsKey(p.address)),
    ];
    return _Page(
      title: 'Join a table',
      children: [
        if (state != WirelessState.ready) ...[
          _Trouble(state: state, radio: widget.radio, onRetry: _open),
          const SizedBox(height: 16),
        ],
        if (usable) ...[
          const Text(
            "Choose your friend's phone. They have to host a table first.",
            style: TextStyle(fontSize: 16, height: 1.45),
          ),
          const SizedBox(height: 8),
          for (final phone in phones)
            Card(
              color: look.panel,
              child: ListTile(
                leading: const Icon(Icons.smartphone),
                title: Text(phone.name),
                subtitle: switch (known[phone.address]) {
                  final table? => Text(
                    'You have played here with '
                    '${table.host}',
                  ),
                  null when phone.paired => const Text(
                    'Paired with this phone',
                  ),
                  null => null,
                },
                onTap: () => _join(phone),
              ),
            ),
          const SizedBox(height: 12),
          if (_searching)
            const _Busy('Looking for phones nearby')
          else ...[
            Text(
              phones.isEmpty
                  ? 'No phones found.'
                  : 'Not in the list? Your friend\'s phone may have stopped '
                        'being visible. They can tap "Let new phones find it".',
              style: TextStyle(height: 1.45, color: look.soft),
            ),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: _search,
              child: const Text('Search again'),
            ),
          ],
        ],
      ],
    );
  }

  Widget _waiting(GuestTable table) {
    final inside = table.names.isNotEmpty;
    final why = table.ended;
    return _Page(
      title: inside ? "${table.host}'s table" : 'Join a table',
      children: [
        if (why != null) ...[
          Text(
            why == Goodbye.unreachable && !inside
                ? 'There is no table on ${table.phone} yet. Ask your friend to '
                      'open 29, tap "Play with friends" and then "Host a '
                      'table".'
                : '${why.label}.',
            style: const TextStyle(fontSize: 16, height: 1.45),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () {
              _drop();
              _search();
            },
            child: const Text('Back to the phones'),
          ),
        ] else if (!inside)
          _Busy('Connecting to ${table.phone}')
        else ...[
          _SeatMap(
            names: table.names,
            people: table.people,
            clockwise: table.rules.clockwise,
          ),
          const SizedBox(height: 20),
          if (table.rules != const Rules()) ...[
            RuleNotes(rules: table.rules),
            const SizedBox(height: 20),
          ],
          _Busy(
            table.connected
                ? 'Waiting for ${table.host} to deal the cards'
                : 'Lost the connection. Trying again',
          ),
        ],
      ],
    );
  }
}

/// Four seats round a table. The host can tap two of them to swap.
class _SeatMap extends StatefulWidget {
  const _SeatMap({
    required this.names,
    required this.people,
    required this.clockwise,
    this.onSwap,
    this.onRemove,
  });
  final List<String> names;
  final List<bool> people;

  /// Whether the player after you sits on your left.
  final bool clockwise;
  final void Function(int a, int b)? onSwap;
  final void Function(int seat)? onRemove;

  @override
  State<_SeatMap> createState() => _SeatMapState();
}

class _SeatMapState extends State<_SeatMap> {
  int? _picked;

  void _tap(int seat) {
    final first = _picked;
    if (first == null) return setState(() => _picked = seat);
    setState(() => _picked = null);
    if (first != seat) widget.onSwap!(first, seat);
  }

  @override
  Widget build(BuildContext context) {
    final look = context.look, picked = _picked;
    return Column(
      children: [
        Container(
          height: 232,
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            gradient: look.felt,
            borderRadius: BorderRadius.circular(28),
            border: Border.all(color: look.line, width: 1.5),
          ),
          child: Stack(
            children: [
              for (final (seat, at) in [
                (0, Alignment.bottomCenter),
                (widget.clockwise ? 3 : 1, Alignment.centerRight),
                (2, Alignment.topCenter),
                (widget.clockwise ? 1 : 3, Alignment.centerLeft),
              ])
                Align(alignment: at, child: _seat(seat, look)),
            ],
          ),
        ),
        if (widget.onSwap != null) ...[
          const SizedBox(height: 6),
          if (picked != null && widget.people[picked])
            TextButton(
              onPressed: () {
                setState(() => _picked = null);
                widget.onRemove!(picked);
              },
              child: Text('Send ${widget.names[picked]} away'),
            )
          else
            Text(
              picked == null
                  ? 'Tap two seats to swap them. Partners sit opposite.'
                  : 'Tap the seat to swap with',
              textAlign: TextAlign.center,
              style: TextStyle(height: 1.45, color: look.soft),
            ),
        ],
      ],
    );
  }

  Widget _seat(int seat, Look look) {
    final person = widget.people[seat], name = widget.names[seat];
    final color = teamColor(teamOf(seat));
    final can = widget.onSwap != null && seat != 0;
    return Semantics(
      button: can,
      selected: _picked == seat,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: can ? () => _tap(seat) : null,
        child: Container(
          width: 104,
          padding: const EdgeInsets.symmetric(vertical: 4),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            color: _picked == seat ? look.line.withValues(alpha: 0.5) : null,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircleAvatar(
                radius: 20,
                backgroundColor: person ? color : look.deep,
                child: person
                    ? Text(
                        name.characters.first.toUpperCase(),
                        textScaler: TextScaler.noScaling,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: Palette.onAccent,
                        ),
                      )
                    : Icon(Icons.smart_toy_outlined, color: look.soft),
              ),
              const SizedBox(height: 2),
              Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textScaler: TextScaler.noScaling,
                style: TextStyle(
                  height: 1.3,
                  fontWeight: FontWeight.w700,
                  color: person ? null : look.soft,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// What keeps Bluetooth from working, and how to sort it out.
class _Trouble extends StatelessWidget {
  const _Trouble({
    required this.state,
    required this.radio,
    required this.onRetry,
  });
  final WirelessState? state;
  final Wireless radio;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final state = this.state;
    final text = switch (state) {
      null => null,
      WirelessState.ready => '',
      WirelessState.unsupported =>
        'This phone has no Bluetooth, so it can\'t join a table. You can '
            'still play against the computer.',
      WirelessState.denied =>
        'To play with friends, let 29 find and connect to phones nearby. If '
            'your phone does not ask again, allow "Nearby devices" for 29 in '
            'the settings.',
      WirelessState.off => 'Bluetooth has to be on to play with friends.',
      WirelessState.locationDenied =>
        'Up to Android 11, a phone only finds new phones by Bluetooth if '
            'location is allowed. 29 never uses your location. Without it, '
            'you can still choose a phone you have paired with before.',
      WirelessState.locationOff =>
        'Up to Android 11, a phone only finds new phones by Bluetooth while '
            'location is switched on. 29 never uses your location. Without '
            'it, you can still choose a phone you have paired with before.',
    };
    if (text == null) return const _Busy('Getting Bluetooth ready');
    if (state == WirelessState.ready) return const SizedBox();
    final settings = switch (state) {
      WirelessState.denied || WirelessState.locationDenied => 'Open settings',
      WirelessState.locationOff => 'Location settings',
      _ => null,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(text, style: const TextStyle(fontSize: 16, height: 1.45)),
        const SizedBox(height: 14),
        if (state != WirelessState.unsupported)
          FilledButton(onPressed: onRetry, child: const Text('Try again')),
        if (settings != null) ...[
          const SizedBox(height: 10),
          OutlinedButton(
            onPressed: () => radio.openSettings(
              location: state == WirelessState.locationOff,
            ),
            child: Text(settings),
          ),
        ],
      ],
    );
  }
}

class _Busy extends StatelessWidget {
  const _Busy(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      const SizedBox.square(
        dimension: 22,
        child: CircularProgressIndicator(strokeWidth: 3),
      ),
      const SizedBox(width: 14),
      Expanded(child: Text(text, style: const TextStyle(fontSize: 16))),
    ],
  );
}

class _Page extends StatelessWidget {
  const _Page({required this.title, required this.children});
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(title)),
    body: SafeArea(
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(24, 12, 24, 32),
            children: children,
          ),
        ),
      ),
    ),
  );
}
