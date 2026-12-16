import 'dart:async';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../services/daily_village_question_service.dart';
import '../screens/daily_village_question_screen.dart';
import 'village_plus_banner.dart';
import 'village_plus_photo.dart';

/// Keeps the existing Village Plus banner untouched and uses its exact
/// intrinsic footprint for the alternative daily question.
class VillageHomeRotator extends StatefulWidget {
  const VillageHomeRotator({super.key, required this.isPlusMember});
  final bool isPlusMember;
  @override
  State<VillageHomeRotator> createState() => _VillageHomeRotatorState();
}

class _VillageHomeRotatorState extends State<VillageHomeRotator> {
  Timer? _timer;
  double _dragDistance = 0;
  bool _question = true;
  static const forest = Color(0xFF073C24);
  static const gold = Color(0xFFE8C575);

  @override
  void initState() {
    super.initState();
    _restart();
  }

  @override
  void didUpdateWidget(covariant VillageHomeRotator oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isPlusMember != widget.isPlusMember) {
      _question = true;
      _restart();
    }
  }

  void _restart() {
    _timer?.cancel();
    if (!widget.isPlusMember) {
      _timer = Timer.periodic(const Duration(seconds: 15), (_) {
        if (mounted) setState(() => _question = !_question);
      });
    }
  }

  void _switch() {
    if (widget.isPlusMember) return;
    setState(() => _question = !_question);
    _restart();
  }

  DateTime _easternNow() {
    final utc = DateTime.now().toUtc();
    int sunday(int month, int nth) {
      final first = DateTime.utc(utc.year, month, 1);
      return 1 + (7 - first.weekday) % 7 + (nth - 1) * 7;
    }
    final start = DateTime.utc(utc.year, 3, sunday(3, 2), 7);
    final end = DateTime.utc(utc.year, 11, sunday(11, 1), 6);
    final hours = !utc.isBefore(start) && utc.isBefore(end) ? 4 : 5;
    return utc.subtract(Duration(hours: hours));
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final showQuestion = widget.isPlusMember || _question;
    final date = DailyVillageQuestionService.dateKey(_easternNow());
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragStart: widget.isPlusMember
          ? null
          : (_) => _dragDistance = 0,
      onHorizontalDragUpdate: widget.isPlusMember
          ? null
          : (details) => _dragDistance += details.primaryDelta ?? 0,
      onHorizontalDragEnd: widget.isPlusMember
          ? null
          : (details) {
              final velocity = details.primaryVelocity ?? 0;
              final direction = _dragDistance.abs() >= 35
                  ? _dragDistance
                  : (velocity.abs() >= 250 ? velocity : 0);
              // A left swipe advances to Plus; a right swipe returns
              // to today's question. A short touch keeps the banner tap.
              if (direction < 0 && _question) _switch();
              if (direction > 0 && !_question) _switch();
              _dragDistance = 0;
            },
      child: SizedBox(
      child: Stack(children: [
      // Existing banner defines height and is never visually altered.
      Opacity(
        opacity: showQuestion ? 0 : 1,
        child: IgnorePointer(
          ignoring: showQuestion,
          child: const VillagePlusBanner(),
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
                  builder: (_) => DailyVillageQuestionScreen(dateKey: date),
                )),
                child: LayoutBuilder(builder: (context, bounds) {
                  final compact = bounds.maxWidth < 470;
                  final phoneWidth = bounds.maxWidth < 800;
                  return Stack(children: [
                    const Positioned.fill(child: DecoratedBox(
                      decoration: BoxDecoration(gradient: LinearGradient(
                        colors: [Color(0xFF214A30), forest, Color(0xFF062B1C)],
                      )),
                    )),
                    Positioned(
                      left: 0, top: 0, bottom: 0,
                      width: phoneWidth ? bounds.maxWidth * .30 : 215,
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
                        phoneWidth ? bounds.maxWidth * .18 : 126, 8,
                        phoneWidth ? 12 : 20, 26),
                      child: Row(children: [
                        Expanded(
                          flex: compact ? 8 : 7,
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 9, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: gold,
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                  child: const Text('TODAY’S',
                                    style: TextStyle(color: forest, fontSize: 10,
                                      fontWeight: FontWeight.w800)),
                                ),
                                const SizedBox(width: 8),
                                Expanded(child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  child: Text('Village Question',
                                    style: TextStyle(
                                      fontFamily: 'VillagePlusDisplay',
                                      color: Colors.white,
                                      fontSize: compact ? 20 : (phoneWidth ? 28 : 34),
                                      fontWeight: FontWeight.bold)),
                                )),
                              ]),
                              const SizedBox(height: 2),
                              StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
                                stream: DailyVillageQuestionService().watchQuestion(date),
                                builder: (context, snapshot) {
                                  final data = snapshot.data?.data();
                                  final question = (data?['question'] ??
                                      data?['text'] ?? data?['prompt']) as String?;
                                  final published = data?['status'] == 'published';
                                  return Text(
                                    published && question != null && question.trim().isNotEmpty
                                        ? question : 'Come with a question. Leave with a perspective.',
                                    maxLines: compact ? 4 : (phoneWidth ? 3 : 4),
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(color: Colors.white,
                                      fontSize: compact ? 12 : (phoneWidth ? 14 : 16), height: 1.2),
                                  );
                                },
                              ),
                              if (compact) ...[
                                const SizedBox(height: 4),
                                FilledButton.icon(
                                  onPressed: () => Navigator.of(context).push(
                                    MaterialPageRoute<void>(
                                      builder: (_) => DailyVillageQuestionScreen(dateKey: date),
                                    ),
                                  ),
                                  style: FilledButton.styleFrom(
                                    backgroundColor: const Color(0xFFFFF8E9),
                                    foregroundColor: forest,
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                                    minimumSize: const Size(0, 38),
                                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                    visualDensity: VisualDensity.compact,
                                  ),
                                  iconAlignment: IconAlignment.end,
                                  icon: const Icon(Icons.arrow_forward, size: 14),
                                  label: Text('Share Your Perspective',
                                    style: TextStyle(
                                      fontSize: phoneWidth ? 12 : 13,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        if (!compact) Container(
                          width: 1, height: bounds.maxHeight * .55,
                          margin: EdgeInsets.symmetric(
                            horizontal: compact ? 7 : 20),
                          color: gold.withValues(alpha: .8),
                        ),
                        if (!compact) Expanded(
                          flex: 3,
                          child: Center(
                            child: FilledButton.icon(
                              onPressed: () => Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => DailyVillageQuestionScreen(dateKey: date),
                                ),
                              ),
                              style: FilledButton.styleFrom(
                                backgroundColor: const Color(0xFFFFF8E9),
                                foregroundColor: forest,
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                minimumSize: const Size(0, 44),
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                visualDensity: VisualDensity.compact,
                              ),
                              iconAlignment: IconAlignment.end,
                              icon: const Icon(Icons.arrow_forward, size: 14),
                              label: Text('Share Your Perspective',
                                style: TextStyle(
                                  fontSize: phoneWidth ? 12 : 13,
                                  fontWeight: FontWeight.bold,
                                ),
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
      if (!widget.isPlusMember)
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
                        ? 'Show today’s Village Question'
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
                            color: showQuestion == isQuestionDot
                                ? gold : Colors.white.withValues(alpha: .5),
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
