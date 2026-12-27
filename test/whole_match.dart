import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

/// Plays a match from the home screen to its end and back. Kept in separate
/// test files so they run at the same time.
void wholeMatch(String name, Size size, [double scale = 1]) {
  setUpAll(loadFonts);

  testWidgets('a whole match can be played on a $name', (tester) async {
    setScreen(tester, size);
    final store = await testStore({'target': 3, 'speed': 'fast'});
    await tester.pumpWidget(app(store, textScale: scale));
    await tester.ensureVisible(find.text('Play'));
    await tester.pump();
    await tester.tap(find.text('Play'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Deal the cards'));
    await tester.tap(find.text('Deal the cards'));
    await tester.pump();
    await playUntil(tester, 'the match');
    expect(store.played, 1);
    expect(store.loadMatch(), isNull);
    await tester.ensureVisible(find.text('Home'));
    await tester.pump();
    await tester.tap(find.text('Home'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Matches won'), findsOneWidget);
  });
}
