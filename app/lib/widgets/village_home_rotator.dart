import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import '../services/daily_village_question_service.dart';
import '../screens/daily_village_question_screen.dart';
import '../screens/village_plus_screen.dart';
import 'founding_village_banner.dart';
import 'home_overview_layout.dart';
import 'home_typography.dart';
import 'village_plus_banner.dart';
import 'village_plus_photo.dart';

/// Keeps the Village Question and the current Plus promotion in one carousel.
class VillageHomeRotator extends StatefulWidget {
  const VillageHomeRotator({
    super.key,
    required this.isPlusMember,
    this.promotionalEnd,
    this.questionStream,
  });
  final bool isPlusMember;
  final DateTime? promotionalEnd;
  final Stream<List<VillageQuestionSummary>>? questionStream;

  bool get canRotate => promotionalEnd != null || !isPlusMember;
  @override
  State<VillageHomeRotator> createState() => _VillageHomeRotatorState();
}

class _VillageHomeRotatorState extends State<VillageHomeRotator> {
  Timer? _timer;
  StreamSubscription<List<VillageQuestionSummary>>? _questionSubscription;
  VillageQuestionSummary? _currentQuestion;
  double _dragDistance = 0;
  bool _question = true;
  static const forest = Color(0xFF073C24);
  static const gold = Color(0xFFE8C575);

  @override
  void initState() {
    super.initState();
    _restart();
    _watchQuestion();
  }

  void _watchQuestion() {
    _questionSubscription?.cancel();
    final stream =
        widget.questionStream ?? DailyVillageQuestionService().watchCurrent();
    _questionSubscription = stream.listen(
      (questions) {
        if (mounted)
          setState(() {
            _currentQuestion = questions.isEmpty ? null : questions.first;
          });
      },
      onError: (Object error) {
        if (mounted) setState(() => _currentQuestion = null);
      },
    );
  }

