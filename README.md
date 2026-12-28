# 29 Card Game

The Indian card game 29 for Android. Offline, free, no ads, no tracking. Play with a computer partner against two computer opponents, or with up to three friends in the same room over Bluetooth.

<img src="store/1_play.png" width="480" alt="A trick in progress, sideways">

<img src="store/2_pair.png" width="480" alt="The Palace look, showing King and Queen of trump to lower the bid">

<img src="store/3_midnight.png" width="480" alt="The Midnight look">

<img src="store/7_friends.png" width="240" alt="A table hosted for friends, with three people and one computer player">

- Trump lies in the middle of the table, and the score, the points and every round run along the top
- Two to four friends can play over Bluetooth, each on their own phone. The computer takes empty seats and stands in for anyone who loses the connection
- Play sideways or upright
- Six ready-made looks, or mix six card faces, six backs and six tables yourself
- Card sounds and quiet background music, each with its own volume, and a mute button at the table
- Choose a careful, balanced or bold partner. Partner always plays at full strength; difficulty only changes your opponents
- Hints, and a look at every card after each hand
- The score is kept on cards, as at a real table: red hearts for points won, black spades for points lost
- See who took every round and what it was worth
- Close a round as soon as its result is certain, instead of playing the last cards
- House rules: cards without points, 7th card trump, single hand, pair, doubling, dealer must bid, last round point, high bids count double, all 8 rounds, heavy loss, no leading trump before it is open

## Rules used

Regional rules differ. These are the defaults; eleven points can be changed under House rules:

- 32 cards ranked J 9 A 10 K Q 8 7, worth 28 points. The last round gives 1 more, so there are 29.
- If any of the four players has no J, 9, A or 10 among their eight cards, the hand is dealt again. The house rule can look at the first four cards instead, before the bidding, or be switched off.
- Bids from 16 to 29 on the first four cards. The holder can match a raise. If all pass, the hand is redealt.
- The bidder picks a trump suit in secret and keeps all eight cards. Or they let their 7th card decide: it lies face down after the second deal and returns to their hand when trump is opened. If the bidder then holds no J, 9, A or 10 of trump, counting the 7th card itself, the hand is dealt again.
- A player who can't follow suit may open trump, and must then play a trump if able. If nobody opens it in eight rounds, the hand is cancelled.
- Double (2 points) and redouble (4 points) before the second deal.
- Single hand: before the first lead, anyone with at least one card that could lose may play alone, without trump or doubling. Their partner sits out and they lead. All eight rounds win 3 points, the first lost round costs 3.
- Pair: a player who holds King and Queen of trump may show them on their turn, once trump is open and their team has won a round since. That lowers the bid by 4 for the bidders (never below 16) or raises it by 4 against them (never above 29).
- Redeal if one player holds four Jacks or the defenders have no trumps.
- Only the bidding team, or the single player's, scores. Bidders who take all eight rounds win double (2, or 4 if it was doubled), and bidders who take less than half of their bid lose double. The match ends at +6 or −6 (or ±3).
- Closing the round: once trump is open and nothing a player cannot see could change the result, they may end the hand on their turn. That is when the bid is made, when it can no longer be made, or when they lead and win every round from there. If a double win or loss is still possible, only the side that would gain from it may close, and gives it up. Computer players never close.

## Code

| Path | What it does |
| --- | --- |
| `lib/engine/game.dart` | All rules and match state, plain Dart |
| `lib/engine/move.dart` | One player's move, as made on screen, by the computer or on a friend's phone |
| `lib/engine/ai.dart` | Computer players. They sample the cards they can't see and never peek |
| `lib/controller.dart` | Turn pacing, background thinking, autosave |
| `lib/friends/` | Tables with friends: the host's side, the guest's side, their messages and the way to Bluetooth |
| `android/…/Bluetooth.kt` | Finds phones and carries messages between them |
| `lib/audio.dart` | Card sounds and background music |
| `lib/store.dart` | Settings and saved match |
| `lib/ui/` | Screens |
| `tool/store_art_test.dart` | Renders the icon and store screenshots |

### Playing with friends

The host's phone runs the match and is the only one that knows all the cards. After every change it sends each guest the table from that guest's seat, with everything they may not see replaced by a blank (`Game.view`). Guests send back only their moves, which the host checks against the rules. The phones use Bluetooth Classic, so there is no server and the app has no internet permission. Raise `protocolVersion` in `lib/friends/protocol.dart` with every change to the messages or the rules.

`test/friends_test.dart` plays whole matches between phones without needing any Bluetooth.

```
flutter test
flutter run
flutter test --update-goldens tool/store_art_test.dart
flutter build appbundle --release
```

Release builds need `android/key.properties` with `storeFile`, `storePassword`, `keyAlias` and `keyPassword`. It is ignored by git. Never commit it or the keystore. Raise the number after `+` in `version:` in `pubspec.yaml` for every Play upload.

Font: Plus Jakarta Sans, SIL Open Font License (`assets/fonts/OFL.txt`). Court card art: Byron Knoll, public domain, from [Vector-Playing-Cards](https://github.com/notpeter/Vector-Playing-Cards). Card sounds: [Kenney](https://kenney.nl), CC0. Music: "jazz improvisation looped" and "jazz aug 4 2021" by Alex McCulloch and "Bossa Nova" by Joth, all CC0.
