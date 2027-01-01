import 'package:ask_the_village/screens/admin_dashboard_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('non-admin cannot start the analytics request', (tester) async {
    var calls = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: AdminDashboardScreen(
          checkAccess: () async => false,
          load: (_) async {
            calls++;
            return {};
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Administrator access required.'), findsOneWidget);
    expect(calls, 0);
  });

  testWidgets(
    'desktop displays actual report data, no fabricated conversion, and date filter refreshes',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1440, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final ranges = <DateTimeRange>[];
      await tester.pumpWidget(
        MaterialApp(
          home: AdminDashboardScreen(
            checkAccess: () async => true,
            load: (range) async {
              ranges.add(range);
              return {
                'traffic': {
                  'status': 'connected',
                  'sessions': 142,
                  'totalUsers': 100,
                  'returningVisitors': 22,
                  'trend': [
                    {'label': '20261230', 'sessions': 142, 'totalUsers': 100},
                  ],
                  'channels': [
                    {'label': 'Direct', 'sessions': 142},
                  ],
                },
                'members': {'profiles': 5, 'totalProfiles': 45},
                'plus': {
                  'active': 3,
                  'trialing': 0,
                  'pastDue': 0,
                  'cancelScheduled': 0,
                  'canceled': 0,
                },
              };
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Analytics Dashboard'), findsOneWidget);
      expect(find.text('AskTheVillage.app'), findsOneWidget);
      expect(find.text('142'), findsWidgets);
      expect(find.text('22'), findsOneWidget);
      expect(find.text('—'), findsWidgets);
      expect(find.text('Content, events & questions'), findsOneWidget);
      await tester.tap(find.text('Last 30 days'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Last 7 days').last);
      await tester.pumpAndSettle();
      expect(ranges.length, 2);
      expect(ranges.last.duration.inDays, 6);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'phone displays unavailable status and drawer management links without overflow',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(360, 760));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(
          home: AdminDashboardScreen(
            checkAccess: () async => true,
            load: (_) async => {
              'traffic': {'status': 'not-configured'},
              'members': {},
              'plus': {},
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Google Analytics reporting is not configured'),
        findsOneWidget,
      );
      expect(find.text('—'), findsWidgets);
      await tester.tap(find.byTooltip('Administrator navigation'));
      await tester.pumpAndSettle();
      expect(find.text('Census & daily polls'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
