import 'dart:async';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../services/daily_village_question_service.dart';
import '../screens/daily_village_question_screen.dart';
import '../screens/village_plus_screen.dart';
import 'founding_village_banner.dart';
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
  final Stream<QuerySnapshot<Map<String, dynamic>>>? questionStream;

  bool get canRotate => promotionalEnd != null || !isPlusMember;
  @override
  State<VillageHomeRotator> createState() => _VillageHomeRotatorState();
}

class _VillageHomeRotatorState extends State<VillageHomeRotator> {
  Timer? _timer;
  Timer? _publicationTimer;
  late String _publicationDay;
  late Stream<QuerySnapshot<Map<String, dynamic>>> _currentQuestion;
  double _dragDistance = 0;
  bool _question = true;
  static const forest = Color(0xFF073C24);
  static const gold = Color(0xFFE8C575);

  @override
  void initState() {
    super.initState();
    _restart();
    _publicationDay = DailyVillageQuestionService.dateKey(
        DailyVillageQuestionService.easternCalendar(
            DailyVillageQuestionService.publicationCutoff(DateTime.now())));
    _currentQuestion = widget.questionStream ?? DailyVillageQuestionService().watchCurrent();
    _publicationTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      final day = DailyVillageQuestionService.dateKey(
          DailyVillageQuestionService.easternCalendar(
            DailyVillageQuestionService.publicationCutoff(DateTime.now())));
      if (mounted && day != _publicationDay) {
        setState(() {
          _publicationDay = day;
          _currentQuestion = widget.questionStream ?? DailyVillageQuestionService().watchCurrent();
        });
      }
    });
  }

  @override
  void didUpdateWidget(covariant VillageHomeRotator oldWidget) {
    super.didUpdateWidget(oldWidget);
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
    _publicationTimer?.cancel();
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
      child: SizedBox(
      child: Stack(children: [
      // Both slides share the intrinsic footprint; the hidden slide isn't interactive.
      Opacity(
        key: const ValueKey('village-plus-carousel-slide'),
        opacity: showQuestion ? 0 : 1,
        child: IgnorePointer(
          ignoring: showQuestion,
          child: ExcludeSemantics(
            excluding: showQuestion,
            child: widget.promotionalEnd == null
                ? const VillagePlusBanner()
                : FoundingVillageBanner(
                    end: widget.promotionalEnd!,
                    reserveCarouselDots: true,
                    onExplore: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(builder: (_) => const VillagePlusScreen()),
                    ),
                  ),
          ),
        ),
      ),
      if (showQuestion)
        Positioned.fill(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(22),
            child: Material(
              color: forest,
              child: InkWell(
                onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                  builder: (_) => const CurrentVillageQuestionScreen(),
                )),
                child: LayoutBuilder(builder: (context, bounds) {
                  final compact = bounds.maxWidth < 470;
                  final phoneWidth = bounds.maxWidth < 800;
                  final perspectiveButton = SizedBox(
                    width: double.infinity,
                    height: compact ? 44 : 60,
                    child: FilledButton(
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const CurrentVillageQuestionScreen(),
                        ),
                      ),
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFFFFF8E9),
                        foregroundColor: forest,
                        padding: EdgeInsets.symmetric(horizontal: compact ? 12 : 7),
                        minimumSize: Size(0, compact ? 44 : 60),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        visualDensity: VisualDensity.compact,
                        shape: const StadiumBorder(),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              compact ? 'Share Your Perspective' : 'Share Your\nPerspective',
                              textAlign: TextAlign.center,
                              maxLines: compact ? 1 : 2,
                              softWrap: false,
                              style: TextStyle(
                                fontSize: compact ? 12 : 15,
                                height: 1.1,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const SizedBox(width: 3),
                          Icon(Icons.arrow_forward, size: compact ? 18 : 24),
                        ],
                      ),
                    ),
                  );
                  return Stack(children: [
                    const Positioned.fill(child: DecoratedBox(
                      decoration: BoxDecoration(gradient: LinearGradient(
                        colors: [Color(0xFF214A30), forest, Color(0xFF062B1C)],
                      )),
                    )),
                    Positioned(
                      left: 0, top: 0, bottom: 0,
                      width: phoneWidth ? bounds.maxWidth * .22 : 215,
                      child: ShaderMask(
                        blendMode: BlendMode.dstIn,
                        shaderCallback: (rect) => const LinearGradient(
                          colors: [Colors.white, Colors.white, Colors.transparent],
                          stops: [0, .35, 1],
                        ).createShader(rect),
                        child: const VillagePlusPhoto(),
                      ),
                    ),
                    Positioned(
                      right: 0, bottom: 0, left: 0,
                      child: IgnorePointer(child: CustomPaint(
                        size: const Size(double.infinity, 18),
                        painter: _QuestionGoldWave(),
                      )),
                    ),
                    Padding(
                      padding: EdgeInsets.fromLTRB(
                        phoneWidth ? bounds.maxWidth * .20 : 220, 8,
                        phoneWidth ? 34 : 30, 26),
                      child: Row(children: [
                        Expanded(
                          flex: compact ? 8 : 7,
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(children: [
                                Expanded(child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  child: Text('The Village Question',
                                    style: TextStyle(
                                      fontFamily: 'VillagePlusDisplay',
                                      color: Colors.white,
                                      fontSize: compact ? 20 : (phoneWidth ? 28 : 34),
                                      fontWeight: FontWeight.bold)),
                                )),
                              ]),
                              const SizedBox(height: 2),
                              StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                                stream: _currentQuestion,
                                builder: (context, snapshot) {
                                  final docs = snapshot.data?.docs;
                                  final data = docs == null || docs.isEmpty ? null : docs.first.data();
                                  final rawQuestion = data?['question'] ??
                                      data?['text'] ?? data?['prompt'];
                                  final question = rawQuestion is String ? rawQuestion : null;
                                  final published = data?['status'] == 'published';
                                  return Text(
                                    published && question != null && question.trim().isNotEmpty
                                        ? question : 'Come with a question. Leave with a perspective.',
                                    maxLines: 6,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(color: Colors.white,
                                      fontSize: compact ? 12 : (phoneWidth ? 14 : 16), height: 1.2),
                                  );
                                },
                              ),
                              if (compact) ...[
                                const SizedBox(height: 4),
                                perspectiveButton,
                              ],
                            ],
                          ),
                        ),
                        if (!compact) Container(
                          width: 1, height: bounds.maxHeight * .55,
                          margin: EdgeInsets.symmetric(
                            horizontal: compact ? 7 : 12),
                          color: gold.withValues(alpha: .8),
                        ),
                        if (!compact) Expanded(
                          flex: 4,
                          child: LayoutBuilder(
                            builder: (context, panel) => Center(
                              child: SizedBox(
                                width: panel.maxWidth * .88,
                                child: perspectiveButton,
                              ),
                            ),
                          ),
                        ),
                      ]),
                    ),
                  ]);
                }),
              ),
            ),
          ),
        ),
      if (widget.canRotate)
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
                          horizontal: 6, vertical: 8),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: widget.promotionalEnd != null && !showQuestion
                                ? (showQuestion == isQuestionDot ? forest : const Color(0xFFB7A06C))
                                : (showQuestion == isQuestionDot ? gold : Colors.white.withValues(alpha: .5)),
                            border: Border.all(
                              color: widget.promotionalEnd != null && !showQuestion
                                  ? const Color(0xFFB7A06C) : Colors.white.withValues(alpha: .75),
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
    ]),
    ),
    );
  }
}

class _QuestionGoldWave extends CustomPainter {
  const _QuestionGoldWave();
  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(size.width * .38, size.height)
      ..quadraticBezierTo(size.width * .67, -8,
          size.width, size.height * .65);
    canvas.drawPath(path, Paint()
      ..color = const Color(0xFFE8C575)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3);
  }
  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
