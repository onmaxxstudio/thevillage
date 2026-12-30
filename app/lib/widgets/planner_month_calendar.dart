import 'package:flutter/material.dart';
import 'planner_art.dart';

DateTime plannerDate(DateTime date) => DateTime(date.year, date.month, date.day);
DateTime plannerAddDays(DateTime date, int days) =>
    DateTime(date.year, date.month, date.day + days);
DateTime plannerMonday(DateTime date) => plannerAddDays(date, 1 - date.weekday);
String plannerDateKey(DateTime date) => '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
String plannerMonthId(DateTime date) => 'month-${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}';

List<DateTime> plannerMonthWeeks(DateTime month) {
  final first = DateTime(month.year, month.month);
  final end = DateTime(month.year, month.month + 1);
  return [
    for (var day = plannerMonday(first); day.isBefore(end); day = plannerAddDays(day, 7))
      day,
  ];
}

List<DateTime?> plannerMonthCells(DateTime month) {
  final first = DateTime(month.year, month.month);
  final count = DateTime(month.year, month.month + 1, 0).day;
  final leading = first.weekday % 7;
  final total = ((leading + count + 6) ~/ 7) * 7;
  return List.generate(total, (i) => i < leading || i >= leading + count
      ? null : DateTime(month.year, month.month, i - leading + 1));
}

class PlannerMonthCalendar extends StatelessWidget {
  const PlannerMonthCalendar({super.key, required this.month,
    required this.selectedDay, required this.daysWithPlans, required this.onSelect});
  final DateTime month, selectedDay;
  final Set<String> daysWithPlans;
  final ValueChanged<DateTime> onSelect;
  static const forest = PlannerPalette.forest;
  static const ink = Color(0xFF172019);

  @override
  Widget build(BuildContext context) {
    final cells = plannerMonthCells(month);
    return Column(children: [
      Row(children: [
        for (final day in const ['SUN','MON','TUE','WED','THU','FRI','SAT'])
          Expanded(child: Center(child: FittedBox(fit: BoxFit.scaleDown,
            child: Text(day, style: const TextStyle(color: forest,
              fontSize: 11, fontWeight: FontWeight.w600))))),
      ]),
      const SizedBox(height: 4),
      for (var row = 0; row < cells.length ~/ 7; row++)
        Row(children: [
          for (var col = 0; col < 7; col++)
            Expanded(child: _day(context, cells[row * 7 + col])),
        ]),
    ]);
  }

  Widget _day(BuildContext context, DateTime? date) {
    if (date == null) return const SizedBox(height: 48);
    final selected = plannerDateKey(date) == plannerDateKey(selectedDay);
    final today = plannerDateKey(date) == plannerDateKey(DateTime.now());
    final planned = daysWithPlans.contains(plannerDateKey(date));
    return Semantics(button: true, selected: selected,
      label: '${MaterialLocalizations.of(context).formatFullDate(date)}${planned ? ", has plans" : ""}',
      child: Material(color: Colors.transparent,
        child: InkWell(
          key: ValueKey('planner-date-${plannerDateKey(date)}'),
          borderRadius: BorderRadius.circular(10), onTap: () => onSelect(date),
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            margin: const EdgeInsets.all(1),
            decoration: BoxDecoration(
              color: selected ? forest : Colors.transparent,
              borderRadius: BorderRadius.circular(10),
              border: today && !selected ? Border.all(color: forest) : null),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Text('${date.day}', style: TextStyle(color: selected ? Colors.white : ink,
                fontSize: 16, fontWeight: selected ? FontWeight.w700 : FontWeight.w500)),
              const SizedBox(height: 3),
              Container(width: 5, height: 5, decoration: BoxDecoration(
                shape: BoxShape.circle, color: planned
                    ? (selected ? Colors.white : forest) : Colors.transparent)),
            ]),
          ),
        ),
      ),
    );
  }
}
