import 'package:ask_the_village/widgets/january_challenge_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('January has twenty distinct action days', () {
    expect(januaryChallenge.length, 20);
    expect(januaryChallenge.map((day) => day.action).toSet().length, 20);
    for (final day in januaryChallenge) {
      expect(day.action.trim(), isNotEmpty);
      expect(day.prompt.trim(), isNotEmpty);
    }
  });

  testWidgets('Nonmembers see the four week journey but cannot journal', (tester) async {
    await tester.pumpWidget(MaterialApp(home: JanuaryChallengeScreen(
      membershipVerifier: () async => false,
    )));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('january-preview-button')));
    await tester.pumpAndSettle();
    expect(find.text('20 Days of Choosing Yourself'), findsOneWidget);
    expect(find.textContaining('Week 4'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    expect(find.text(januaryChallenge.first.action), findsNothing);
  });
}
