import 'package:ask_the_village/widgets/village_plus_join_button.dart';
import 'package:ask_the_village/widgets/boundaries_book_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'Locked Boundaries book links to enrollment and rechecks access',
    (tester) async {
      var isMember = false;
      await tester.pumpWidget(
        MaterialApp(
          home: BoundariesBookScreen(membershipVerifier: () async => isMember),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Preview book'), findsOneWidget);
      expect(find.text('Check membership again'), findsNothing);
      final join = find.widgetWithText(FilledButton, 'Join Now');
      expect(find.byType(VillagePlusJoinButton), findsOneWidget);
      // Simulate returning from the external checkout.
      isMember = true;
      tester.widget<VillagePlusJoinButton>(find.byType(VillagePlusJoinButton)).onReturn();
      await tester.pumpAndSettle();
      expect(join, findsNothing);
      expect(
        find.byKey(const ValueKey('boundaries-book-page')),
        findsOneWidget,
      );
    },
  );
}
