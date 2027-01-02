import 'package:material_ui/material_ui.dart';

import '../engine/cards.dart';
import '../engine/rules.dart';
import 'card_view.dart';
import 'rules_screen.dart';
import 'theme.dart';

/// A lesson is a short explanation and one question answered by tapping cards.
class Lesson {
  const Lesson({
    required this.title,
    required this.text,
    required this.question,
    required this.cards,
    required this.right,
    required this.why,
    this.table = const [],
  });
  final String title, text, question, why;

  /// Cards already on the table, then the cards to choose from.
  final List<String> table, cards;
  final Set<String> right;
}

const lessons = [
  Lesson(
    title: 'Jack is king',
    text:
        '29 uses 32 cards, 7 to Ace. In every suit the order is '
        'J, 9, A, 10, K, Q, 8, 7. The Jack is worth 3 points, the 9 is 2, '
        'the Ace and 10 are 1 each. The rest are worth nothing.',
    question: 'All four played spades. Which card wins the round?',
    cards: ['AS', '9S', 'KS', '10S'],
    right: {'9S'},
    why: 'With no Jack around, the 9 beats the Ace, 10 and King.',
  ),
  Lesson(
    title: 'Follow suit',
    text:
        'You and Partner play against Left and Right. Play goes to the right. '
        'If you have the suit that was led, you must play it.',
    question: 'Hearts were led. Which card may you play?',
    table: ['10H'],
    cards: ['JS', '7H', '9C', 'AD'],
    right: {'7H'},
    why: 'You hold a heart, so you must play it, even a losing one.',
  ),
  Lesson(
    title: 'Bidding',
    text:
        'The cards hold 28 points and the last round adds 1, so there are 29. '
        'After four cards, players bid how many their team will take, from 16 '
        'up. If someone raises you, match them to keep the bid. The winner '
        'picks a trump suit in secret and keeps every card.',
    question: 'You won the bid. Which suit makes the best trump?',
    cards: ['JC', '9C', '7H', 'QD'],
    right: {'JC', '9C'},
    why:
        'Clubs: you hold the two strongest. With weak cards, let your 7th '
        'card decide instead. It lies face down until trump is shown.',
  ),
  Lesson(
    title: 'Showing trump',
    text:
        "Trump stays secret and has no power until it is shown. If you can't "
        'follow suit you may tap Show trump, or trump itself. You must then '
        'play a trump if you have one. From then on, any trump beats every '
        'other suit.',
    question: 'You showed trump and it is diamonds. Which card may you play?',
    table: ['JH', '9H'],
    cards: ['JS', '7D', 'AC', '9S'],
    right: {'7D'},
    why: 'Even the 7 of trump beats the Jack of hearts.',
  ),
  Lesson(
    title: 'The pair',
    text:
        'King and Queen of trump in one hand are a pair. As soon as trump is '
        'shown, the pair is shown too, all by itself. If the bidding side '
        'has it, the bid drops by 4, but never below 16. If the other side '
        'has it, the bid goes up by 4. Play one of the two before that, and '
        'the pair is gone.',
    question: 'Trump is spades. Which two cards are the pair?',
    cards: ['KS', 'JS', 'QS', 'KH'],
    right: {'KS', 'QS'},
    why: 'With a bid of 20, your pair would bring it down to 16.',
  ),
  Lesson(
    title: 'Playing single',
    text:
        'Once all cards are dealt, anyone with at least one card that could '
        'lose may play single. Partner puts their cards down, there is no '
        'trump, and you must win all 8 rounds. It wins or costs 3 points.',
    question: 'You play single. Which card is your weak one?',
    cards: ['JS', '9S', '8D', 'JH'],
    right: {'8D'},
    why:
        'Any higher diamond beats it. Lead your safe cards first and hope '
        'the others throw their diamonds away.',
  ),
];

class LearnScreen extends StatefulWidget {
  const LearnScreen({super.key});

  @override
  State<LearnScreen> createState() => _LearnScreenState();
}

