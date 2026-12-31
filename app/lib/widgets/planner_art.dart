import 'package:flutter/material.dart';

/// The approved monthly-reset mockup's exact pastel family.
class PlannerPalette {
  static const cream = Color(0xFFFFFAF1);
  static const forest = Color(0xFF234629);
  static const oliveLine = Color(0xFFB7A780);
  static const tab = Color(0xFFF6EADB);
  static const intention = Color(0xFFE4E9DC);
  static const peach = Color(0xFFF3E6CD);
  static const sage = Color(0xFFE1E5D3);
  static const lavender = Color(0xFFDCE3CE);
  static const blue = Color(0xFFE8EBDD);
  static const review = Color(0xFF193A25);
  static const gold = Color(0xFFB78943);
}

enum PlannerIllustration {
  groceries, calendar, circle, reflection, review, sprig, tea, botanical,
}

/// Draw one cell of the small, transparent watercolor artwork sheet.
/// The shared image is decoded once and reused by every illustration.
class PlannerArt extends StatelessWidget {
  const PlannerArt(this.illustration, {super.key, this.size = 58});
  final PlannerIllustration illustration;
  final double size;
  static const asset = 'assets/images/planner-watercolor.webp';

  @override
  Widget build(BuildContext context) {
    final index = illustration.index;
    final sheetSize = size * 3;
    return SizedBox(width: size, height: size,
      child: ClipRect(child: OverflowBox(
        alignment: Alignment.topLeft,
        minWidth: sheetSize, maxWidth: sheetSize,
        minHeight: sheetSize, maxHeight: sheetSize,
        child: Transform.translate(
          offset: Offset(-(index % 3) * size, -(index ~/ 3) * size),
          child: Image.asset(asset, width: sheetSize, height: sheetSize,
            fit: BoxFit.fill, excludeFromSemantics: true,
            filterQuality: FilterQuality.medium),
        ),
      )),
    );
  }
}

class PlannerShortcutCard extends StatelessWidget {
  const PlannerShortcutCard({super.key, required this.illustration,
    required this.title, required this.tint, required this.onTap, this.detail = ''});
  final PlannerIllustration illustration;
  final String title, detail;
  final Color tint;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: tint, borderRadius: BorderRadius.circular(16),
    child: InkWell(onTap: onTap, borderRadius: BorderRadius.circular(16),
      child: Padding(padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 8),
        child: LayoutBuilder(builder: (context, constraints) {
          final compact = constraints.maxWidth < 170;
          return ConstrainedBox(constraints: BoxConstraints(minHeight: compact ? 55 : 62),
            child: Row(children: [
            PlannerArt(illustration, size: compact ? 43 : 62),
            const SizedBox(width: 7),
            Expanded(child: Column(mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: TextStyle(fontFamily: 'VillagePlusDisplay',
                  fontSize: compact ? 15 : 17,
                  color: tint == PlannerPalette.review ? PlannerPalette.cream : const Color(0xFF172019),
                  fontWeight: FontWeight.w700, height: 1.12)),
                if (detail.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(detail, style: TextStyle(fontSize: 12,
                    color: tint == PlannerPalette.review ? const Color(0xFFF5E5C6) : const Color(0xFF4F594B))),
                ],
              ])),
            const SizedBox(width: 3),
            Icon(Icons.chevron_right, color: tint == PlannerPalette.review ? PlannerPalette.gold : PlannerPalette.forest, size: 22),
          ]));
        }),
      ),
    ),
  );
}

enum PlannerOverviewMode { week, month, review }

/// The three planner views share the same equal-width navigation.
class PlannerModeTabs extends StatelessWidget {
  const PlannerModeTabs({super.key, required this.selected, required this.onChanged});
  final PlannerOverviewMode selected;
  final ValueChanged<PlannerOverviewMode> onChanged;

