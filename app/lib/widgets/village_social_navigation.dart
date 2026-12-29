import 'package:flutter/material.dart';

/// Keep the original tab IDs stable for existing deep links and onboarding.
const villageSocialDestinations = <(int, IconData, IconData, String)>[
  (0, Icons.home_outlined, Icons.home_rounded, 'Home'),
  (3, Icons.groups_outlined, Icons.groups_rounded, 'The Village'),
  (4, Icons.forum_outlined, Icons.forum_rounded, 'Communities'),
  (5, Icons.eco_outlined, Icons.eco_rounded, 'Growth Studio'),
  (6, Icons.calendar_today_outlined, Icons.calendar_today_rounded, 'Plan My Week'),
  (1, Icons.person_outline_rounded, Icons.person_rounded, 'My Circle'),
];

class VillageSocialNavigation extends StatelessWidget {
  const VillageSocialNavigation({super.key, required this.selectedIndex, required this.onSelect});
  final int selectedIndex;
  final ValueChanged<int> onSelect;

  static const _green = Color(0xFF23482D);
  static const _mutedSage = Color(0xFF717C6C);
  static const _cream = Color(0xFFFFFAF1);
  static const _barHeight = 54.0;

  @override
  Widget build(BuildContext context) {
    final activeIndex = selectedIndex == 2 ? 3 : selectedIndex;
    final active = villageSocialDestinations.firstWhere(
      (destination) => destination.$1 == activeIndex,
      orElse: () => villageSocialDestinations.first,
    );
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 200);
    return Material(
      color: _cream,
      child: DecoratedBox(
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: Color(0xFFE3D8C9))),
        ),
        child: SafeArea(
          top: false,
          child: Center(
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 600),
              child: LayoutBuilder(builder: (context, constraints) {
                final width = constraints.maxWidth;
                final compact = width < 350;
                final labelStyle = TextStyle(
                  color: Colors.white,
                  fontSize: compact ? 11 : 12,
                  fontWeight: FontWeight.w600,
                  height: 1.1,
                );
                final painter = TextPainter(
                  text: TextSpan(text: active.$4, style: labelStyle),
                  textDirection: Directionality.of(context),
                  textScaler: MediaQuery.textScalerOf(context),
                  maxLines: 1,
                )..layout();
                // Preserve at least 44 logical pixels per inactive tab when
                // possible, and fit the selected label into the remaining width.
                final maxActiveWidth = (width - 5 * 44).clamp(width / 6, width).toDouble();
                final activeWidth = (painter.width + (compact ? 36 : 48))
                    .clamp(width / 6, maxActiveWidth).toDouble();
                painter.dispose();
                final inactiveWidth = (width - activeWidth) / 5;
                return Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (final destination in villageSocialDestinations)
                      _tab(
                        destination: destination,
                        selected: destination.$1 == active.$1,
                        width: destination.$1 == active.$1 ? activeWidth : inactiveWidth,
                        duration: duration,
                        labelStyle: labelStyle,
                        compact: compact,
                      ),
                  ],
                );
              }),
            ),
          ),
        ),
      ),
    );
  }

  Widget _tab({
    required (int, IconData, IconData, String) destination,
    required bool selected,
    required double width,
    required Duration duration,
    required TextStyle labelStyle,
    required bool compact,
  }) {
    void select() => onSelect(destination.$1);
    return AnimatedContainer(
      width: width,
      height: _barHeight,
      duration: duration,
      curve: Curves.easeOutCubic,
      child: Semantics(
        button: true,
        selected: selected,
        label: destination.$4,
        onTap: select,
        excludeSemantics: true,
        child: Tooltip(
          message: destination.$4,
          excludeFromSemantics: true,
          child: InkWell(
            key: ValueKey('social-tab-${destination.$1}'),
            onTap: select,
            borderRadius: BorderRadius.circular(28),
            child: Center(
              child: AnimatedContainer(
                key: ValueKey('social-pill-${destination.$1}'),
                duration: duration,
                decoration: BoxDecoration(
                  color: selected ? _green : Colors.transparent,
                  borderRadius: BorderRadius.circular(24),
                ),
                margin: const EdgeInsets.symmetric(horizontal: 2),
                height: 40,
                width: double.infinity,
                padding: EdgeInsets.symmetric(horizontal: compact ? 3 : 6),
                child: LayoutBuilder(builder: (context, constraints) {
                  final showLabel = selected && constraints.maxWidth >= 52;
                  final icon = Icon(
                    selected ? destination.$3 : destination.$2,
                    color: selected ? Colors.white : _mutedSage,
                    size: compact ? 20 : 22,
                  );
                  return Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      icon,
                      if (showLabel) ...[
                        const SizedBox(width: 4),
                        Expanded(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              destination.$4,
                              style: labelStyle,
                              maxLines: 1,
                              softWrap: false,
                            ),
                          ),
                        ),
                      ],
                    ],
                  );
                }),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
