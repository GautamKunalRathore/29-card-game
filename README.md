# 29 Card Game

The Indian card game 29 for Android. Offline, free, no ads, no tracking. You and a computer partner play two computer opponents.

<img src="store/2_play.png" width="240" alt="A trick in progress"> <img src="store/3_bidding.png" width="240" alt="Bidding"> <img src="store/5_learn.png" width="240" alt="First lesson">

## Rules used

Regional rules differ. This game uses:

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

Font: Plus Jakarta Sans, SIL Open Font License (`assets/fonts/OFL.txt`).
