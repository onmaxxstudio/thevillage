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

  @override
  Widget build(BuildContext context) {
    const green = Color(0xFF174B28);
    const ink = Color(0xFF172019);
    final largeText = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    return Material(
      color: const Color(0xFFFFFAF1),
      child: DecoratedBox(
        decoration: const BoxDecoration(border: Border(top: BorderSide(color: Color(0xFFE3D8C9)))),
        child: SafeArea(
          top: false,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final destination in villageSocialDestinations)
                Expanded(
                  child: Semantics(
                    button: true,
                    selected: selectedIndex == destination.$1 || (selectedIndex == 2 && destination.$1 == 3),
                    label: destination.$4,
                    excludeSemantics: true,
                    child: InkWell(
                      key: ValueKey('social-tab-${destination.$1}'),
                      onTap: () => onSelect(destination.$1),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(2, 8, 2, 4),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              selectedIndex == destination.$1 || (selectedIndex == 2 && destination.$1 == 3) ? destination.$3 : destination.$2,
                              color: selectedIndex == destination.$1 || (selectedIndex == 2 && destination.$1 == 3) ? green : ink,
                              size: 26,
                            ),
                            const SizedBox(height: 3),
                            if (largeText)
                              Text(destination.$4, textAlign: TextAlign.center, style: const TextStyle(fontSize: 11, height: 1.12))
                            else
                              SizedBox(
                                height: 25,
                                child: Align(
                                  alignment: Alignment.topCenter,
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(
                                      destination.$1 == 5 ? 'Growth\nStudio' : destination.$1 == 6 && MediaQuery.sizeOf(context).width < 385 ? 'Plan My\nWeek' : destination.$4,
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        fontSize: 11,
                                        height: 1.1,
                                        fontWeight: selectedIndex == destination.$1 || (selectedIndex == 2 && destination.$1 == 3) ? FontWeight.w700 : FontWeight.w500,
                                        color: selectedIndex == destination.$1 || (selectedIndex == 2 && destination.$1 == 3) ? green : ink,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            const SizedBox(height: 2),
                            Container(
                              height: 3,
                              width: double.infinity,
                              margin: const EdgeInsets.symmetric(horizontal: 3),
                              decoration: BoxDecoration(
                                color: selectedIndex == destination.$1 || (selectedIndex == 2 && destination.$1 == 3) ? green : Colors.transparent,
                                borderRadius: BorderRadius.circular(3),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
