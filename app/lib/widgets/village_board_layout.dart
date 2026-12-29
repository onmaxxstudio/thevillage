import 'package:flutter/material.dart';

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
            padding: compact ? const EdgeInsets.fromLTRB(12, 2, 12, 0) : const EdgeInsets.fromLTRB(18, 8, 18, 0),
            child: header,
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: onRefresh,
            child: ListView.builder(
              key: const ValueKey('village-board-conversations'),
              physics: const AlwaysScrollableScrollPhysics(),
              padding: compact ? const EdgeInsets.fromLTRB(12, 0, 12, 24) : const EdgeInsets.fromLTRB(18, 0, 18, 30),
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
          style: DefaultTextStyle.of(context).style,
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
    final width = (compact ? 64.0 : 78.0) * (enlarged ? scale : 1);
    final height = (compact ? 57.0 : 79.0) + (scale > 1 ? (scale - 1) * 32 : 0);
    return SingleChildScrollView(
      key: const ValueKey('village-conversation-types'),
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final type in types)
            Padding(
              padding: EdgeInsets.only(right: compact ? 5 : 6),
              child: SizedBox(
                key: ValueKey('village-type-${type.$1}'),
                width: width,
                height: enlarged ? null : height,
                child: Semantics(
                  selected: selectedType == type.$1,
                  button: true,
                  child: Material(
                    color: selectedType == type.$1
                        ? green
                        : const Color(0xFFF2E9D8),
                    borderRadius: BorderRadius.circular(compact ? 10 : 14),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(compact ? 10 : 14),
                      onTap: () => onSelected(type.$1),
                      child: Padding(
                        padding: EdgeInsets.symmetric(
                          vertical: compact ? 4 : 9,
                          horizontal: compact ? 3 : 4,
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(type.$2, size: compact ? 20 : 27,
                              color: selectedType == type.$1 ? Colors.white : green),
                            SizedBox(height: compact ? 2 : 4),
                            if (enlarged)
                              Text(type.$1, textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: compact ? 10.5 : 11.5,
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
                                      fontSize: compact ? 10.5 : 11.5,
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
  }
}