class _LearnScreenState extends State<LearnScreen> {
  int _index = 0;
  final _found = <String>{};
  String? _wrong;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(
        _index < lessons.length
            ? 'Lesson ${_index + 1} of ${lessons.length}'
            : 'Rules',
      ),
      actions: [
        if (_index < lessons.length)
          TextButton(
            onPressed: () => setState(() => _index = lessons.length),
            child: const Text('All rules'),
          ),
      ],
    ),
    body: SafeArea(
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: _index < lessons.length
              ? _lesson(lessons[_index])
              : const RulesList(),
        ),
      ),
    ),
  );

  void _tap(Lesson l, String code) => setState(() {
    if (l.right.contains(code)) {
      _found.add(code);
      _wrong = null;
    } else {
      _wrong = code;
    }
  });

  Widget _lesson(Lesson l) {
    final done = _found.length == l.right.length;
    return SingleChildScrollView(
      key: ValueKey(_index),
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l.title,
            style: const TextStyle(
              fontSize: 30,
              fontWeight: FontWeight.w800,
              color: Palette.us,
            ),
          ),
          const SizedBox(height: 12),
          Text(l.text, style: const TextStyle(fontSize: 17, height: 1.5)),
          const SizedBox(height: 28),
          if (l.table.isNotEmpty) ...[
            Text('On the table', style: TextStyle(color: context.look.soft)),
            const SizedBox(height: 8),
            Row(
              children: [
                for (final code in l.table)
                  Padding(
                    padding: const EdgeInsets.only(right: 10),
                    child: CardView(PlayingCard.parse(code), width: 54),
                  ),
              ],
            ),
            const SizedBox(height: 24),
          ],
          Text(
            l.question,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              for (final code in l.cards)
                Semantics(
                  button: true,
                  child: GestureDetector(
                    onTap: done ? null : () => _tap(l, code),
                    child: CardView(
                      PlayingCard.parse(code),
                      width: 66,
                      highlight: _found.contains(code) ? Palette.us : null,
                      dimmed: code == _wrong,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 18),
          Semantics(
            liveRegion: true,
            child: Text(
              done
                  ? 'Right. ${l.why}'
                  : _wrong != null
                  ? 'Not that one. Try another card.'
                  : _found.isNotEmpty
                  ? 'Right. Find the other one.'
                  : '',
              style: TextStyle(
                fontSize: 16,
                height: 1.4,
                color: _wrong == null ? Palette.us : Palette.them,
              ),
            ),
          ),
          const SizedBox(height: 18),
          if (done)
            FilledButton(
              onPressed: () {
                if (_index == lessons.length - 1) {
                  Navigator.of(context).pop();
                } else {
                  setState(() {
                    _index++;
                    _found.clear();
                    _wrong = null;
                  });
                }
              },
              child: Text(
                _index == lessons.length - 1 ? 'Done' : 'Next lesson',
              ),
            ),
        ],
      ),
    );
  }
}

