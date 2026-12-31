import 'package:flutter/material.dart';

import 'browser_layout_width.dart';
import 'home_typography.dart';
import 'village_responsive_layout.dart';

/// Keeps the phone overview in the horizontal arrangement used on tablets.
/// Only this dashboard is scaled; routes opened from it use normal device size.
class HomeOverviewLayout extends StatelessWidget {
  const HomeOverviewLayout({
    super.key,
    required this.header,
    required this.sections,
    this.distributeSections = true,
    this.textScaleMultiplier = 1,
    this.expandWide = false,
  });

  final Widget header;
  final List<Widget> sections;
  final bool distributeSections;
  final double textScaleMultiplier;
  final bool expandWide;

  /// The actual display scale of the fitted overview canvas. Unfitted
  /// layouts and standalone widgets use ordinary logical pixels.
  static double canvasScaleOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_HomeOverviewScale>()?.scale ?? 1;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, viewport) {
        final media = MediaQuery.of(context);
        final browserWidth = phoneBrowserWidth();
        final nonPhoneWeb = VillageResponsiveLayout.isNonPhoneWeb(context);
        final compactOverview = !nonPhoneWeb &&
            (browserWidth ?? viewport.maxWidth) < 600 &&
            media.textScaler.scale(1) <= 1.3;
        final typography = HomeOverviewTypography.of(
          context, viewportWidth: viewport.maxWidth, expandWide: expandWide,
        );
        final width = typography.canvasWidth;
        final scale = typography.scale;
        final content = MediaQuery(
          data: media.copyWith(
            size: Size(width, media.size.height / scale),
            textScaler: TextScaler.linear(media.textScaler.scale(1) * HomeOverviewTypography.textMultiplier * textScaleMultiplier),
          ),
          child: SizedBox(
            width: width,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: viewport.maxHeight / scale,
              ),
              child: Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Column(
                  mainAxisAlignment: distributeSections
                      ? MainAxisAlignment.spaceBetween
                      : MainAxisAlignment.start,
                  children: [
                    header,
                    for (final section in sections)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(18, 10, 18, 0),
                        child: section,
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
        final fitted = SizedBox(
          width: viewport.maxWidth,
          child: FittedBox(
            fit: BoxFit.fitWidth,
            alignment: Alignment.topCenter,
            child: _HomeOverviewScale(scale: scale, child: content),
          ),
        );
        return SingleChildScrollView(
          key: const PageStorageKey('home-overview-scroll'),
          child: Align(
            alignment: Alignment.topCenter,
            child: compactOverview ? fitted : content,
          ),
        );
      },
    );
  }
}


class _HomeOverviewScale extends InheritedWidget {
  const _HomeOverviewScale({required this.scale, required super.child});
  final double scale;

  @override
  bool updateShouldNotify(covariant _HomeOverviewScale oldWidget) =>
      scale != oldWidget.scale;
}

/// Home uses a 768-wide mobile canvas with a 1.22 text multiplier.
/// Normalize the other root tabs' visible typography against that reference
/// without fitting or resizing their layouts, controls, or navigation.
class HomeTabTypography extends StatelessWidget {
  const HomeTabTypography({super.key, required this.tabIndex, required this.child});

  final int tabIndex;
  final Widget child;

  static bool isApplied(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_HomeTabTypographyScope>() != null;

  /// The lower bound keeps the smallest compact text readable rather than
  /// literally shrinking the entire feed to Home's tiny caption sizes.
  static double referenceFactor(double viewportWidth, {double? browserWidth}) {
    final zoom = browserWidth == null ? 1.0 : browserWidth / viewportWidth;
    final canvas = (768.0 / zoom).clamp(viewportWidth, 1100.0);
    return (1.22 * viewportWidth / canvas).clamp(.68, 1.0).toDouble();
  }

  static double tabFactor(int tabIndex, double reference) => switch (tabIndex) {
    // Circle uses HomeOverviewLayout with its own 1.45 text multiplier.
    1 => 1 / 1.45,
    // Village has no canvas transform; match Home's visible type directly.
    3 => reference,
    // Community and planner already use .75 and .85 fitted viewports.
    4 => (reference / .75).clamp(0.0, 1.0).toDouble(),
    // Growth already uses a 768 canvas; modestly reduce oversized type.
    5 => .92,
    6 => (reference / .85).clamp(0.0, 1.0).toDouble(),
    _ => 1.0,
  };

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final width = media.size.width;
    final browserWidth = phoneBrowserWidth();
    if (VillageResponsiveLayout.isNonPhoneWeb(context) ||
        (browserWidth ?? width) >= 600 ||
        width >= 600 ||
        media.textScaler.scale(1) > 1.3 ||
        width <= 0 ||
        tabIndex == 0 ||
        tabIndex == 2) {
      return child;
    }
    final factor = tabFactor(tabIndex, referenceFactor(width, browserWidth: browserWidth));
    return _HomeTabTypographyScope(
      child: MediaQuery(
        data: media.copyWith(
          textScaler: TextScaler.linear(media.textScaler.scale(1) * factor),
        ),
        child: child,
      ),
    );
  }
}

class _HomeTabTypographyScope extends InheritedWidget {
  const _HomeTabTypographyScope({required super.child});

  @override
  bool updateShouldNotify(_HomeTabTypographyScope oldWidget) => false;
}
