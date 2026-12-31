import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:ask_the_village/widgets/planner_art.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ask_the_village/widgets/planner_month_calendar.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('watercolor artwork is bundled as WebP', () async {
    final bytes = await rootBundle.load(PlannerArt.asset);
    expect(bytes.lengthInBytes, greaterThan(10000));
    expect(String.fromCharCodes(bytes.buffer.asUint8List(bytes.offsetInBytes + 8, 4)), 'WEBP');
  });

  for (final width in [320.0, 390.0, 768.0, 1280.0]) {
    testWidgets('watercolor shortcut cards fit and remain actionable at $width', (tester) async {
      tester.view.physicalSize = Size(width, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      var taps = 0;
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: Center(
        child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 620),
          child: Row(children: [
            Expanded(child: PlannerShortcutCard(
              illustration: PlannerIllustration.groceries,
              title: 'Meals & groceries', tint: PlannerPalette.peach,
              onTap: () => taps++)),
            const SizedBox(width: 8),
            Expanded(child: PlannerShortcutCard(
              illustration: PlannerIllustration.calendar,
              title: 'Tasks & appointments', tint: PlannerPalette.sage,
              onTap: () => taps++)),
          ]),
        ),
      ))));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Meals & groceries'));
      expect(taps, 1);
      expect(tester.takeException(), isNull);
    });
  }

  test('month calendar handles Sunday start and leap years', () {
    final feb = plannerMonthCells(DateTime(2026, 2));
    expect(feb.length, 28);
    expect(feb.first, DateTime(2026, 2, 1));
    expect(feb.last, DateTime(2026, 2, 28));
    final leap = plannerMonthCells(DateTime(2028, 2));
    expect(leap.whereType<DateTime>().length, 29);
    expect(leap.whereType<DateTime>().last, DateTime(2028, 2, 29));
  });

  test('month reads all intersecting Monday weeks across years', () {
    expect(plannerMonthWeeks(DateTime(2027, 1)), [
      DateTime(2026, 12, 28), DateTime(2027, 1, 4), DateTime(2027, 1, 11),
      DateTime(2027, 1, 18), DateTime(2027, 1, 25),
    ]);
    expect(plannerMonthId(DateTime(2027, 1)), 'month-2027-01');
    expect(plannerDateKey(DateTime(2027, 1, 2)), '2027-01-02');
    expect(plannerAddDays(DateTime(2026, 3, 8), 1), DateTime(2026, 3, 9));
  });

  for (final width in [320.0, 390.0, 768.0, 1280.0]) {
    testWidgets('calendar fits and selects dates at width $width', (tester) async {
      tester.view.physicalSize = Size(width, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      DateTime? selected;
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: Center(
        child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 620),
          child: PlannerMonthCalendar(month: DateTime(2026, 12),
            selectedDay: DateTime(2026, 12, 29),
            daysWithPlans: const {'2026-12-31'}, onSelect: (day) => selected = day)),
      ))));
      expect(tester.takeException(), isNull);
      await tester.tap(find.byKey(const ValueKey('planner-date-2026-12-31')));
      expect(selected, DateTime(2026, 12, 31));
      expect(tester.takeException(), isNull);
    });
  }

  for (final width in [320.0, 390.0, 768.0, 1280.0]) {
    testWidgets('planner tabs have equal size and switch selection at $width', (tester) async {
      tester.view.physicalSize = Size(width, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      var selected = PlannerOverviewMode.week;
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: Center(
        child: Padding(padding: const EdgeInsets.symmetric(horizontal: 18),
          child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 620),
            child: StatefulBuilder(builder: (context, setState) => PlannerModeTabs(
              selected: selected, onChanged: (mode) => setState(() => selected = mode))),
          ),
        ),
      ))));
      await tester.pumpAndSettle();
      final week = find.byKey(const ValueKey('planner-mode-week'));
      final month = find.byKey(const ValueKey('planner-mode-month'));
      final review = find.byKey(const ValueKey('planner-mode-review'));
      expect(tester.getSize(week).width, closeTo(tester.getSize(month).width, .01));
      expect(tester.getSize(week).width, closeTo(tester.getSize(review).width, .01));
      expect(tester.getSize(week).height, closeTo(tester.getSize(review).height, .01));
      await tester.tap(review);
      await tester.pumpAndSettle();
      expect(selected, PlannerOverviewMode.review);
      expect(tester.widget<Material>(review).color, PlannerPalette.forest);
      await tester.tap(month);
      await tester.pumpAndSettle();
      expect(selected, PlannerOverviewMode.month);
      await tester.tap(week);
      await tester.pumpAndSettle();
      expect(selected, PlannerOverviewMode.week);
      expect(tester.takeException(), isNull);
    });

    testWidgets('task summary expands, checks items and collapses at $width', (tester) async {
      tester.view.physicalSize = Size(width, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      var completed = false;
      var addTaps = 0;
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: Center(
        child: Padding(padding: const EdgeInsets.all(33),
          child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 590),
            child: StatefulBuilder(builder: (context, setState) => PlannerTaskSummary(
              title: 'Your week', titleStyle: const TextStyle(fontSize: 17),
              done: completed ? 1 : 0, total: 2, onAdd: () => addTaps++,
              taskRows: [
                CheckboxListTile(title: const Text('First task'),
                  value: completed, onChanged: (value) => setState(() => completed = value!)),
                CheckboxListTile(title: const Text('Second task'),
                  value: false, onChanged: (_) {}),
              ],
            )),
          ),
        ),
      ))));
      await tester.pumpAndSettle();
      final disclosure = find.byKey(const ValueKey('planner-task-disclosure'));
      expect(find.text('2 tasks planned · 0 completed'), findsOneWidget);
      expect(find.text('First task'), findsNothing);
      await tester.tap(disclosure);
      await tester.pumpAndSettle();
      expect(find.text('First task'), findsOneWidget);
      expect(find.text('Second task'), findsOneWidget);
      await tester.tap(find.text('First task'));
      await tester.pumpAndSettle();
      expect(find.text('2 tasks planned · 1 completed'), findsOneWidget);
      await tester.tap(disclosure);
      await tester.pumpAndSettle();
      expect(find.text('First task'), findsNothing);
      await tester.tap(find.text('Add task'));
      expect(addTaps, 1);
      expect(tester.takeException(), isNull);
    });
  }
}
