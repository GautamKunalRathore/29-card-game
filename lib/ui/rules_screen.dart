import 'package:material_ui/material_ui.dart';

import '../engine/rules.dart';
import '../store.dart';
import 'choice.dart';
import 'theme.dart';

/// In words, everything in [r] that is not as usual.
List<String> ruleNotes(Rules r) {
  const usual = Rules();
  return [
    if (r.minPoints != usual.minPoints)
      r.minPoints == MinPoints.off
          ? 'Hands without points are played'
          : 'Points are checked on the first 4 cards',
    if (r.sameDealer) 'The same player deals again after a thrown-in hand',
    if (!r.needTrumps) 'Hands are played even if the defenders have no trump',
    if (!r.fourJacks) 'Hands with all four Jacks are played',
    if (r.clockwise) 'Play goes to the left',
    if (r.minBid != usual.minBid) 'Bids start at ${r.minBid}',
    if (r.oneTurn) 'Everyone bids only once',
    if (r.dealerMustBid) 'The dealer bids ${r.minBid} if all others pass',
    if (!r.doubling) 'No doubling',
    if (r.highBids) 'Bids of ${Rules.highBid} or more start at 2 points',
    if (!r.seventh)
      'No 7th card trump'
    else if (r.seventhPoint != usual.seventhPoint)
      r.seventhPoint == SeventhPoint.off
          ? 'The 7th card needs no point of its suit'
          : 'The 7th card needs another point of its suit',
    if (!r.pair)
      'No King and Queen pair'
    else if (r.pairWaits)
      'A pair counts once its side has won a round after trump is shown',
    if (!r.lastOpens) 'The hand is cancelled if nobody shows trump',
    if (!r.openerTrumps) 'Whoever shows trump may play any card',
    if (r.trumpWaits) "The bidder can't lead trump before it is shown",
    if (!r.single)
      'No single hands'
    else if (r.singlePoints != usual.singlePoints)
      'A single hand is worth ${r.singlePoints}',
    if (!r.lastTrickPoint) 'No point for the last round, so 28 in all',
    if (!r.sweep) 'Nothing extra for all 8 rounds',
    if (!r.halfPenalty)
      'Nothing extra below half the bid'
    else if (r.halfOfGoal)
      'Half is measured on the bid after a pair',
    if (r.oneMore && (r.sweep || r.halfPenalty))
      'All 8 rounds and below half count 1 point more, not double',
  ];
}

/// What is not as usual at this table, for everybody who plays there.
class RuleNotes extends StatelessWidget {
  const RuleNotes({super.key, required this.rules});
  final Rules rules;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        'House rules in this match: ${rules.preset?.label ?? 'own mix'}',
        style: const TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w700,
          color: Palette.us,
        ),
      ),
      const SizedBox(height: 4),
      for (final note in ruleNotes(rules))
        Text('• $note', style: const TextStyle(fontSize: 16, height: 1.5)),
    ],
  );
}

/// Which rules are set, and the way to change them.
class HouseRules extends StatelessWidget {
  const HouseRules({super.key, required this.store});
  final Store store;

  @override
  Widget build(BuildContext context) {
    final rules = store.rules, look = context.look;
    final preset = rules.preset;
    final notes = ruleNotes(rules);
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Material(
        type: MaterialType.transparency,
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: look.line, width: 1.5),
          ),
          title: Text(
            'House rules: ${preset?.label ?? 'My rules'}',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          subtitle: Text(switch (notes) {
            [] => 'Tap to play the way your region does',
            [final a] => a,
            [final a, final b] => '$a. $b',
            [final a, ...] => '$a, and ${notes.length - 1} more changes',
          }, style: TextStyle(color: look.soft)),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => RulesScreen(store: store)),
          ),
        ),
      ),
    );
  }
}

