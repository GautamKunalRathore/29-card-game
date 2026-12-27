# 29 Card Game

The Indian card game 29 for Android. Offline, free, no ads, no tracking. You and a computer partner play two computer opponents.

<img src="store/1_play.png" width="480" alt="A trick in progress, sideways">

<img src="store/3_open_trump.png" width="480" alt="Choosing whether to open trump">

- Play sideways or upright, with classic or large-print cards and four table colours
- Choose a careful, balanced or bold partner. Partner always plays at full strength; difficulty only changes your opponents
- Hints, and a look at every card after each hand
- House rules: pair, doubling, dealer must bid, last trick point

## Rules used

Regional rules differ. These are the defaults; four of them can be changed under House rules:

- 32 cards ranked J 9 A 10 K Q 8 7, worth 28 points. No extra point for the last trick.
- Bids from 16 to 28 on the first four cards. The holder can match a raise. If all pass, the hand is redealt.
- The bidder hides one card face down as trump. A player who can't follow suit may open it, and must then play a trump if able.
- Double (2 points) and redouble (4 points) before the second deal.
- King and Queen of trump: 4 points fewer for bidders (minimum 16), 4 more against them (maximum 28).
- Redeal if one player holds four Jacks or the defenders have no trumps.
- Only the bidding team scores. The match ends at +6 or −6 (or ±3).

## Code

| Path | What it does |
| --- | --- |
| `lib/engine/game.dart` | All rules and match state, plain Dart |
| `lib/engine/ai.dart` | Computer players. They sample the cards they can't see and never peek |
| `lib/controller.dart` | Turn pacing, background thinking, autosave |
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

Font: Plus Jakarta Sans, SIL Open Font License (`assets/fonts/OFL.txt`). Court card art: Byron Knoll, public domain, from [Vector-Playing-Cards](https://github.com/notpeter/Vector-Playing-Cards).
