import 'package:ask_the_village/widgets/december_challenge_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('December has twenty distinct action days', () {
    expect(decemberChallenge.length, 20);
    expect(decemberChallenge.map((day) => day.action).toSet().length, 20);
    for (final day in decemberChallenge) {
      expect(day.action.trim(), isNotEmpty);
      expect(day.prompt.trim(), isNotEmpty);
    }
  });

  testWidgets('Nonmembers see the four week journey but cannot journal', (tester) async {
    await tester.pumpWidget(MaterialApp(home: DecemberChallengeScreen(
      membershipVerifier: () async => false,
    )));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('december-preview-button')));
    await tester.pumpAndSettle();
    expect(find.text('20 Days of Choosing Yourself'), findsOneWidget);
    await tester.scrollUntilVisible(find.textContaining('Week 4'), 250);
    expect(find.textContaining('Week 4'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    expect(find.text(decemberChallenge.first.action), findsNothing);
  });
}
