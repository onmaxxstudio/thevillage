import 'dart:async';
import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import '../services/founding_village_promotion.dart';
import '../services/daily_village_question_service.dart';
import 'home_typography.dart';
import 'home_overview_layout.dart';
import 'village_plus_photo.dart';

/// Keeps the campaign UI current without changing subscription claims.
class FoundingVillageStatus extends StatefulWidget {
  const FoundingVillageStatus({super.key, required this.builder});
  final Widget Function(BuildContext, DateTime?) builder;

  @override
  State<FoundingVillageStatus> createState() => _FoundingVillageStatusState();
}

class _FoundingVillageStatusState extends State<FoundingVillageStatus>
    with WidgetsBindingObserver {
  DateTime? _end;
  Timer? _timer;
  bool _refreshing = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (Firebase.apps.isNotEmpty) {
      _refresh();
      _timer = Timer.periodic(const Duration(seconds: 30), (_) => _refresh());
    }
  }

  Future<void> _refresh() async {
    if (_refreshing) return;
    _refreshing = true;
    final end = await activeFoundingVillageEnd();
    _refreshing = false;
    if (mounted && end != _end) setState(() => _end = end);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(
    context, _end != null && DateTime.now().isBefore(_end!) ? _end : null,
  );
}

String foundingVillageThrough(BuildContext context, DateTime end) {
  final lastDay = DailyVillageQuestionService.easternCalendar(
    end.subtract(const Duration(milliseconds: 1)),
  );
  return MaterialLocalizations.of(context).formatFullDate(lastDay);
}

/// The Calm Retreat: real photography, forest-green typography panel, and a compact
/// responsive layout. Keep a single banner in the homepage carousel.
class FoundingVillageBanner extends StatelessWidget {
  const FoundingVillageBanner({
    super.key,
    required this.end,
    this.onExplore,
    this.reserveCarouselDots = false,
  });
  final DateTime end;
  final VoidCallback? onExplore;
  final bool reserveCarouselDots;

