import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

String villageFeedTimeLabel(DateTime date, {DateTime? now}) {
  final difference = (now ?? DateTime.now()).difference(date);
  if (difference.inMinutes < 1) return 'Just now';
  if (difference.inMinutes < 60) return '${difference.inMinutes} min ago';
  if (difference.inHours < 24) return '${difference.inHours} hr ago';
  if (difference.inDays == 1) return '1 day ago';
  if (difference.inDays < 7) return '${difference.inDays} days ago';
  return '${date.month}/${date.day}/${date.year}';
}

/// Consistent readable sizes for Village feed content and controls.
abstract final class VillageFeedTypography {
  static const double headline = 17;
  static const double body = 15;
  static const double author = 14;
  static const double control = 13;
  static const double metadata = 12;
}

/// Keeps the four sort indicators on a common baseline even when a label
/// has an icon or needs a different amount of vertical space.
class VillageFeedSortTabs extends StatelessWidget {
  const VillageFeedSortTabs({
    super.key,
    required this.compact,
    required this.selected,
    required this.onSelected,
  });

  final bool compact;
  final String selected;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) => IntrinsicHeight(
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final tab in ['For You', 'Latest', 'Trending', 'My Villages'])
          Expanded(
            child: InkWell(
              onTap: () => onSelected(tab),
              child: Column(
                children: [
                  Expanded(
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        vertical: compact ? 5 : 8,
                        horizontal: 2,
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          if (tab == 'Trending' && compact) ...[
                            const Icon(Icons.local_fire_department_rounded,
                              color: Color(0xFFE87529), size: 16),
                            const SizedBox(width: 2),
                          ],
                          Flexible(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(tab,
                                textAlign: TextAlign.center,
                                maxLines: 1,
                                softWrap: false,
                                style: TextStyle(
                                  fontSize: VillageFeedTypography.control,
                                  fontWeight: tab == selected ? FontWeight.w800 : FontWeight.w500,
                                  color: const Color(0xFF172019),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Container(
                    key: ValueKey('village-sort-indicator-$tab'),
                    height: compact ? 2.5 : 3,
                    decoration: BoxDecoration(
                      color: tab == selected
                        ? const Color(0xFF124723)
                        : const Color(0xFFE3D8C9).withValues(alpha: .55),
                      borderRadius: BorderRadius.circular(3),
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

/// Keeps the Village search and filters outside the conversation scroll view.
/// On very short viewports the header can scroll independently, leaving room
/// for the board even with the keyboard open or larger accessibility text.
class VillageBoardLayout extends StatelessWidget {
  const VillageBoardLayout({
    super.key,
    required this.header,
    required this.itemCount,
    required this.itemBuilder,
    required this.onRefresh,
    this.topicSidebar,
    this.compact = false,
  });

  final Widget header;
  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;
  final Future<void> Function() onRefresh;
  final Widget? topicSidebar;
  final bool compact;

  @override
  Widget build(BuildContext context) => topicSidebar == null ? _board(context) : Row(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (topicSidebar != null)
        SizedBox(
          width: 224,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 8, 0, 20),
            child: topicSidebar!,
          ),
        ),
      Expanded(child: _board(context)),
    ],
  );

  Widget _board(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ConstrainedBox(
          constraints: BoxConstraints(maxHeight: constraints.maxHeight * (compact ? .48 : .65)),
          child: SingleChildScrollView(
            key: const ValueKey('village-board-header'),
            primary: false,
            padding: compact ? const EdgeInsets.fromLTRB(10, 1, 10, 0) : const EdgeInsets.fromLTRB(18, 8, 18, 0),
            child: header,
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: onRefresh,
            child: ListView.builder(
              key: const ValueKey('village-board-conversations'),
              physics: const AlwaysScrollableScrollPhysics(),
              padding: compact ? const EdgeInsets.fromLTRB(10, 4, 10, 24) : const EdgeInsets.fromLTRB(18, 0, 18, 30),
              itemCount: itemCount,
              itemBuilder: itemBuilder,
            ),
          ),
        ),
      ],
    ),
  );
}

/// A pushed Village feed must return to its own tab's previous route.
/// At the root of a tab the shell supplies the menu instead.
class VillageFeedLeading extends StatelessWidget {
  const VillageFeedLeading({super.key, required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    if (!(ModalRoute.of(context)?.canPop ?? false)) {
      return const SizedBox(width: 60);
    }
    return BackButton(color: color);
  }
}

/// The existing Firestore Village reply limit.
const int villageReplyMaxLength = 2000;

/// Keeps long replies readable without overwhelming the discussion.
class VillageReplyText extends StatefulWidget {
  const VillageReplyText({super.key, required this.text});

  final String text;

  @override
  State<VillageReplyText> createState() => _VillageReplyTextState();
}

class _VillageReplyTextState extends State<VillageReplyText> {
  static const _previewLines = 4;
  bool _expanded = false;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final painter = TextPainter(
        text: TextSpan(
          text: widget.text,
          style: DefaultTextStyle.of(context).style.merge(const TextStyle(
            fontSize: VillageFeedTypography.body, height: 1.35,
          )),
        ),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
        locale: Localizations.maybeLocaleOf(context),
        maxLines: _previewLines,
        ellipsis: '…',
      )..layout(maxWidth: constraints.maxWidth);
      final canExpand = painter.didExceedMaxLines;
      painter.dispose();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.text,
            style: const TextStyle(fontSize: VillageFeedTypography.body, height: 1.35),
            maxLines: _expanded ? null : _previewLines,
            overflow: _expanded ? TextOverflow.visible : TextOverflow.ellipsis,
          ),
          if (canExpand)
            TextButton(
              style: TextButton.styleFrom(
                padding: EdgeInsets.zero,
                minimumSize: const Size(0, 40),
                alignment: Alignment.centerLeft,
              ),
              onPressed: () => setState(() => _expanded = !_expanded),
              child: Text(_expanded ? 'Read less' : 'Read more'),
            ),
        ],
      );
    },
  );
}


/// Topic buttons size to their entire label instead of using ChoiceChip's
/// animated/fading label slot. The horizontal row has unbounded item width
/// and can grow vertically for larger accessibility text.
class VillageTopicBar extends StatelessWidget {
  const VillageTopicBar({
    super.key,
    required this.topics,
    required this.selectedTopic,
    required this.onSelected,
    this.vertical = false,
  });

  final List<(String, IconData)> topics;
  final String selectedTopic;
  final ValueChanged<String> onSelected;
  final bool vertical;

  static const _sage = Color(0xFF355C3B);
  static const _ink = Color(0xFF172019);
  static const _line = Color(0xFFE3D8C9);

  @override
  Widget build(BuildContext context) => vertical
      ? Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final topic in topics)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: _topic(topic.$1, topic.$2),
              ),
          ],
        )
      : SingleChildScrollView(
    key: const ValueKey('village-topic-scroll'),
    scrollDirection: Axis.horizontal,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var index = 0; index < topics.length; index++) ...[
          if (index > 0) const SizedBox(width: 6),
          _topic(topics[index].$1, topics[index].$2),
        ],
      ],
    ),
  );

  Widget _topic(String label, IconData icon) {
    final selected = selectedTopic == label;
    final foreground = selected ? Colors.white : _ink;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(7),
      side: BorderSide(color: selected ? _sage : _line),
    );
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        key: ValueKey('village-topic-$label'),
        color: selected ? _sage : Colors.white.withValues(alpha: .56),
        shape: shape,
        child: InkWell(
          customBorder: shape,
          onTap: () => onSelected(label),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 17, color: selected ? Colors.white : _sage),
                const SizedBox(width: 7),
                if (vertical)
                  Expanded(child: Text(
                    label,
                    style: TextStyle(
                      color: foreground,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ))
                else
                  Text(
                    label,
                    softWrap: false,
                    overflow: TextOverflow.visible,
                    style: TextStyle(
                      color: foreground,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}



/// A single compact, evenly sized row of conversation types. At larger text
/// sizes the cards expand instead of clipping labels.
class VillageConversationTypeBar extends StatelessWidget {
  const VillageConversationTypeBar({
    super.key,
    required this.types,
    required this.selectedType,
    required this.onSelected,
    this.compact = false,
  });

  final List<(String, IconData)> types;
  final String? selectedType;
  final ValueChanged<String> onSelected;
  final bool compact;

  String _twoLineLabel(String label) => switch (label) {
    'Am I Wrong?' => 'Am I\nWrong?',
    'Dear Diary' => 'Dear\nDiary',
    'Ask for Advice' => 'Ask for\nAdvice',
    'Just Venting' => 'Just\nVenting',
    'Celebrate with Me' => 'Celebrate\nwith Me',
    'Everyday Life' => 'Everyday\nLife',
    'I Need Support' => 'I Need\nSupport',
    'Let’s Discuss' => 'Let’s\nDiscuss',
    _ => label,
  };

  @override
  Widget build(BuildContext context) {
    const green = Color(0xFF355C3B);
    const ink = Color(0xFF172019);
    final scale = MediaQuery.textScalerOf(context).scale(1);
    final enlarged = scale > 1.1;
    final regularWidth = 78.0 * (enlarged ? scale : 1);
    final height = (compact ? 53.0 : 67.0) + (scale > 1 ? (scale - 1) * 32 : 0);
    return LayoutBuilder(builder: (context, constraints) {
      final gap = compact ? 4.0 : 6.0;
      final width = compact && !enlarged ? (constraints.maxWidth - gap * 4) / 5 : regularWidth;
      return SingleChildScrollView(
      key: const ValueKey('village-conversation-types'),
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final type in types)
            Padding(
              padding: EdgeInsets.only(right: gap),
              child: SizedBox(
                key: ValueKey('village-type-${type.$1}'),
                width: width,
                height: enlarged ? null : height,
                child: Semantics(
                  selected: selectedType == type.$1,
                  button: true,
                  child: Material(
                    color: selectedType == type.$1
                        ? const Color(0xFF124723)
                        : const Color(0xFFF2E9D8),
                    borderRadius: BorderRadius.circular(compact ? 10 : 14),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(compact ? 10 : 14),
                      onTap: () => onSelected(type.$1),
                      child: Padding(
                        padding: EdgeInsets.symmetric(
                          vertical: enlarged ? (compact ? 4 : 9) : (compact ? 2 : 5),
                          horizontal: compact ? 3 : 4,
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(type.$2, size: enlarged ? (compact ? 23 : 27) : (compact ? 20 : 24),
                              color: selectedType == type.$1 ? Colors.white : green),
                            SizedBox(height: enlarged ? (compact ? 2 : 4) : (compact ? 1 : 3)),
                            if (enlarged)
                              Text(type.$1, textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: compact ? 12 : VillageFeedTypography.control,
                                  height: 1.1,
                                  fontWeight: FontWeight.w700,
                                  color: selectedType == type.$1 ? Colors.white : ink,
                                ))
                            else
                              Flexible(
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    _twoLineLabel(type.$1),
                                    semanticsLabel: type.$1,
                                    textAlign: TextAlign.center,
                                    softWrap: false,
                                    style: TextStyle(
                                      fontSize: compact ? 12 : VillageFeedTypography.control,
                                      height: 1.1,
                                      fontWeight: FontWeight.w700,
                                      color: selectedType == type.$1 ? Colors.white : ink,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
    });
  }
}


/// Compact branded lockup, with a leafy tree drawn at icon size.
class VillageWordmark extends StatelessWidget {
  const VillageWordmark({super.key});

  @override
  Widget build(BuildContext context) => FittedBox(
    fit: BoxFit.scaleDown,
    child: Semantics(
      label: 'Ask the Village',
      excludeSemantics: true,
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        const SizedBox(width: 43, height: 43, child: CustomPaint(painter: _VillageTreePainter())),
        const SizedBox(width: 3),
        Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Text('Ask the', style: _wordStyle(13)),
          Text('Village', style: _wordStyle(23)),
        ]),
      ]),
    ),
  );

  static TextStyle _wordStyle(double size) => TextStyle(
    color: const Color(0xFF124723), fontFamily: 'VillagePlusDisplay',
    fontStyle: FontStyle.italic, fontWeight: FontWeight.w700, fontSize: size, height: 1,
  );
}

class _VillageTreePainter extends CustomPainter {
  const _VillageTreePainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 48, size.height / 48);
    final branch = Paint()..color = const Color(0xFF124723)
      ..strokeCap = StrokeCap.round..style = PaintingStyle.stroke..strokeWidth = 1.7;
    canvas.drawPath(Path()..moveTo(24, 45)..quadraticBezierTo(21, 31, 24, 17)
      ..moveTo(24, 35)..quadraticBezierTo(16, 26, 10, 20)
      ..moveTo(23, 29)..quadraticBezierTo(30, 22, 37, 15)
      ..moveTo(24, 24)..lineTo(20, 10)..moveTo(24, 25)..lineTo(30, 9), branch);
    final trunk = Paint()..color = const Color(0xFF124723);
    canvas.drawPath(Path()..moveTo(19, 45)..quadraticBezierTo(23, 38, 22, 30)
      ..lineTo(26, 30)..quadraticBezierTo(24, 39, 29, 45)..close(), trunk);
    final leaf = Paint()..color = const Color(0xFF124723);
    for (var row = 0; row < 6; row++) {
      final y = 5.0 + row * 5.0;
      final count = [3, 5, 7, 7, 6, 3][row];
      for (var i = 0; i < count; i++) {
        final x = 24.0 + (i - (count - 1) / 2) * 5.4;
        canvas.save();
        canvas.translate(x, y + (i.isEven ? 0 : 1.5));
        canvas.rotate((x - 24) / 25 + (i.isEven ? -.25 : .25));
        canvas.drawOval(Rect.fromCenter(center: Offset.zero, width: 3.6, height: 5.4), leaf);
        canvas.restore();
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _VillageTreePainter oldDelegate) => false;
}

/// The feed's compact, upright title replaces the illustrated wordmark.
class VillageAskTitle extends StatelessWidget {
  const VillageAskTitle({super.key});

  @override
  Widget build(BuildContext context) => const FittedBox(
    fit: BoxFit.scaleDown,
    child: Text(
      'Ask',
      style: TextStyle(
        color: Color(0xFF124723),
        fontFamily: 'VillagePlusDisplay',
        fontStyle: FontStyle.normal,
        fontWeight: FontWeight.w700,
        fontSize: 34,
        height: 1,
      ),
    ),
  );
}

/// Fills the feed's content width with its six primary filter controls.
/// Wider labels and the Filters chevron receive proportionally more space.
class VillageFeedFilterRow extends StatelessWidget {
  VillageFeedFilterRow({super.key, required this.children})
    : assert(children.length == 6);

  final List<Widget> children;
  static const _weights = [7, 10, 7, 8, 8, 12];

  @override
  Widget build(BuildContext context) => Row(
    key: const ValueKey('village-feed-filter-row'),
    children: [
      for (var index = 0; index < children.length; index++) ...[
        if (index > 0) const SizedBox(width: 4),
        Expanded(flex: _weights[index], child: children[index]),
      ],
    ],
  );
}

/// Keeps the page title separate from the brand, like the approved mockup.
class VillageFeedMasthead extends StatelessWidget {
  const VillageFeedMasthead({super.key});
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, constraints) {
    final scale = MediaQuery.textScalerOf(context).scale(1);
    final showLeaves = constraints.maxWidth >= 300 && scale <= 1.15;
    return Stack(alignment: Alignment.center, children: [
      if (showLeaves)
        Positioned(left: -4, top: 0, child: Transform.rotate(angle: -.35,
          child: SvgPicture.asset('assets/images/village_olive_sprig.svg', width: 49, height: 39))),
      if (showLeaves)
        Positioned(right: -4, top: 0, child: Transform.rotate(angle: .35,
          child: Transform.flip(flipX: true, child: SvgPicture.asset('assets/images/village_olive_sprig.svg', width: 49, height: 39)))),
      Column(mainAxisSize: MainAxisSize.min, children: [
        Text('The Village', textAlign: TextAlign.center,
          style: TextStyle(fontFamily: 'VillagePlusDisplay', fontSize: constraints.maxWidth < 350 ? 32 : 35,
            height: 1.07, color: const Color(0xFF124723), fontWeight: FontWeight.w700)),
        const SizedBox(height: 3),
        const Text('Real people. Real life. Real conversations.', textAlign: TextAlign.center,
          style: TextStyle(fontSize: VillageFeedTypography.control, height: 1.2, color: Color(0xFF172019))),
      ]),
    ]);
  });
}

/// Anonymous avatar mark used only for posts already identified as anonymous.
class VillageAnonymousMark extends StatelessWidget {
  const VillageAnonymousMark({super.key, this.size = 36});

  final double size;
  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Container(
      height: size, width: size,
      decoration: const BoxDecoration(color: Color(0xFFE8EBDD), shape: BoxShape.circle),
      alignment: Alignment.center,
      child: SizedBox(width: size * .72, height: size * .72,
        child: const CustomPaint(painter: _AnonymousMarkPainter())),
    ),
  );
}

class _AnonymousMarkPainter extends CustomPainter {
  const _AnonymousMarkPainter();
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 36, size.height / 36);
    final green = Paint()..color = const Color(0xFF124723);
    canvas.drawPath(Path()..moveTo(8, 17)..lineTo(11, 6)
      ..quadraticBezierTo(12, 2, 18, 6)..quadraticBezierTo(24, 2, 25, 6)
      ..lineTo(28, 17)..close(), green);
    canvas.drawOval(const Rect.fromLTWH(2, 14, 32, 8), green);
    final glasses = Paint()..color = const Color(0xFF124723)..style = PaintingStyle.stroke..strokeWidth = 2.8;
    canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(6, 23, 10, 8), const Radius.circular(4)), glasses);
    canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(20, 23, 10, 8), const Radius.circular(4)), glasses);
    canvas.drawLine(const Offset(16, 26), const Offset(20, 26), glasses);
    canvas.restore();
  }
  @override
  bool shouldRepaint(covariant _AnonymousMarkPainter oldDelegate) => false;
}

