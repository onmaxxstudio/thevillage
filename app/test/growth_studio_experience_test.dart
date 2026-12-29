import 'package:ask_the_village/widgets/growth_studio_experience.dart';
import 'package:ask_the_village/widgets/village_tab_header.dart';
import 'package:ask_the_village/services/notification_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const tabTitles = [
    'My Circle', 'Share with the Village', 'The Village',
    'Community Hub', 'Growth Studio', 'Plan My Week',
  ];
  for (final width in [320.0, 390.0, 768.0]) {
    for (final scale in [1.0, 1.5]) {
      testWidgets('All root mastheads match at $width / $scale', (tester) async {
        tester.view.physicalSize = Size(width, 850);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(() => NotificationService.unreadCount.value = 0);
        NotificationService.unreadCount.value = 12;
        var menuTaps = 0;
        var bellTaps = 0;
        double? titleSize;
        for (final title in tabTitles) {
          await tester.pumpWidget(MaterialApp(
            home: MediaQuery(
              data: MediaQueryData(size: Size(width, 850),
                padding: const EdgeInsets.only(top: 20),
                textScaler: TextScaler.linear(scale)),
              child: Scaffold(body: VillageRootTabLayout(
                title: title,
                onMenu: () => menuTaps++,
                onNotifications: () => bellTaps++,
                child: Builder(builder: (context) {
                  expect(VillageRootTabLayout.hasHeader(context), isTrue);
                  expect(MediaQuery.paddingOf(context).top, 0);
                  return const SizedBox.expand();
                }),
              )),
            ),
          ));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(find.text('Ask the Village'), findsOneWidget);
          expect(find.text(title), findsOneWidget);
          expect(find.text('9+'), findsOneWidget);
          expect(find.byTooltip('Menu'), findsOneWidget);
          expect(find.byTooltip('Notifications'), findsOneWidget);
          final currentSize = tester.widget<Text>(find.text(title)).style!.fontSize;
          titleSize ??= currentSize;
          expect(currentSize, titleSize);
          final expected = VillageTabHeader.homeIconScale(
            width, nonPhoneWeb: false, textScale: scale);
          expect(tester.widget<Icon>(find.byIcon(Icons.menu_rounded)).size, closeTo(30 * expected, .01));
          expect(tester.widget<Icon>(find.byIcon(Icons.notifications_none_rounded)).size, closeTo(29 * expected, .01));
          final menuRect = tester.getRect(find.byTooltip('Menu'));
          final bellRect = tester.getRect(find.byTooltip('Notifications'));
          final titleRect = tester.getRect(find.text(title));
          expect(menuRect.width, closeTo(48, .01));
          expect(bellRect.width, closeTo(48, .01));
          expect(menuRect.right, lessThanOrEqualTo(titleRect.left));
          expect(bellRect.left, greaterThanOrEqualTo(titleRect.right));
          expect(menuRect.center.dy, closeTo(bellRect.center.dy, .01));
          await tester.tap(find.byTooltip('Menu'));
          await tester.tap(find.byTooltip('Notifications'));
        }
        expect(menuTaps, tabTitles.length);
        expect(bellTaps, tabTitles.length);
      });
    }
  }

  for (final width in [320.0, 390.0, 768.0]) {
    for (final scale in [1.0, 1.5]) {
      testWidgets(
        'Approved composition keeps every tool working at $width / $scale',
        (tester) async {
          tester.view.physicalSize = Size(width, 1100);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          String? destination;
          var writes = 0;
          var back = 0;
          var settings = 0;
          var membership = 0;
          await tester.pumpWidget(
            MaterialApp(
              home: MediaQuery(
                data: MediaQueryData(
                  size: Size(width, 1100),
                  textScaler: TextScaler.linear(scale),
                ),
                child: Scaffold(
                  body: SingleChildScrollView(
                    child: GrowthStudioExperience(
                      entries: const [
                        {'entryType': 'mood', 'mood': 'Calm'},
                        {'entryType': 'milestone', 'title': 'A real saved win'},
                        {
                          'entryType': 'guided',
                          'guidedJourneyId': 'existing',
                          'title': 'My existing journey',
                          'guidedJourneyAnswers': ['My answer', ''],
                        },
                      ],
                      onOpenTool: (value) => destination = value,
                      onWrite: () => writes++,
                      onBack: () => back++,
                      onSettings: () => settings++,
                      onMembership: () => membership++,
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          if (scale == 1) {
            final actions = [
              'monthly-event',
              'monthly-focus',
              'monthly-challenge',
            ];
            final bottoms = actions
                .map(
                  (key) =>
                      tester.getRect(find.byKey(ValueKey('plus-$key'))).bottom,
                )
                .toList();
            expect(bottoms[1], closeTo(bottoms[0], 1));
            expect(bottoms[2], closeTo(bottoms[0], 1));
          }
          final pairedModes = [
            'prompts',
            'guided',
            'gratitude',
            'mood',
            'milestones',
            'goals',
            'letters',
            'budget',
          ];
          final budget = tester.getSize(
            find.byKey(const ValueKey('growth-tool-budget')),
          );
          for (final mode in pairedModes) {
            final size = tester.getSize(
              find.byKey(ValueKey('growth-tool-$mode')),
            );
            expect(size.width, closeTo(budget.width, .1));
            expect(size.height, closeTo(budget.height, .1));
          }
          for (final mode in [
            'write',
            'prompts',
            'guided',
            'gratitude',
            'mood',
            'milestones',
            'goals',
            'letters',
            'budget',
          ]) {
            final target = find.byKey(ValueKey('growth-tool-$mode'));
            expect(target, findsOneWidget);
            await tester.ensureVisible(target);
            await tester.tap(target);
            if (mode == 'write') {
              expect(writes, 1);
            } else {
              expect(destination, mode);
            }
          }
          await tester.ensureVisible(find.byTooltip('Back'));
          await tester.tap(find.byTooltip('Back'));
          await tester.tap(find.byTooltip('Settings'));
          expect(back, 1);
          expect(settings, 1);
          expect(membership, 0);
          expect(find.text('Monthly Challenge'), findsOneWidget);
          expect(find.text('Monthly Event'), findsOneWidget);
          expect(find.text('Monthly Focus'), findsOneWidget);
          expect(find.text('You’re Not Alone'), findsNothing);
          final continueButton = find.byKey(const ValueKey('growth-continue'));
          await tester.ensureVisible(continueButton);
          await tester.tap(continueButton);
          expect(destination, 'guided');
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
}
