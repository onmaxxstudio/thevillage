import 'package:flutter/material.dart';

import '../navigation/village_navigation_scope.dart';
import '../services/notification_service.dart';
import 'browser_layout_width.dart';
import 'growth_reference_art.dart';
import 'village_responsive_layout.dart';

/// One Growth Studio-inspired masthead for the six non-Home root tabs.
/// Icon glyphs match Home's visible scale, without shrinking touch targets.
class VillageTabHeader extends StatelessWidget {
  const VillageTabHeader({
    super.key,
    required this.title,
    required this.onMenu,
    this.onNotifications,
    this.trailingBuilder,
    this.showBrand = true,
    this.onBack,
  });

  final String title;
  final bool showBrand;
  final VoidCallback onMenu;
  final VoidCallback? onNotifications;
  final Widget Function(double iconSize)? trailingBuilder;
  final VoidCallback? onBack;
  static const forest = Color(0xFF103A23);
  static const cream = Color(0xFFFFFAF1);

  static double homeIconScale(double width, {
    double? browserWidth,
    required bool nonPhoneWeb,
    required double textScale,
  }) {
    if (nonPhoneWeb || (browserWidth ?? width) >= 600 ||
        textScale > 1.3 || width <= 0) return 1;
    final zoom = browserWidth == null ? 1.0 : browserWidth / width;
    final canvas = (768.0 / zoom).clamp(width, 1100.0);
    return width / canvas;
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final large = media.textScaler.scale(14) > 19;
    return Material(
      color: cream,
      child: SafeArea(
        bottom: false,
        child: LayoutBuilder(builder: (context, constraints) {
          final width = constraints.maxWidth.clamp(0.0, 760.0).toDouble();
          final factor = width / 768;
          final icons = homeIconScale(
            constraints.maxWidth,
            browserWidth: phoneBrowserWidth(),
            nonPhoneWeb: VillageResponsiveLayout.isNonPhoneWeb(context),
            textScale: media.textScaler.scale(1),
          );
          final brandStyle = TextStyle(
            fontFamily: 'VillagePlusDisplay',
            color: forest,
            fontSize: large ? 20 : 26 * factor,
          );
          final titleStyle = TextStyle(
            fontFamily: 'VillagePlusDisplay',
            color: forest,
            fontSize: large ? 29 : showBrand ? 44 * factor : (44 * factor).clamp(24.0, 36.0).toDouble(),
            height: 1.05,
          );
          return Center(
            child: SizedBox(
              width: width,
              child: Padding(
                padding: EdgeInsets.fromLTRB(8, showBrand ? 10 : 3, 8, showBrand ? 8 : 2),
                child: Row(
                  crossAxisAlignment: showBrand ? CrossAxisAlignment.end : CrossAxisAlignment.center,
                  children: [
                    if (onBack != null)
                      SizedBox(
                        width: 48, height: 48,
                        child: IconButton(
                          tooltip: 'Back',
                          onPressed: onBack,
                          padding: EdgeInsets.zero,
                          icon: Icon(Icons.arrow_back_rounded,
                            size: 30 * icons, color: forest),
                        ),
                      )
                    else
                      VillageMenuButton(
                        onPressed: onMenu,
                        iconSize: 30 * icons,
                        color: forest,
                      ),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (showBrand) ...[
                            if (large)
                              Text('Ask the Village', textAlign: TextAlign.center, style: brandStyle)
                            else
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    SizedBox(width: 56 * factor, height: 26 * factor,
                                      child: const FittedBox(child: GrowthLeafSprig())),
                                    SizedBox(width: 12 * factor),
                                    Text('Ask the Village', style: brandStyle),
                                    SizedBox(width: 12 * factor),
                                    SizedBox(width: 56 * factor, height: 26 * factor,
                                      child: const FittedBox(child: GrowthLeafSprig(mirrored: true))),
                                  ],
                                ),
                              ),
                            SizedBox(height: large ? 8 : 12 * factor),
                            ],
                            if (large)
                              Text(title, textAlign: TextAlign.center, style: titleStyle)
                            else
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(title, textAlign: TextAlign.center, style: titleStyle),
                              ),
                          ],
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 48,
                      height: 48,
                      child: trailingBuilder != null
                          ? trailingBuilder!(29 * icons)
                          : ValueListenableBuilder<int>(
                        valueListenable: NotificationService.unreadCount,
                        builder: (context, count, _) => Stack(
                          clipBehavior: Clip.none,
                          children: [
                            Positioned.fill(
                              child: IconButton(
                                tooltip: 'Notifications',
                                onPressed: onNotifications,
                                padding: EdgeInsets.zero,
                                icon: Icon(Icons.notifications_none_rounded, color: forest, size: 29 * icons),
                              ),
                            ),
                            if (count > 0)
                              Positioned(
                                right: 3,
                                top: 0,
                                child: IgnorePointer(
                                  child: Container(
                                    constraints: const BoxConstraints(minWidth: 18),
                                    padding: const EdgeInsets.all(4),
                                    decoration: const BoxDecoration(
                                      color: Color(0xFF355C3B),
                                      shape: BoxShape.circle,
                                    ),
                                    child: Text(
                                      count > 9 ? '9+' : '$count',
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(color: Colors.white, fontSize: 10),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }),
      ),
    );
  }
}

/// Root-tab routes own the common header; pushed detail routes retain their
/// existing back buttons and contextual actions.
class VillageRootTabLayout extends StatelessWidget {
  const VillageRootTabLayout({
    super.key,
    required this.title,
    required this.onMenu,
    this.onNotifications,
    this.trailingBuilder,
    required this.child,
    this.showBrand = true,
  });

  final String title;
  final bool showBrand;
  final VoidCallback onMenu;
  final VoidCallback? onNotifications;
  final Widget Function(double iconSize)? trailingBuilder;
  final Widget child;

  static bool hasHeader(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_VillageRootHeaderScope>() != null;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: VillageTabHeader.cream,
    child: Column(
      children: [
        VillageTabHeader(title: title, onMenu: onMenu, onNotifications: onNotifications,
          trailingBuilder: trailingBuilder, showBrand: showBrand),
        Expanded(
          child: MediaQuery.removePadding(
            context: context,
            removeTop: true,
            child: _VillageRootHeaderScope(child: child),
          ),
        ),
      ],
    ),
  );
}

class _VillageRootHeaderScope extends InheritedWidget {
  const _VillageRootHeaderScope({required super.child});

  @override
  bool updateShouldNotify(_VillageRootHeaderScope oldWidget) => false;
}