/// Density for feed cards only; the full conversation and larger accessibility
/// text retain the roomier spacing and existing reading experience.
class VillagePostCardSpacing {
  const VillagePostCardSpacing({required this.dense});
  final bool dense;
  double get top => dense ? 3 : 8;
  double get bottom => dense ? 1 : 3;
  double get badgeGap => dense ? 0 : 3;
  double get contentGap => dense ? 2 : 4;
  double get actionGap => dense ? 0 : 2;
  double get menuSize => dense ? 38 : 48;
  double get actionHeight => dense ? 36 : 40;
  double get badgeVerticalPadding => dense ? 2 : 4;
  double get cardGap => dense ? 5 : 8;
}

/// Intrinsic-height card: short messages take less room without restricting
/// the height of multiline previews, status rows, or accessibility text.
class VillagePostCardFrame extends StatelessWidget {
  const VillagePostCardFrame({
    super.key,
    required this.compact,
    required this.spacing,
    required this.header,
    this.badges,
    required this.content,
    required this.actions,
  });

  final bool compact;
  final VillagePostCardSpacing spacing;
  final Widget header;
  final Widget? badges;
  final Widget content;
  final Widget actions;

  @override
  Widget build(BuildContext context) => Container(
    padding: EdgeInsets.fromLTRB(compact ? 10 : 13, spacing.top,
        compact ? 8 : 13, spacing.bottom),
    decoration: BoxDecoration(
      color: const Color(0xFFFFFBF4),
      border: Border.all(color: const Color(0xFFE3D8C9)),
      borderRadius: BorderRadius.circular(14),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        header,
        if (badges != null) ...[
          SizedBox(height: spacing.badgeGap),
          badges!,
        ],
        SizedBox(height: spacing.contentGap),
        content,
        SizedBox(height: spacing.actionGap),
        actions,
      ],
    ),
  );
}

/// Preserve original post text; display a separately written body at normal
/// weight rather than styling the entire conversation as a headline.
class VillagePostPreviewText extends StatelessWidget {
  const VillagePostPreviewText({super.key, required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    final pieces = text.trim().split(RegExp(r'\n+'));
    final split = pieces.length > 1 && pieces.first.length <= 180;
    final title = split ? pieces.first : text;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(title, maxLines: split ? 3 : 7, overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: VillageFeedTypography.headline, height: 1.25, fontWeight: FontWeight.w600, letterSpacing: -.15, color: Color(0xFF172019))),
      if (split) ...[
        const SizedBox(height: 3),
        Text(pieces.skip(1).join('\n'), maxLines: 4, overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: VillageFeedTypography.body, height: 1.35, color: Color(0xFF172019))),
      ],
    ]);
  }
}
