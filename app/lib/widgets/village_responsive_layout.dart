import 'package:flutter/material.dart';

/// Records the real web viewport before individual screens apply phone scaling.
/// The app-wide Navigator always receives the full available width.
class VillageResponsiveLayout extends StatelessWidget {
  const VillageResponsiveLayout({
    super.key,
    required this.child,
    required this.isPhone,
  });

  final Widget child;
  final bool isPhone;

  static bool isNonPhoneWeb(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_VillageViewport>()?.isPhone == false;

  static bool isWide(BuildContext context) {
    final viewport = context.dependOnInheritedWidgetOfExactType<_VillageViewport>();
    return viewport != null && !viewport.isPhone && viewport.width >= 700;
  }

  static bool isDesktop(BuildContext context) {
    final viewport = context.dependOnInheritedWidgetOfExactType<_VillageViewport>();
    return viewport != null && !viewport.isPhone && viewport.width >= 1100;
  }

  static int homeColumns(BuildContext context, double width) {
    if (isWide(context)) {
      if (width >= 1000) return 4;
      if (width >= 664) return 3;
    }
    return width < 320 ? 1 : 2;
  }

  static int communityColumns(BuildContext context, double width) {
    if (isWide(context) && width >= 664) {
      return isDesktop(context) && width >= 850 ? 4 : 3;
    }
    return width >= 850 ? 4 : 2;
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => _VillageViewport(
      isPhone: isPhone,
      width: constraints.maxWidth,
      child: child,
    ),
  );
}

class _VillageViewport extends InheritedWidget {
  const _VillageViewport({
    required super.child,
    required this.isPhone,
    required this.width,
  });

  final bool isPhone;
  final double width;

  @override
  bool updateShouldNotify(_VillageViewport oldWidget) =>
      isPhone != oldWidget.isPhone || width != oldWidget.width;
}

/// Scrollable persistent desktop navigation; uses existing tab callbacks.
class VillageDesktopNavigation extends StatelessWidget {
  const VillageDesktopNavigation({
    super.key,
    required this.selectedIndex,
    required this.onSelect,
    required this.onOpenMenu,
  });

  final int selectedIndex;
  final ValueChanged<int> onSelect;
  final VoidCallback onOpenMenu;

  @override
  Widget build(BuildContext context) {
    const sage = Color(0xFF355C3B);
    const ink = Color(0xFF172019);
    const destinations = [
      (Icons.home_outlined, 'Home'),
      (Icons.people_outline_rounded, 'My Circle'),
      (Icons.add_circle_outline_rounded, 'Ask'),
      (Icons.forum_outlined, 'The Village'),
      (Icons.diversity_3_outlined, 'Community Hub'),
    ];
    return SizedBox(
      width: 208,
      child: DecoratedBox(
        decoration: const BoxDecoration(
          color: Color(0xFFFFFAF1),
          border: Border(right: BorderSide(color: Color(0xFFE3D8C9))),
        ),
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(12, 24, 12, 16),
            children: [
              for (var index = 0; index < destinations.length; index++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 5),
                  child: ListTile(
                    key: ValueKey('desktop-tab-$index'),
                    selected: selectedIndex == index,
                    selectedColor: sage,
                    selectedTileColor: const Color(0xFFE5EBDD),
                    iconColor: sage,
                    textColor: ink,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    leading: Icon(destinations[index].$1),
                    title: Text(destinations[index].$2),
                    onTap: () => onSelect(index),
                  ),
                ),
              const Divider(height: 26),
              ListTile(
                leading: const Icon(Icons.menu_rounded, color: sage),
                title: const Text('More', style: TextStyle(color: ink)),
                onTap: onOpenMenu,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
