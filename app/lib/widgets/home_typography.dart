import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'browser_layout_width.dart';
import 'village_responsive_layout.dart';

/// Shared Home typography geometry. Keep native overview text at the same
/// visible size as the fitted Home canvas, while retaining system text scaling.
class HomeOverviewTypography {
  const HomeOverviewTypography({required this.canvasWidth, required this.scale});
  final double canvasWidth;
  final double scale;
  static const double textMultiplier = 1.22;
  double get visibleFactor => scale * textMultiplier;

  factory HomeOverviewTypography.of(BuildContext context, {double? viewportWidth, bool expandWide = true}) {
    final media = MediaQuery.of(context);
    final width = viewportWidth ?? media.size.width;
    final browserWidth = phoneBrowserWidth();
    final nonPhoneWeb = VillageResponsiveLayout.isNonPhoneWeb(context);
    final compact = !nonPhoneWeb && (browserWidth ?? width) < 600 &&
        media.textScaler.scale(1) <= 1.3 && width > 0;
    final zoom = browserWidth == null || width <= 0 ? 1.0 : browserWidth / width;
    final canvas = compact
        ? (768.0 / zoom).clamp(width, 1100.0).toDouble()
        : width.clamp(0.0, expandWide && nonPhoneWeb ? 1440.0 : 1100.0).toDouble();
    return HomeOverviewTypography(canvasWidth: canvas, scale: compact ? width / canvas : 1.0);
  }

  static TextStyle header(BuildContext context, {bool native = false, bool? tablet, Color color = const Color(0xFF073C24)}) {
    final size = (tablet ?? (MediaQuery.sizeOf(context).width >= 700)) ? 42.0 : 31.0;
    return GoogleFonts.playfairDisplay(
      color: color,
      fontSize: size * (native ? HomeOverviewTypography.of(context).visibleFactor : 1.0),
      height: 1,
      fontWeight: FontWeight.w600,
    );
  }
}

// Shared sizing keeps the overview cards in step with Growth Studio.
class HomeCardTypography {
  static const double titleSize = 19;
  static const double subtitleSize = 13;
  static const FontWeight titleWeight = FontWeight.w700;
  static const FontWeight subtitleWeight = FontWeight.w400;

  HomeCardTypography(BuildContext context, double width) {
    final scale = (width / 300).clamp(.78, 1.0);
    final base = GoogleFonts.playfairDisplay(
      color: const Color(0xFF172019),
      height: 1.05,
      fontWeight: titleWeight,
    );
    final maxWidth = width - (26 * scale) - (24 * scale) - (13 * scale * 2);
    var size = titleSize * scale;
    final painter = TextPainter(
      text: TextSpan(text: 'Community Hub', style: base.copyWith(fontSize: size)),
      maxLines: 1,
      textDirection: Directionality.of(context),
    )..layout();
    while (painter.width > maxWidth && size > 10 * scale) {
      size -= .25 * scale;
      painter.text = TextSpan(
        text: 'Community Hub', style: base.copyWith(fontSize: size),
      );
      painter.layout();
    }
    title = base.copyWith(fontSize: size);
    subtitle = GoogleFonts.inter(
      color: const Color(0xFF172019),
      fontSize: subtitleSize * scale,
      height: 1.18,
    );
    painter.dispose();
  }

  HomeCardTypography._(TextStyle titleStyle, TextStyle subtitleStyle) {
    title = titleStyle;
    subtitle = subtitleStyle;
  }

  /// Match Home's rendered dashboard card type without scaling the native
  /// Circle layout (or its controls). The reference is Home's two-card row.
  factory HomeCardTypography.forNativeOverview(BuildContext context) {
    final metrics = HomeOverviewTypography.of(context);
    final available = metrics.canvasWidth - 36;
    final featureWidth = available < 320 ? available : (available - 12) / 2;
    final reference = HomeCardTypography(context, featureWidth);
    return HomeCardTypography._(
      reference.title.copyWith(fontSize: reference.title.fontSize! * metrics.visibleFactor),
      reference.subtitle.copyWith(fontSize: reference.subtitle.fontSize! * metrics.visibleFactor),
    );
  }

  factory HomeCardTypography.forEvents(BuildContext context) {
    final base = HomeCardTypography.forNativeOverview(context);
    return HomeCardTypography._(
      base.title.copyWith(fontSize: base.title.fontSize! * 1.18),
      base.subtitle.copyWith(fontSize: base.subtitle.fontSize! * 1.18),
    );
  }

  factory HomeCardTypography.forEvents(BuildContext context) {
    final base = HomeCardTypography.forNativeOverview(context);
    return HomeCardTypography._(
      base.title.copyWith(fontSize: base.title.fontSize! * 1.18),
      base.subtitle.copyWith(fontSize: base.subtitle.fontSize! * 1.18),
    );
  }

  late final TextStyle title;
  late final TextStyle subtitle;
}


/// The bottom carousel is part of Home, so use the same nominal card
/// hierarchy rather than giving its slides an independent display scale.
/// Keep the slide's own font families, colors, line heights and geometry.
class HomeCarouselTypography {
  static const double titleSize = HomeCardTypography.titleSize;
  static const double bodySize = HomeCardTypography.subtitleSize;
  static const double actionSize = HomeCardTypography.subtitleSize;
  static const double captionSize = 12;
  static const FontWeight titleWeight = HomeCardTypography.titleWeight;
  static const FontWeight bodyWeight = HomeCardTypography.subtitleWeight;
  static const FontWeight actionWeight = HomeCardTypography.titleWeight;
}
