import 'package:ask_the_village/widgets/growth_studio_dashboard.dart';
import 'package:ask_the_village/widgets/monthly_gathering_schedule.dart';
import 'package:ask_the_village/services/admin_content_service.dart';
import 'package:ask_the_village/widgets/boundaries_book_screen.dart';
import 'package:ask_the_village/widgets/starting_over_book_screen.dart';
import 'package:ask_the_village/widgets/finding_myself_book_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('January gathering schedule and shared event use the rescheduled time', () {
    expect(MonthlyGatheringSchedule.start, DateTime.utc(2027, 1, 2, 16));
    expect(MonthlyGatheringSchedule.eventId, '2026-12-18');
    const label = 'January 2, 2027 · 11:00–11:45 a.m. Eastern Time';
    final now = DateTime(2027, 1, 1);
    final event = AdminContentService.currentVillagePlusGathering(now: now)!;
    expect(event.text('dateTimeLabel'), label);
    final existing = ManagedContentItem(id: event.id, data: {
      ...event.data,
      'dateTimeLabel': 'old date',
    });
    expect(AdminContentService.communityHubEventItems([existing], now: now)
        .single.text('dateTimeLabel'), label);
    expect(AdminContentService.withVillagePlusGatherings([existing], now: now)
        .single.text('dateTimeLabel'), label);
  });
  for (final width in [320.0, 390.0, 768.0]) {
    for (final scale in [1.0, 1.5]) {
      testWidgets(
        'Growth dashboard fits $width at $scale text scale and premium navigation',
        (tester) async {
          tester.view.physicalSize = Size(width, 1000);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          String? destination;
          var membershipOpened = false;
          await tester.pumpWidget(
            MaterialApp(
              home: MediaQuery(
                data: MediaQueryData(
                  size: Size(width, 1000),
                  textScaler: TextScaler.linear(scale),
                ),
                child: Scaffold(
                  body: SingleChildScrollView(
                    child: GrowthStudioDashboard(
                      entries: const [
                        {'entryType': 'milestone'},
                        {'entryType': 'mood'},
                        {
                          'entryType': 'guided',
                          'guidedJourneyId': 'existing-journey',
                        },
                      ],
                      onOpenTool: (mode) => destination = mode,
                      onMembership: () => membershipOpened = true,
                      bookMembershipVerifier: () async => true,
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          for (final key in ['growth-next-chapter']) {
            expect(
              tester.getRect(find.byKey(ValueKey(key))).center.dx,
              closeTo(width / 2, 1),
            );
          }

          if (scale == 1) {
            final covers = [
              for (var i = 0; i < 3; i++)
                find.byKey(ValueKey('growth-book-$i')),
            ];
            final bounds = covers.map(tester.getRect).toList();
            expect(bounds.last.right, lessThanOrEqualTo(width + 1));
            expect(bounds[0].width, closeTo(bounds[1].width, .1));
            expect(bounds[1].width, closeTo(bounds[2].width, .1));
          }
          expect(find.text('Ask the Village: App Welcome & Walkthrough\nJan 2 • 11 AM ET'), findsOneWidget);
          expect(find.text('Mood history'), findsNothing);
          expect(find.text('Your milestones'), findsNothing);
          for (final action in [
            'monthly-event',
            'monthly-focus',
            'monthly-challenge',
          ]) {
            final button = find.byKey(ValueKey('plus-$action'));
            await tester.ensureVisible(button);
            await tester.tap(button);
            await tester.pumpAndSettle();
            if (action == 'monthly-focus' || action == 'monthly-challenge') {
              expect(find.text(action == 'monthly-focus'
                  ? 'Monthly Focus is included with Village Plus.'
                  : 'December challenge · Village Plus exclusive'), findsOneWidget);
              await tester.pageBack();
            } else {
              expect(find.text('Ask the Village: App Welcome & Walkthrough'), findsOneWidget);
              expect(find.text('January 2, 2027 · 11:00–11:45 a.m. Eastern Time'), findsOneWidget);
              await tester.pageBack();
            }
            await tester.pumpAndSettle();
          }
          expect(destination, isNull);
          await tester.ensureVisible(
            find.byKey(const ValueKey('growth-book-0')),
          );
          await tester.tap(find.byKey(const ValueKey('growth-book-0')));
          await tester.pumpAndSettle();
          expect(find.byKey(const ValueKey('boundaries-book-page')), findsOneWidget);
          final page = tester.getRect(find.byKey(const ValueKey('boundaries-book-page')));
          await tester.tapAt(Offset(page.right - 12, page.center.dy));
          await tester.pump(const Duration(milliseconds: 300));
          await tester.pumpAndSettle();
          expect(find.text('A gentle beginning'), findsOneWidget);
          await tester.pageBack();
          await tester.pumpAndSettle();
          await tester.ensureVisible(find.byKey(const ValueKey('growth-book-1')));
          await tester.tap(find.byKey(const ValueKey('growth-book-1')));
          await tester.pumpAndSettle();
          expect(find.text('Welcome to\nStarting Over'), findsOneWidget);
          await tester.pageBack();
          await tester.pumpAndSettle();
          await tester.ensureVisible(find.byKey(const ValueKey('growth-book-2')));
          await tester.tap(find.byKey(const ValueKey('growth-book-2')));
          await tester.pumpAndSettle();
          expect(find.text('Finding Myself\nAgain'), findsOneWidget);
          await tester.pageBack();
          await tester.pumpAndSettle();
          expect(
            find.byKey(const ValueKey('growth-membership-price')),
            findsNothing,
          );
          expect(membershipOpened, isFalse);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
  testWidgets('Non-member can preview cover and two pages without a journal', (tester) async {
    tester.view.physicalSize = const Size(390, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(home: BoundariesBookScreen(
      membershipVerifier: () async => false,
    )));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('boundaries-preview-button')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('boundaries-preview-button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('boundaries-book-page')), findsOneWidget);
    expect(find.text('Welcome to\nBoundaries'), findsOneWidget);
    Future<void> flip() async {
      final rect = tester.getRect(find.byKey(const ValueKey('boundaries-book-page')));
      await tester.tapAt(Offset(rect.right - 12, rect.center.dy));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
    }
    await flip();
    expect(find.text('A gentle beginning'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    await flip();
    expect(find.text('What is a boundary?'), findsOneWidget);
    await flip();
    expect(find.text('What is a boundary?'), findsOneWidget);
    expect(find.textContaining('Join Village Plus to read the rest'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Starting Over preview keeps reflections and later pages locked', (tester) async {
    tester.view.physicalSize = const Size(390, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(home: StartingOverBookScreen(
      membershipVerifier: () async => false,
    )));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('starting-over-preview-button')));
    await tester.pumpAndSettle();
    expect(find.text('Welcome to\nStarting Over'), findsOneWidget);
    Future<void> flip() async {
      final rect = tester.getRect(find.byKey(const ValueKey('starting-over-book-page')));
      await tester.tapAt(Offset(rect.right - 12, rect.center.dy));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
    }
    await flip();
    expect(find.text('Beginning again'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    await flip();
    expect(find.text('Give the ending a name'), findsOneWidget);
    await flip();
    expect(find.text('Give the ending a name'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Finding Myself Again preview keeps later pages and writing locked', (tester) async {
    tester.view.physicalSize = const Size(390, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(home: FindingMyselfBookScreen(
      membershipVerifier: () async => false,
    )));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('finding-myself-preview-button')));
    await tester.pumpAndSettle();
    expect(find.text('Finding Myself\nAgain'), findsOneWidget);
    Future<void> flip() async {
      final rect = tester.getRect(find.byKey(const ValueKey('finding-myself-book-page')));
      await tester.tapAt(Offset(rect.right - 12, rect.center.dy));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
    }
    await flip();
    expect(find.text('A place to begin'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    await flip();
    expect(find.text('Meet yourself without a role'), findsOneWidget);
    await flip();
    expect(find.text('Meet yourself without a role'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

}
