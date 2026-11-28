import 'package:ask_the_village/widgets/monthly_focus_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('Nonmember preview accepts temporary typing without saving', (tester) async {
    tester.view.physicalSize = const Size(800, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(home: MonthlyFocusScreen(
      membershipVerifier: () async => false,
    )));
    await tester.pumpAndSettle();
    expect(find.text('Building Boundaries'), findsNothing);
    final previewButton = find.byKey(const ValueKey('monthly-focus-preview-button'));
    expect(previewButton, findsOneWidget);
    expect(find.ancestor(of: previewButton, matching: find.byType(FilledButton)), findsOneWidget);
    expect(find.byIcon(Icons.menu_book_outlined), findsOneWidget);
    await tester.tap(previewButton);
    await tester.pumpAndSettle();
    expect(find.text('Building Boundaries'), findsOneWidget);
    expect(find.text('C.A.R.E. at a glance'), findsOneWidget);
    final overview = List.generate(4, (i) =>
      tester.getTopLeft(find.byKey(ValueKey('care-overview-${i + 1}'))));
    expect(overview.map((point) => point.dy).toSet(), hasLength(1));
    for (var i = 1; i < overview.length; i++) {
      expect(overview[i].dx, greaterThan(overview[i - 1].dx));
    }
    expect(tester.widget<Text>(find.text('Building Boundaries')).maxLines, 1);
    expect(tester.widget<Text>(find.text('Explore the C.A.R.E. lessons')).maxLines, 1);
    expect(find.byKey(const ValueKey('monthly-focus-journal-1')), findsNothing);
    final checkIn = find.byKey(const ValueKey('monthly-focus-week-1'));
    await tester.scrollUntilVisible(checkIn, 250, scrollable: find.byType(Scrollable).last);
    await tester.tap(checkIn);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('monthly-focus-journal-1')), findsOneWidget);
    await tester.tap(checkIn);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('monthly-focus-journal-1')), findsNothing);
    await tester.tap(checkIn);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('monthly-focus-journal-1')), 250,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.textContaining('When do I feel most drained after saying yes?'), findsOneWidget);
    expect(find.text('Save requires Village Plus'), findsOneWidget);
    expect(tester.widget<OutlinedButton>(find.ancestor(
      of: find.text('Save requires Village Plus'), matching: find.byType(OutlinedButton))).onPressed, isNull);
    expect(find.text('Mark Week Complete'), findsNothing);
    expect(tester.widget<TextField>(find.byType(TextField)).readOnly, isFalse);
    await tester.enterText(find.byType(TextField), 'A boundary I want to practice');
    expect(find.text('A boundary I want to practice'), findsOneWidget);
    expect(find.textContaining('Your draft and progress will disappear'), findsOneWidget);
    final practice = find.byType(CheckboxListTile).first;
    await tester.scrollUntilVisible(practice, 250,
      scrollable: find.byType(Scrollable).last);
    await tester.ensureVisible(practice);
    await tester.pumpAndSettle();
    expect(tester.widget<CheckboxListTile>(practice).value, isFalse);
    await tester.tap(practice);
    await tester.pumpAndSettle();
    expect(tester.widget<CheckboxListTile>(practice).value, isTrue);
    expect(find.text('5%'), findsOneWidget);
    expect(find.textContaining('Preview checks and progress reset'), findsOneWidget);
  });
  for (final width in [320.0, 390.0, 768.0, 1280.0]) {
    testWidgets('Monthly Focus fits at $width and keeps every week accessible', (tester) async {
      tester.view.physicalSize = Size(width, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(MaterialApp(home: MonthlyFocusScreen(
        membershipVerifier: () async => true,
      )));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Building Boundaries'), findsOneWidget);
      final week4 = find.byKey(const ValueKey('monthly-focus-week-4'));
      await tester.scrollUntilVisible(week4, 250, scrollable: find.byType(Scrollable).last);
      await tester.ensureVisible(week4);
      await tester.pumpAndSettle();
      await tester.tap(week4);
      await tester.pumpAndSettle();
      expect(find.text('Evolve'), findsOneWidget);
      expect(find.text('Build a gentler rhythm'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