  @override
  Widget build(BuildContext context) {
    const green = Color(0xFF073C24);
    const cream = Color(0xFFF8F4E6);
    const line = Color(0xFFC2A66B);
    return LayoutBuilder(builder: (context, bounds) {
      final scale = MediaQuery.textScalerOf(context).scale(1);
      final wide = bounds.maxWidth >= 680 && scale <= 1.5;
      final showPhoto = wide || (bounds.maxWidth >= 300 && scale <= 1.3);
      final fitted = reserveCarouselDots && bounds.hasBoundedHeight;
      final canvasScale = HomeOverviewLayout.canvasScaleOf(context);
      final unit = 1.0 / canvasScale;
      final visibleWidth = bounds.maxWidth * canvasScale;
      // Reserve the same image proportion as the Question slide when
      // sharing its compact height. Keep the full-size standalone offer.
      final photoWidth = fitted
          ? (showPhoto
              ? (visibleWidth < 800 ? bounds.maxWidth * .24 : 215.0)
              : 0.0)
          : (showPhoto ? bounds.maxWidth * (wide ? .38 : .25) : 0.0);
      Widget bannerText(String text, TextStyle original, TextStyle home) {
        if (fitted) return Text(text, style: original.merge(home));
        if (!reserveCarouselDots) return Text(text, style: original);
        return Stack(
          children: [
            ExcludeSemantics(
              child: Opacity(
                opacity: 0,
                child: RichText(
                  text: TextSpan(
                    text: text,
                    style: DefaultTextStyle.of(context).style.merge(original),
                  ),
                  textScaler: MediaQuery.textScalerOf(context),
                ),
              ),
            ),
            Text(text, style: original.merge(home)),
          ],
        );
      }
      final exploreLabel = Text(
        'Explore Village Plus',
        style: reserveCarouselDots
            ? const TextStyle(
                fontSize: HomeCarouselTypography.actionSize,
                fontWeight: HomeCarouselTypography.actionWeight,
              )
            : null,
      );
      final explore = onExplore == null
          ? null
          : FilledButton(
              onPressed: onExplore,
              style: FilledButton.styleFrom(
                backgroundColor: cream,
                foregroundColor: green,
                minimumSize: const Size(0, 40),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                shape: const StadiumBorder(),
              ),
              child: fitted
                  ? FittedBox(fit: BoxFit.scaleDown, child: exploreLabel)
                  : exploreLabel,
            );
      final details = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          bannerText(
            'Free access to Village Plus for 3 months',
            TextStyle(
              color: cream, fontFamily: 'VillagePlusDisplay',
              fontSize: wide ? 29 : 23, height: 1.13,
              fontWeight: FontWeight.bold),
            const TextStyle(
              fontSize: HomeCarouselTypography.titleSize,
              fontWeight: HomeCarouselTypography.titleWeight,
            ),
          ),
          const SizedBox(height: 4),
          bannerText(
            'Complimentary access through ${foundingVillageThrough(context, end)}.',
            const TextStyle(color: cream, fontSize: 14, height: 1.25),
            const TextStyle(
              fontSize: HomeCarouselTypography.bodySize,
              fontWeight: HomeCarouselTypography.bodyWeight,
            ),
          ),
          const SizedBox(height: 4),
          const Text('No credit card. No automatic charges for promotional access.',
            style: TextStyle(color: cream, fontSize: 12, height: 1.25)),
        ],
      );
      Widget fitDetails() => LayoutBuilder(
        builder: (context, area) => FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: SizedBox(width: area.maxWidth, child: details),
        ),
      );
      Widget compactContent() {
        // Keep the approved carousel height while arranging the offer with
        // the headline above compact supporting copy and a CTA at right.
        final sideBySide = visibleWidth >= 800 || canvasScale == 1;
        final rightAction = ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: (bounds.maxWidth * .26).clamp(84.0, 170.0).toDouble(),
          ),
          child: explore ?? const SizedBox.shrink(),
        );
        final optionThree = Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            bannerText(
              'Free access to Village Plus for 3 months',
              TextStyle(
                color: cream, fontFamily: 'VillagePlusDisplay',
                fontSize: wide ? 29 : 23, height: 1.13,
                fontWeight: FontWeight.bold),
              const TextStyle(
                fontSize: HomeCarouselTypography.titleSize,
                fontWeight: HomeCarouselTypography.titleWeight,
              ),
            ),
            const SizedBox(height: 4),
            Expanded(
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        bannerText(
                          'Complimentary access through ${foundingVillageThrough(context, end)}.',
                          const TextStyle(color: cream, fontSize: 14, height: 1.25),
                          const TextStyle(
                            fontSize: HomeCarouselTypography.bodySize,
                            fontWeight: HomeCarouselTypography.bodyWeight,
                          ),
                        ),
                        const SizedBox(height: 3),
                        const Text(
                          'No credit card. No automatic charges.',
                          style: TextStyle(color: cream, fontSize: 12, height: 1.2),
                        ),
                      ],
                    ),
                  ),
                  if (explore != null) ...[
                    const SizedBox(width: 8),
                    Container(
                      width: 1,
                      height: 42 * unit,
                      color: const Color(0xFFE8C575).withValues(alpha: .9),
                    ),
                    const SizedBox(width: 8),
                    rightAction,
                  ],
                ],
              ),
            ),
          ],
        );
        return Padding(
          padding: EdgeInsets.fromLTRB(
            photoWidth + (visibleWidth < 800 ? 8 : 16),
            6 * unit,
            visibleWidth < 800 ? 10 : 22,
            (15 * unit).clamp(29.0, double.infinity).toDouble(),
          ),
          child: sideBySide && explore != null
              ? FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: SizedBox(
                    width: (bounds.maxWidth - photoWidth - 30).clamp(100.0, bounds.maxWidth),
                    height: (bounds.maxHeight - 6 * unit - (15 * unit).clamp(29.0, double.infinity)).clamp(42.0, bounds.maxHeight),
                    child: optionThree,
                  ),
                )
              : Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Flexible(child: fitDetails()),
                    if (explore != null) ...[
                      const SizedBox(height: 3),
                      explore,
                    ],
                  ],
                ),
        );
      }
      return Container(
        key: const ValueKey('founding-village-banner'),
        width: double.infinity,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFF164F36), green, Color(0xFF062D1C)],
            stops: [0, .48, 1],
          ),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: line),
        ),
        child: Stack(children: [
          if (showPhoto)
            Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              width: photoWidth,
              child: IgnorePointer(
                child: ShaderMask(
                  blendMode: BlendMode.dstIn,
                  shaderCallback: (rect) => LinearGradient(
                    colors: const [Colors.white, Colors.white, Colors.transparent],
                    stops: reserveCarouselDots
                        ? const [0, .65, 1]
                        : const [0, .72, 1],
                  ).createShader(rect),
                  // Reuse the exact homepage Question photo, including its
                  // responsive fit and web renderer. The standalone Plus
                  // page keeps its existing coffee-cup-focused photo crop.
                  child: reserveCarouselDots
                      ? VillagePlusPhoto(compact: visibleWidth < 600 && canvasScale == 1)
                      : ClipRect(
                        child: Transform.scale(
                          // Focus this narrow banner crop on the coffee cup and
                          // upper part of the photo, keeping the notebook out of
                          // the focal area while preserving the existing banner.
                          scale: 1.7,
                          alignment: Alignment.topRight,
                          child: Image.asset(
                            'assets/images/village_plus_calm_retreat.webp',
                            fit: BoxFit.cover,
                            alignment: Alignment.topRight,
                            excludeFromSemantics: true,
                          ),
                        ),
                      ),
                ),
              ),
            ),
          if (fitted)
            Positioned.fill(child: compactContent())
          else
            Padding(
              padding: EdgeInsets.fromLTRB(
                photoWidth + (wide ? 16 : 14),
                wide ? 14 : 12,
                wide ? 22 : 14,
                reserveCarouselDots ? 29 : 14,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  details,
                  if (explore != null) ...[
                    const SizedBox(height: 7),
                    explore,
                  ],
                ],
              ),
            ),
        ]),
      );
    });
  }
}
