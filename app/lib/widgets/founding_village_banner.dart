import 'dart:async';
import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import '../services/founding_village_promotion.dart';
import '../services/daily_village_question_service.dart';
import 'home_typography.dart';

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
      final photoWidth = showPhoto ? bounds.maxWidth * (wide ? .38 : .25) : 0.0;
      Widget bannerText(String text, TextStyle original, TextStyle home) {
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
                  shaderCallback: (rect) => const LinearGradient(
                    colors: [Colors.white, Colors.white, Colors.transparent],
                    stops: [0, .72, 1],
                  ).createShader(rect),
                  child: Image.asset(
                    'assets/images/village_plus_calm_retreat.webp',
                    fit: BoxFit.cover,
                    alignment: Alignment.center,
                    excludeFromSemantics: true,
                  ),
                ),
              ),
            ),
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
                if (onExplore != null) ...[
                  const SizedBox(height: 7),
                  FilledButton(
                    onPressed: onExplore,
                    style: FilledButton.styleFrom(
                      backgroundColor: cream,
                      foregroundColor: green,
                      minimumSize: const Size(0, 40),
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      shape: const StadiumBorder(),
                    ),
                    child: Text(
                      'Explore Village Plus',
                      style: reserveCarouselDots
                          ? const TextStyle(
                              fontSize: HomeCarouselTypography.actionSize,
                              fontWeight: HomeCarouselTypography.actionWeight,
                            )
                          : null,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ]),
      );
    });
  }
}
