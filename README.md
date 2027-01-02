# 29 Card Game

The Indian card game 29 for Android. Offline, free, no ads, no tracking. Play with a computer partner against two computer opponents, or with up to three friends in the same room over Bluetooth.

<img src="store/1_play.png" width="480" alt="A trick in progress, sideways">

<img src="store/2_pair.png" width="480" alt="The Palace look, showing King and Queen of trump to lower the bid">

<img src="store/3_midnight.png" width="480" alt="The Midnight look">

<img src="store/7_friends.png" width="240" alt="A table hosted for friends, with three people and one computer player">

- Trump has its own corner beside your cards, where nothing covers it. Tap it to show it when you can't follow suit
- The score, the points and every round run along the top
- Two to four friends can play over Bluetooth, each on their own phone. The computer takes empty seats and stands in for anyone who loses the connection
- Play sideways or upright
- Six ready-made looks, or mix six card faces, six backs and six tables yourself
- Card sounds and quiet background music, each with its own volume, and a mute button at the table
- Choose a careful, balanced or bold partner. Partner always plays at full strength; difficulty only changes your opponents
- A light bulb for hints, and a look at every card after each hand
- The score is kept on cards, as at a real table: red hearts for points won, black spades for points lost
- See who took every round and what it was worth
- Played cards lie in a cross, each in front of its player, and the one that leads is framed
- Fast forward lights up as soon as the result is certain, so nobody plays the last cards for nothing
- House rules for the way your region plays, under Settings: start from Bangladesh, West Bengal, Uttar Pradesh or the rule book, then change any of 24 rules

## Rules used

Regional rules differ. These are the defaults, and [the table below](#house-rules) lists what can be changed under Settings, House rules:

- 32 cards ranked J 9 A 10 K Q 8 7, worth 28 points. The last round gives 1 more, so there are 29.
- If any of the four players has no J, 9, A or 10 among their eight cards, the cards are thrown in.
- Bids from 16 to 29 on the first four cards. The holder can match a raise. If all pass, the cards are thrown in.
- The bidder picks a trump suit in secret and keeps all eight cards. Or they let their 7th card decide: it lies face down after the second deal and returns to their hand when trump is shown. If the bidder then holds no J, 9, A or 10 of trump, counting the 7th card itself, the cards are thrown in.
- A player who can't follow suit may show trump, and must then play a trump if able. If nobody has after seven rounds, it turns over by itself and counts for the last one.
- Double (2 points) and redouble (4 points) before the second deal.
- Single hand: before the first lead, anyone with at least one card that could lose may play alone, without trump or doubling. Their partner sits out and they lead. All eight rounds win 3 points, the first lost round costs 3.
- Pair: if a player holds King and Queen of trump when trump is shown, the pair is shown by itself. That lowers the bid by 4 for the bidders (never below 16) or raises it by 4 against them (never above 29).
- The cards are also thrown in if one player holds four Jacks or the defenders have no trumps.
- The deal always passes to the next player, also after cards were thrown in. Nobody deals twice in a row.
- Only the bidding team, or the single player's, scores. Bidders who take all eight rounds win double (2, or 4 if it was doubled), and bidders who take less than half of their original bid lose double, whatever a pair did to it. The match ends at +6 or −6 (or ±3).
- Fast forward: once nothing a player cannot see could change the result, they may end the hand on their turn. That is when the bid is made, when it can no longer be made, or when they lead and win every round from there. If a double win or loss is still possible, only the side that would gain from it may end the hand, and gives it up. Computer players never do.

## House rules

A match keeps the rules it began with. At a table with friends the host's rules count, and everybody sees them before the cards are dealt.

| Rule | Usual | Or |
| --- | --- | --- |
| Last round | 1 point, 29 in all | Nothing, 28 in all |
| Less than half the bid | Costs more | Costs the same |
| All 8 rounds | Win more | Win the same |
| "More" means | Double | 1 point more |
| Half is measured on | The original bid | The bid after a pair |
| Points are checked in | All 8 cards | The first 4 cards, or not at all |
| After cards are thrown in | The next player deals | The same dealer deals again |
| Deal, bids and play go | To the right | To the left |
| Defenders without a trump | Deal again | Play on |
| All four Jacks in one hand | Deal again | Play on |
| Lowest bid, also after a pair | 16 | 15 or 17 |
| If someone bids higher | The holder may match | One turn each |
| All others pass | Next deal | The dealer plays at the lowest bid |
| Double and redouble | Yes | No |
| Bids of 21 or more | Start at 1 point | Start at 2 points |
| 7th card trump | Yes | No |
| 7th card trump needs | 1 point of its suit in all 8 cards | 1 more besides the 7th card, or nothing |
| King and Queen pair | Moves the bid by 4 | No pair |
| The pair is shown | Together with trump | Once its side has won a round after that |
| Nobody shows trump | It turns over for the last round | The hand is cancelled |
| Whoever shows trump | Must play one | May play any card |
| Bidder leads trump before it is shown | Allowed | Not allowed |
| Single hand | Yes | No |
| A single hand is worth | 3 | 6 or 8 |

The presets follow published descriptions, mainly [pagat.com](https://www.pagat.com/jass/29.html). Tables within a region differ too, so they are only a place to start.

## Code

| Path | What it does |
| --- | --- |
| `lib/engine/game.dart` | The course of a match, plain Dart |
| `lib/engine/rules.dart` | House rules and the regional presets |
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

`test/table_layout_test.dart` lays the table out in every situation, on small and large screens, and fails if anything covers anything else.

```
flutter test
flutter run
flutter test --update-goldens tool/store_art_test.dart
flutter build appbundle --release
```

Release builds need `android/key.properties` with `storeFile`, `storePassword`, `keyAlias` and `keyPassword`. It is ignored by git. Never commit it or the keystore. Raise the number after `+` in `version:` in `pubspec.yaml` for every Play upload.

Font: Plus Jakarta Sans, SIL Open Font License (`assets/fonts/OFL.txt`). Court card art: Byron Knoll, public domain, from [Vector-Playing-Cards](https://github.com/notpeter/Vector-Playing-Cards). Card sounds: [Kenney](https://kenney.nl), CC0. Music: "jazz improvisation looped" and "jazz aug 4 2021" by Alex McCulloch and "Bossa Nova" by Joth, all CC0.