/// Every rule that is not the same everywhere.
class RulesScreen extends StatelessWidget {
  const RulesScreen({super.key, required this.store});
  final Store store;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('House rules')),
    body: SafeArea(
      child: ListenableBuilder(
        listenable: store,
        builder: (context, _) => Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            // Not a lazy list, which would guess its length and jump about
            // while options come and go.
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: _all(context),
              ),
            ),
          ),
        ),
      ),
    ),
  );

  List<Widget> _all(BuildContext context) {
    final r = store.rules, soft = TextStyle(color: context.look.soft);
    void set(Rules rules) => store.rules = rules;
    final preset = r.preset, mine = store.myRules;
    return [
      const Text(
        'Tables differ, so set the game to the way you play it. Changes count '
        'from your next match. One that is under way keeps its rules.',
        style: TextStyle(height: 1.45),
      ),
      const SizedBox(height: 16),
      const Text('Start from', style: TextStyle(fontWeight: FontWeight.w700)),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        runSpacing: 4,
        children: [
          for (final p in RulePreset.values)
            ChoiceChip(
              label: Text(p.label),
              showCheckmark: false,
              selected: p == preset,
              onSelected: (_) => set(p.rules),
            ),
          if (mine != null)
            ChoiceChip(
              label: const Text('My rules'),
              showCheckmark: false,
              selected: preset == null,
              onSelected: (_) => set(mine),
            ),
        ],
      ),
      const SizedBox(height: 6),
      Text(switch (preset) {
        null => 'Your own mix.',
        RulePreset.usual || RulePreset.ruleBook => preset.blurb,
        _ =>
          '${preset.blurb} Tables in one region differ too, so check '
              'the rest below.',
      }, style: soft),

      const _Heading('Scoring'),
      Toggle(
        'Last round gives 1 point',
        detail: 'Makes 29 points in all, and bids go up to 29',
        value: r.lastTrickPoint,
        onChanged: (v) => set(r.copyWith(lastTrickPoint: v)),
      ),
      Toggle(
        'Below half of the bid costs more',
        detail: 'With a bid of 18, that is taking 8 points or less',
        value: r.halfPenalty,
        onChanged: (v) => set(r.copyWith(halfPenalty: v)),
      ),
      Toggle(
        'All 8 rounds win more',
        detail: 'If the side that called trump takes every round',
        value: r.sweep,
        onChanged: (v) => set(r.copyWith(sweep: v)),
      ),
      const SizedBox(height: 8),
      if (r.sweep || r.halfPenalty)
        Choice(
          title: 'More means',
          values: const [false, true],
          value: r.oneMore,
          label: (one) => one ? '1 point more' : 'Double',
          blurb: r.oneMore
              ? '2 instead of 1, and 3 instead of 2 if it was doubled.'
              : '2 instead of 1, and 4 instead of 2 if it was doubled.',
          onChanged: (v) => set(r.copyWith(oneMore: v)),
        ),
      if (r.halfPenalty && r.pair)
        Choice(
          title: 'Half is measured on',
          values: const [false, true],
          value: r.halfOfGoal,
          label: (after) => after ? 'Bid after a pair' : 'Original bid',
          blurb: r.halfOfGoal
              ? 'Bid 20, then your pair makes it 16: you need 8 points.'
              : 'Bid 20, then your pair makes it 16: you still need 10 points.',
          onChanged: (v) => set(r.copyWith(halfOfGoal: v)),
        ),

      const _Heading('Dealing'),
      Choice(
        title: 'Deal again if someone has no points',
        values: MinPoints.values,
        value: r.minPoints,
        label: (m) => m.label,
        blurb: switch (r.minPoints) {
          MinPoints.off => 'The hand is played whatever the cards are.',
          MinPoints.firstFour =>
            'Everyone needs a J, 9, A or 10 among their first four cards.',
          MinPoints.allEight =>
            'Everyone needs a J, 9, A or 10 once all cards are dealt.',
        },
        onChanged: (m) => set(r.copyWith(minPoints: m)),
      ),
      Choice(
        title: 'After cards are thrown in',
        values: const [false, true],
        value: r.sameDealer,
        label: (same) => same ? 'Same dealer again' : 'Next player deals',
        blurb: r.sameDealer
            ? 'Whoever dealt cards that were no good deals once more.'
            : 'Nobody deals twice in a row.',
        onChanged: (v) => set(r.copyWith(sameDealer: v)),
      ),
      Choice(
        title: 'Deal, bids and play go',
        values: const [false, true],
        value: r.clockwise,
        label: (left) => left ? 'To the left' : 'To the right',
        onChanged: (v) => set(r.copyWith(clockwise: v)),
      ),
      Toggle(
        'Defenders need a trump',
        detail: 'Deal again if neither of them has one',
        value: r.needTrumps,
        onChanged: (v) => set(r.copyWith(needTrumps: v)),
      ),
      Toggle(
        'No hand with all four Jacks',
        detail: 'Deal again if one player has them',
        value: r.fourJacks,
        onChanged: (v) => set(r.copyWith(fourJacks: v)),
      ),

      const _Heading('Bidding'),
      Choice(
        title: 'Lowest bid',
        values: const [15, 16, 17],
        value: r.minBid,
        label: (n) => '$n',
        blurb: r.pair ? 'A pair cannot bring the bid below it.' : null,
        onChanged: (v) => set(r.copyWith(minBid: v)),
      ),
      Choice(
        title: 'If someone bids higher',
        values: const [false, true],
        value: r.oneTurn,
        label: (once) => once ? 'One turn each' : 'You may match',
        blurb: r.oneTurn
            ? 'Everyone bids or passes once. The highest bid wins.'
            : 'Whoever holds the bid keeps it by matching a raise.',
        onChanged: (v) => set(r.copyWith(oneTurn: v)),
      ),
      Toggle(
        'Dealer must bid',
        detail: 'Plays at ${r.minBid} if the others pass',
        value: r.dealerMustBid,
        onChanged: (v) => set(r.copyWith(dealerMustBid: v)),
      ),
      Toggle(
        'Double and redouble',
        detail: 'Raises the stake to 2 or 4',
        value: r.doubling,
        onChanged: (v) => set(r.copyWith(doubling: v)),
      ),
      Toggle(
        'High bids count double',
        detail: 'Bids of ${Rules.highBid} or more start at 2 points',
        value: r.highBids,
        onChanged: (v) => set(r.copyWith(highBids: v)),
      ),

      const _Heading('Trump'),
      Toggle(
        '7th card trump',
        detail: 'The bidder may let their 7th card decide',
        value: r.seventh,
        onChanged: (v) => set(r.copyWith(seventh: v)),
      ),
      if (r.seventh) ...[
        const SizedBox(height: 8),
        Choice(
          title: 'With a 7th card, the bidder needs in trump',
          values: SeventhPoint.values,
          value: r.seventhPoint,
          label: (p) => p.label,
          blurb: switch (r.seventhPoint) {
            SeventhPoint.off => 'The hand is played whatever the card is.',
            SeventhPoint.any =>
              'A J, 9, A or 10 of that suit among all 8 cards. The 7th card '
                  'counts. Otherwise the hand is dealt again.',
            SeventhPoint.another =>
              'A J, 9, A or 10 of that suit besides the 7th card. Otherwise '
                  'the hand is dealt again.',
          },
          onChanged: (p) => set(r.copyWith(seventhPoint: p)),
        ),
      ],
      Toggle(
        'King and Queen pair',
        detail: 'It moves the bid by 4, but not below ${r.minBid}',
        value: r.pair,
        onChanged: (v) => set(r.copyWith(pair: v)),
      ),
      if (r.pair) ...[
        const SizedBox(height: 8),
        Choice(
          title: 'The pair is shown by itself',
          values: const [false, true],
          value: r.pairWaits,
          label: (wait) => wait ? 'After winning a round' : 'With trump',
          blurb: r.pairWaits
              ? 'Once trump is out, its side has to win a round first.'
              : 'As soon as trump is shown, if neither card was played.',
          onChanged: (v) => set(r.copyWith(pairWaits: v)),
        ),
      ],
      Toggle(
        'Trump always comes out',
        detail: r.lastOpens
            ? 'If nobody shows it, it turns over for the last round'
            : 'If nobody shows it, the hand is cancelled',
        value: r.lastOpens,
        onChanged: (v) => set(r.copyWith(lastOpens: v)),
      ),
      Toggle(
        'Show it, play it',
        detail: 'Whoever shows trump must play one if they can',
        value: r.openerTrumps,
        onChanged: (v) => set(r.copyWith(openerTrumps: v)),
      ),
      Toggle(
        'Trump has to wait',
        detail: "The bidder can't lead trump before it is shown",
        value: r.trumpWaits,
        onChanged: (v) => set(r.copyWith(trumpWaits: v)),
      ),
      Toggle(
        'Single hand',
        detail: 'Play alone without trump and win all 8 rounds',
        value: r.single,
        onChanged: (v) => set(r.copyWith(single: v)),
      ),
      if (r.single) ...[
        const SizedBox(height: 8),
        Choice(
          title: 'A single hand wins or costs',
          values: const [3, 6, 8],
          value: r.singlePoints,
          label: (n) => '$n points',
          onChanged: (v) => set(r.copyWith(singlePoints: v)),
        ),
      ],
    ];
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 22, bottom: 10),
    child: Text(
      text,
      style: const TextStyle(
        fontSize: 18,
        fontWeight: FontWeight.w800,
        color: Palette.us,
      ),
    ),
  );
}