  static const _labels = {
    PlannerOverviewMode.week: 'Week',
    PlannerOverviewMode.month: 'Month',
    PlannerOverviewMode.review: 'Monthly Review',
  };

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(3),
    decoration: BoxDecoration(color: PlannerPalette.tab,
      border: Border.all(color: PlannerPalette.gold), borderRadius: BorderRadius.circular(30)),
    child: IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final mode in PlannerOverviewMode.values)
          Expanded(child: Semantics(selected: mode == selected, child: Material(
            key: ValueKey('planner-mode-${mode.name}'),
            color: mode == selected ? PlannerPalette.forest : Colors.transparent,
            borderRadius: BorderRadius.circular(26),
            child: InkWell(onTap: () => onChanged(mode),
              borderRadius: BorderRadius.circular(26),
              child: Padding(padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 12),
                child: Center(child: Text(_labels[mode]!, textAlign: TextAlign.center,
                  style: TextStyle(color: mode == selected ? Colors.white : PlannerPalette.forest,
                    fontWeight: FontWeight.w600))))),
          ))),
      ],
    )),
  );
}

/// Keeps the task count and its corresponding checklist in the same card.
class PlannerTaskSummary extends StatefulWidget {
  const PlannerTaskSummary({super.key, required this.title, required this.titleStyle,
    required this.done, required this.total, required this.taskRows, required this.onAdd});
  final String title;
  final TextStyle titleStyle;
  final int done, total;
  final List<Widget> taskRows;
  final VoidCallback onAdd;

  @override
  State<PlannerTaskSummary> createState() => _PlannerTaskSummaryState();
}

class _PlannerTaskSummaryState extends State<PlannerTaskSummary> {
  bool _expanded = false;
  static const _sage = PlannerPalette.forest;
  static const _ink = Color(0xFF172019);

  @override
  Widget build(BuildContext context) {
    final disclosure = Material(type: MaterialType.transparency,
      child: Tooltip(message: _expanded ? 'Hide planned tasks' : 'Show planned tasks',
        child: InkWell(
          key: const ValueKey('planner-task-disclosure'),
          onTap: () => setState(() => _expanded = !_expanded),
          borderRadius: BorderRadius.circular(12),
          child: Row(children: [
            SizedBox(width: 42, height: 42, child: Stack(alignment: Alignment.center, children: [
              CircularProgressIndicator(value: widget.total == 0 ? 0 : widget.done / widget.total,
                strokeWidth: 4, color: PlannerPalette.gold, backgroundColor: const Color(0xFFDCC28C)),
              Icon(widget.total == 0 ? Icons.calendar_today_outlined : Icons.check,
                color: _sage, size: 17),
            ])),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(widget.title, style: widget.titleStyle),
                Text('${widget.total} tasks planned · ${widget.done} completed',
                  style: const TextStyle(fontSize: 12, color: _ink)),
                if (widget.total == 0) const Text('Add your first task to start planning.',
                  style: TextStyle(fontSize: 11, color: _sage)),
              ])),
            Icon(_expanded ? Icons.expand_less : Icons.expand_more, color: _sage, size: 19),
          ]),
        ),
      ),
    );
    final add = OutlinedButton.icon(
      onPressed: widget.onAdd,
      style: OutlinedButton.styleFrom(side: const BorderSide(color: PlannerPalette.gold)),
      icon: const Icon(Icons.add, color: _sage),
      label: const Text('Add task', style: TextStyle(color: _sage)),
    );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      LayoutBuilder(builder: (context, constraints) {
        if (constraints.maxWidth < 250 || MediaQuery.textScalerOf(context).scale(16) > 24) {
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            disclosure,
            Align(alignment: Alignment.centerRight, child: add),
          ]);
        }
        return Row(children: [
          Expanded(child: disclosure), const SizedBox(width: 6), add,
        ]);
      }),
      if (_expanded) ...[
        const Divider(height: 18, color: PlannerPalette.oliveLine),
        if (widget.taskRows.isEmpty)
          const Padding(padding: EdgeInsets.symmetric(vertical: 4),
            child: Text('No tasks planned yet.', style: TextStyle(color: _sage)))
        else ...widget.taskRows,
      ],
    ]);
  }
}