  @override
  void didUpdateWidget(covariant VillageHomeRotator oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.questionStream != widget.questionStream) _watchQuestion();
    if (oldWidget.canRotate != widget.canRotate ||
        oldWidget.promotionalEnd != widget.promotionalEnd) {
      _question = true;
      _restart();
    }
  }

  void _restart() {
    _timer?.cancel();
    if (widget.canRotate) {
      _timer = Timer.periodic(const Duration(seconds: 15), (_) {
        if (mounted) setState(() => _question = !_question);
      });
    }
  }

  void _switch() {
    if (!widget.canRotate) return;
    setState(() => _question = !_question);
    _restart();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _questionSubscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final showQuestion = !widget.canRotate || _question;
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragStart: !widget.canRotate
          ? null
          : (_) => _dragDistance = 0,
      onHorizontalDragUpdate: !widget.canRotate
          ? null
          : (details) => _dragDistance += details.primaryDelta ?? 0,
      onHorizontalDragEnd: !widget.canRotate
          ? null
          : (details) {
              final velocity = details.primaryVelocity ?? 0;
              final direction = _dragDistance.abs() >= 35
                  ? _dragDistance
                  : (velocity.abs() >= 250 ? velocity : 0);
              // A left swipe advances to Plus; a right swipe returns
              // to the Village Question. A short touch keeps the banner tap.
              if (direction < 0 && _question) _switch();
              if (direction > 0 && !_question) _switch();
              _dragDistance = 0;
            },
      child: Stack(
        children: [
          // The Question card is always the size authority. Keep its
          // actual responsive height (including wrapping/accessibility)
          // even when Plus is visible; the Plus slide fills that same box.
          ExcludeFocus(
            excluding: !showQuestion,
            child: ExcludeSemantics(
              excluding: !showQuestion,
              child: IgnorePointer(
                ignoring: !showQuestion,
                child: Opacity(
                  opacity: showQuestion ? 1 : 0,
                  child: _buildQuestionBanner(context),
                ),
              ),
            ),
          ),
          if (widget.canRotate)
            Positioned.fill(
              child: Offstage(
                offstage: showQuestion,
                child: Opacity(
                  key: const ValueKey('village-plus-carousel-slide'),
                  opacity: showQuestion ? 0 : 1,
                  child: IgnorePointer(
                    ignoring: showQuestion,
                    child: ExcludeSemantics(
                      excluding: showQuestion,
                      child: widget.promotionalEnd == null
                          ? const VillagePlusBanner(matchCarouselHeight: true)
                          : FoundingVillageBanner(
                              end: widget.promotionalEnd!,
                              reserveCarouselDots: true,
                              onExplore: () => Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => const VillagePlusScreen(),
                                ),
                              ),
                            ),
                    ),
                  ),
                ),
              ),
            ),
          if (widget.canRotate &&
              (!showQuestion || HomeOverviewLayout.canvasScaleOf(context) >= 1))
            Positioned(
              left: 0,
              right: 0,
              bottom: 5,
              child: Center(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final isQuestionDot in [false, true])
                      Semantics(
                        button: true,
                        label: isQuestionDot
                            ? 'Show the Village Question'
                            : 'Show Village Plus',
                        selected: showQuestion == isQuestionDot,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () {
                            if (showQuestion != isQuestionDot) _switch();
                          },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 8,
                            ),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 180),
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: showQuestion == isQuestionDot
                                    ? gold
                                    : Colors.white.withValues(alpha: .5),
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: .75),
                                  width: .7,
                                ),
                              ),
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
    );
  }

  void _openQuestion(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => const CurrentVillageQuestionScreen(),
      ),
    );
  }

  Widget _buildQuestionBanner(BuildContext context) {
    return ClipRRect(
      key: const ValueKey('village-question-banner'),
      borderRadius: BorderRadius.circular(22),
      child: Material(
        color: forest,
        child: InkWell(
          onTap: () => _openQuestion(context),
          child: LayoutBuilder(
            builder: (context, bounds) {
              // Home uses a fitted 768-wide canvas on phones. Convert
              // visual dimensions to its logical coordinates so the intended
              // mobile height and tap target survive the outer transform.
              final scale = HomeOverviewLayout.canvasScaleOf(context);
              final unit = 1.0 / scale;
              final visibleWidth = bounds.maxWidth * scale;
              final overviewTextMultiplier = scale < 1
                  ? HomeOverviewTypography.textMultiplier
                  : 1.0;
              final phone = visibleWidth < 800;
              final stacked =
                  visibleWidth < 300 ||
                  MediaQuery.textScalerOf(context).scale(1) /
                          overviewTextMultiplier >
                      1.3;
              if (phone && !stacked && (scale < 1 || visibleWidth >= 600)) {
                return _buildReferenceQuestion(context, bounds.maxWidth,
                    overviewTextMultiplier);
              }
              final compact = phone && visibleWidth < 600 && !stacked;
              final referencePhone = phone && visibleWidth >= 600;
              // Match the supplied 675 x 162 phone reference; keep the denser
              // layout for compact phone widths.
              final photoWidth = stacked
                  ? 0.0
                  : referencePhone
                  ? bounds.maxWidth * .20
                  : compact
                  ? bounds.maxWidth * .24
                  : phone
                  ? bounds.maxWidth * .22
                  : 215.0;
              final leading = stacked
                  ? 12.0 * unit
                  : referencePhone || compact
                  ? bounds.maxWidth * .20
                  : phone
                  ? photoWidth - 4 * unit
                  : photoWidth - 4 * unit;
              final trailing =
                  (referencePhone ? visibleWidth * .05 : phone ? 12.0 : 30.0) *
                  unit;
              final bottom = widget.canRotate
                  ? (15.0 * unit).clamp(29.0, double.infinity).toDouble()
                  : 12.0 * unit;
              final minimumHeight =
                  (compact || referencePhone
                      ? visibleWidth * .24
                      : phone
                      ? 116.0
                      : 134.0) *
                  unit;
              final button = FilledButton(
                onPressed: () => _openQuestion(context),
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFFFFF8E9),
                  foregroundColor: forest,
                  padding: EdgeInsets.symmetric(
                    horizontal: (referencePhone ? 6 : phone ? 7 : 14) * unit,
                    vertical: 8 * unit,
                  ),
                  minimumSize: Size(0, (referencePhone ? 54 : 44) * unit),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  visualDensity: VisualDensity.standard,
                  shape: const StadiumBorder(),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Share Your Perspective',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          // The unfitted narrow layout has less room than
                          // Home's fitted canvas. Keep the approved compact
                          // CTA footprint without changing the Home size.
                          fontSize: compact && scale == 1
                              ? 11
                              : HomeCarouselTypography.actionSize,
                          height: 1.1,
                          fontWeight: HomeCarouselTypography.actionWeight,
                        ),
                      ),
                    ),
                    SizedBox(width: 3 * unit),
                    Icon(Icons.arrow_forward, size: (phone ? 17 : 24) * unit),
                  ],
                ),
              );
              final title = Text(
                'The Village Question',
                maxLines: 1,
                softWrap: false,
                style: TextStyle(
                  fontFamily: 'VillagePlusDisplay',
                  color: Colors.white,
                  fontSize: referencePhone ? 24 : HomeCarouselTypography.titleSize,
                  height: 1.12,
                  fontWeight: HomeCarouselTypography.titleWeight,
                ),
              );
              final question = Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (stacked)
                    title
                  else
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: title,
                    ),
                  SizedBox(height: 3 * unit),
                  Text(
                    _currentQuestion?.question ??
                        'Come with a question. Leave with a perspective.',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: HomeCarouselTypography.bodySize,
                      fontWeight: HomeCarouselTypography.bodyWeight,
                      height: 1.2,
                    ),
                  ),
                ],
              );
              return Stack(
                children: [
                  const Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            Color(0xFF214A30),
                            forest,
                            Color(0xFF062B1C),
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (!stacked)
                    Positioned(
                      left: 0,
                      top: 0,
                      bottom: 0,
                      width: photoWidth,
                      child: ShaderMask(
                        blendMode: BlendMode.dstIn,
                        shaderCallback: (rect) => const LinearGradient(
                          colors: [
                            Colors.white,
                            Colors.white,
                            Colors.transparent,
                          ],
                          stops: [0, .65, 1],
                        ).createShader(rect),
                        child: VillagePlusPhoto(compact: compact),
                      ),
                    ),
                  const Positioned(
                    right: 0,
                    bottom: 0,
                    left: 0,
                    child: IgnorePointer(
                      child: CustomPaint(
                        size: Size(double.infinity, 18),
                        painter: _QuestionGoldWave(),
                      ),
                    ),
                  ),
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      leading,
                      (compact ? 6 : 8) * unit,
                      trailing,
                      bottom,
                    ),
                    child: ConstrainedBox(
                      // A compact baseline, not a maximum: longer questions and
                      // accessibility text can grow without clipping the button.
                      constraints: BoxConstraints(
                        minHeight:
                            minimumHeight - (compact ? 6 : 8) * unit - bottom,
                      ),
                      child: stacked
                          ? Column(
                              mainAxisSize: MainAxisSize.min,
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                question,
                                SizedBox(height: 6 * unit),
                                button,
                              ],
                            )
                          : Row(
                              children: [
                                Expanded(child: question),
                                if (referencePhone) ...[
                                  SizedBox(width: 18 * unit),
                                  Container(
                                    width: 1.5 * unit,
                                    height: visibleWidth * (92.0 / 675.0) * unit,
                                    color: gold.withValues(alpha: .9),
                                  ),
                                  SizedBox(width: 20 * unit),
                                ] else
                                  SizedBox(width: (phone ? 8 : 24) * unit),
                                SizedBox(
                                  width: referencePhone
                                      ? visibleWidth * .245 * unit
                                      : phone
                                      ? (visibleWidth * .29)
                                            .clamp(106.0, 160.0)
                                            .toDouble() *
                                          unit
                                      : 190.0 * unit,
                                  child: button,
                                ),
                              ],
                            ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  /// The approved mobile artwork is 675 × 162. Derive all geometry from
  /// its width, not from the outer 768-wide fitted Home canvas or a device
  /// breakpoint. Keep the complete live question and let longer copy grow.
  Widget _buildReferenceQuestion(
    BuildContext context,
    double width,
    double overviewTextMultiplier,
  ) {
    double ref(double px) => width * px / 675;
    double font(double px) => ref(px) / overviewTextMultiplier;
    const ink = Color(0xFF143C29);
    final question = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            'The Village Question',
            maxLines: 1,
            softWrap: false,
            style: TextStyle(
              fontFamily: 'VillagePlusDisplay',
              fontSize: font(34),
              fontWeight: FontWeight.w700,
              height: 1.08,
              color: const Color(0xFFFAF7EA),
            ),
          ),
        ),
        SizedBox(height: ref(3)),
        Text(
          _currentQuestion?.question ??
              'Come with a question. Leave with a perspective.',
          style: TextStyle(
            fontSize: font(16),
            fontWeight: FontWeight.w400,
            height: 1.16,
            color: const Color(0xFFFAF7EA),
          ),
        ),
      ],
    );
    final button = FilledButton(
      key: const ValueKey('reference-question-cta'),
      onPressed: () => _openQuestion(context),
      style: FilledButton.styleFrom(
        backgroundColor: const Color(0xFFFAF7EA),
        foregroundColor: ink,
        minimumSize: Size(0, ref(55)),
        padding: EdgeInsets.symmetric(horizontal: ref(15), vertical: ref(6)),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        visualDensity: VisualDensity.standard,
        shape: const StadiumBorder(),
      ),
      child: Row(
        children: [
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                'Share Your\nPerspective',
                semanticsLabel: 'Share Your Perspective',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: font(16),
                  height: 1.12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          SizedBox(width: ref(7)),
          Icon(Icons.arrow_forward, size: ref(18)),
        ],
      ),
    );
    return Semantics(
      // The reference has no visible page dots. Preserve manual slide
      // navigation via swipe and the accessibility custom action.
      customSemanticsActions: widget.canRotate
          ? {CustomSemanticsAction(label: 'Show Village Plus'): _switch}
          : null,
      child: Stack(
        children: [
          const Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [Color(0xFF123A28), Color(0xFF0B3021), Color(0xFF092B1F)],
                  stops: [0, .46, 1],
                ),
              ),
            ),
          ),
          Positioned(
            left: 0,
            top: 0,
            bottom: 0,
            width: ref(141),
            child: ShaderMask(
              blendMode: BlendMode.dstIn,
              shaderCallback: (rect) => const LinearGradient(
                colors: [Colors.white, Colors.white, Colors.transparent],
                stops: [0, .65, 1],
              ).createShader(rect),
              child: const VillagePlusPhoto(),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: IgnorePointer(
              child: CustomPaint(
                size: Size(width, ref(17)),
                painter: const _ReferenceQuestionGoldWave(),
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(ref(135), ref(17), ref(42), ref(29)),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: ref(116)),
              child: Row(
                children: [
                  Expanded(child: question),
                  SizedBox(width: ref(12)),
                  Container(
                    key: const ValueKey('reference-question-divider'),
                    width: ref(1.2),
                    height: ref(89),
                    color: const Color(0xFF7C8D60),
                  ),
                  SizedBox(width: ref(21)),
                  SizedBox(width: ref(156), child: button),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ReferenceQuestionGoldWave extends CustomPainter {
  const _ReferenceQuestionGoldWave();

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(size.width * .38, size.height)
      ..quadraticBezierTo(size.width * .67, -size.height * .55,
          size.width, size.height * .60);
    canvas.drawPath(path, Paint()
      ..color = const Color(0xFFD8B969)
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 2.6 / 675);
  }

  @override
  bool shouldRepaint(covariant _ReferenceQuestionGoldWave oldDelegate) => false;
}

class _QuestionGoldWave extends CustomPainter {
  const _QuestionGoldWave();
  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(size.width * .38, size.height)
      ..quadraticBezierTo(size.width * .67, -8, size.width, size.height * .65);
    canvas.drawPath(
      path,
      Paint()
        ..color = const Color(0xFFE8C575)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
