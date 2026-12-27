# 29 Card Game

The Indian card game 29 for Android. Offline, free, no ads, no tracking. You and a computer partner play two computer opponents.

<img src="store/1_play.png" width="480" alt="A trick in progress, sideways">

<img src="store/2_palace.png" width="480" alt="The Palace look, choosing whether to open trump">

<img src="store/3_midnight.png" width="480" alt="The Midnight look">

- Play sideways or upright
- Six ready-made looks, or mix six card faces, six backs and six tables yourself
- Card sounds and quiet background music, each with its own volume, and a mute button at the table
- Choose a careful, balanced or bold partner. Partner always plays at full strength; difficulty only changes your opponents
- Hints, and a look at every card after each hand
- The score is kept on cards, as at a real table: red hearts for points won, black spades for points lost
- See who took every round and what it was worth
- House rules: 7th card trump, single hand, pair, doubling, dealer must bid, last round point, high bids count double, heavy loss

## Rules used

Regional rules differ. These are the defaults; eight points can be changed under House rules:

- 32 cards ranked J 9 A 10 K Q 8 7, worth 28 points. No extra point for the last round.
- Bids from 16 to 28 on the first four cards. The holder can match a raise. If all pass, the hand is redealt.
- The bidder picks a trump suit in secret and keeps all eight cards. Or they let their 7th card decide: it lies face down after the second deal and returns to their hand when trump is opened.
- A player who can't follow suit may open trump, and must then play a trump if able. If nobody opens it in eight rounds, the hand is cancelled.
- Double (2 points) and redouble (4 points) before the second deal.
- Single hand: before the first lead, anyone with at least one card that could lose may play alone, without trump or doubling. Their partner sits out and they lead. All eight rounds win 3 points, the first lost round costs 3.
- King and Queen of trump: 4 points fewer for bidders (minimum 16), 4 more against them (maximum 28).
- Redeal if one player holds four Jacks or the defenders have no trumps.
- Only the bidding team, or the single player's, scores. The match ends at +6 or −6 (or ±3).

## Code

| Path | What it does |
| --- | --- |
| `lib/engine/game.dart` | All rules and match state, plain Dart |
| `lib/engine/ai.dart` | Computer players. They sample the cards they can't see and never peek |
| `lib/controller.dart` | Turn pacing, background thinking, autosave |
| `lib/audio.dart` | Card sounds and background music |
| `lib/store.dart` | Settings and saved match |
| `lib/ui/` | Screens |
| `tool/store_art_test.dart` | Renders the icon and store screenshots |

```
flutter test
flutter run
flutter test --update-goldens tool/store_art_test.dart
flutter build appbundle --release
```

Release builds need `android/key.properties` with `storeFile`, `storePassword`, `keyAlias` and `keyPassword`. It is ignored by git. Never commit it or the keystore. Raise the number after `+` in `version:` in `pubspec.yaml` for every Play upload.

Font: Plus Jakarta Sans, SIL Open Font License (`assets/fonts/OFL.txt`). Court card art: Byron Knoll, public domain, from [Vector-Playing-Cards](https://github.com/notpeter/Vector-Playing-Cards). Card sounds: [Kenney](https://kenney.nl), CC0. Music: "jazz improvisation looped" and "jazz aug 4 2021" by Alex McCulloch and "Bossa Nova" by Joth, all CC0.
