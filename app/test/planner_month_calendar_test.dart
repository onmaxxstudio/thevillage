import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ask_the_village/widgets/planner_month_calendar.dart';

void main() {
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
}