const _rules = [
  (
    'Teams and cards',
    'Four players, partners opposite. 32 cards, ranked J 9 A 10 K Q 8 7 in '
        'every suit. J is 3 points, 9 is 2, A and 10 are 1. That makes 28, and '
        'whoever wins the last round gets 1 more: 29 points in all.',
  ),
  (
    'Bidding',
    "Everyone gets four cards. The player on the dealer's right speaks "
        'first. Bids run from 16 to 29. The holder of the bid can match a '
        'raise; the challenger must then go higher or pass. If all four pass, '
        'the cards are dealt again.',
  ),
  (
    'Trump',
    'The winning bidder picks a suit in secret. No card is put away, and '
        'only the bidder knows the suit until trump is shown.',
  ),
  (
    '7th card',
    'With weak cards, or after a bluff, the bidder can let their 7th card '
        'decide: the third card of the second deal. It lies face down, only '
        'the bidder may look at it, and it cannot be played until trump is '
        'shown. Then it goes back to their hand.',
  ),
  (
    'Double and redouble',
    'Before the last four cards are dealt, a defender may double the stake '
        'from 1 to 2. The bidding side may then redouble it to 4.',
  ),
  (
    'Shuffling again',
    'Everyone needs at least one point card, a J, 9, A or 10, among their '
        'eight cards. If somebody has none, those cards are shown and the next '
        'player deals. If the 7th card is trump, the bidder also needs a '
        'point card of that suit among their eight, and the 7th card itself '
        'counts. The hand is dealt again too if one player holds all four '
        'Jacks, or if the defenders have no trumps at all.',
  ),
  (
    'Playing',
    "The player on the dealer's right leads. Follow suit if you can. The "
        'highest card of the suit led wins, unless a trump is played after '
        'trump is shown. The winner leads the next round.',
  ),
  (
    'Showing trump',
    "If you can't follow suit you may show trump, or simply play another "
        'card. Tap Show trump, or trump itself in its corner. If you show it '
        'you must play a trump if you have one. Trump cards played earlier in '
        'the round do not count as trumps.',
  ),
  (
    'If nobody shows it',
    'If trump is still hidden after 7 rounds, it turns over by itself and '
        'counts for the last round, so any trump among the last cards can '
        'win it.',
  ),
  (
    'Single hand',
    'Before the first card is led, anyone may play single if at least one of '
        'their cards could lose. You are asked when you hold a Jack. Partner '
        'puts their cards down, there is no trump and no doubling, and the '
        'single player leads. Winning all 8 rounds gives 3 points. The first '
        'lost round ends the hand and costs 3.',
  ),
  (
    'Pair',
    'King and Queen of trump in one hand, with neither played yet. They are '
        'shown by themselves as soon as trump is. If the bidding side has '
        'them, the bid drops by 4, but not below 16. If the other side has '
        'them, it goes up by 4, but not above 29. A house rule can make the '
        'pair wait until its side has won a round after that.',
  ),
  (
    'Fast forward',
    'Once the result is certain, Fast forward lights up on your turn and ends '
        'the hand without the last cards. That is when the bid is made, when '
        'it can no longer be made, or when you lead and nobody can beat your '
        'cards. It is offered only if nothing you cannot see could change the '
        'result, such as a pair while trump is hidden. The computer never '
        'uses it. If a side could still win double, or make the bidders lose '
        'double, only that side may end the hand. The button is not lit then, '
        'because there is still something to play for.',
  ),
  (
    'Scoring',
    'Only the bidding team scores: plus the stake if they reach the bid, '
        'minus the stake if they miss. The stake is 1, doubled 2, redoubled 4. '
        'Bidders who take all 8 rounds win double: 2 instead of 1, or 4 if '
        'it was doubled. Bidders who take less than half of what they bid '
        'lose double. Points won are red hearts on your '
        'score card, points lost are black spades. Six hearts win the match, '
        'six spades lose it (three in a quick match).',
  ),
  (
    'House rules',
    'Tables differ from region to region. Under Settings, House rules you can '
        'start from the way they play in one region and change every rule that '
        'is not the same everywhere: who deals again, the lowest bid, the '
        'direction of play, the 7th card, the pair, single hands, and what '
        'the last round, all 8 rounds and less than half the bid are worth. '
        'They count from your next match.',
  ),
  (
    'Playing with friends',
    'Up to four of you, each on your own Android phone in the same room, '
        'linked by Bluetooth. One phone hosts, and the host chooses the rules '
        'and the seats. The computer plays the empty seats, and fills in for '
        'anyone who leaves or loses the connection until they are back. '
        "Nobody's phone is ever sent another player's cards.",
  ),
  (
    'Fair cards',
    'Every deal is a plain random shuffle and difficulty never changes it. '
        "The computer players can't see your cards. After each hand you can "
        'look at every card that was played.',
  ),
  (
    'Why 29?',
    'The cards hold 28 points, and the last round is worth 1 more. Some '
        'tables leave that point out. You can do so under Settings, House '
        'rules.',
  ),
];

class RulesList extends StatelessWidget {
  const RulesList({super.key, this.match = const Rules()});

  /// The rules of the match that is being played.
  final Rules match;

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
    children: [
      if (match != const Rules()) ...[
        RuleNotes(rules: match),
        const SizedBox(height: 8),
        Text(
          'Below are the usual rules, which hold for everything else.',
          style: TextStyle(color: context.look.soft),
        ),
        const SizedBox(height: 18),
      ],
      for (final (title, text) in _rules) ...[
        Text(
          title,
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: Palette.us,
          ),
        ),
        const SizedBox(height: 4),
        Text(text, style: const TextStyle(fontSize: 16, height: 1.5)),
        const SizedBox(height: 18),
      ],
    ],
  );
}
