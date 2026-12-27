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
  });

  final Widget header;
  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;
  final Future<void> Function() onRefresh;
  final Widget? topicSidebar;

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
          constraints: BoxConstraints(maxHeight: constraints.maxHeight * .65),
          child: SingleChildScrollView(
            key: const ValueKey('village-board-header'),
            primary: false,
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 0),
            child: header,
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: onRefresh,
            child: ListView.builder(
              key: const ValueKey('village-board-conversations'),
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(18, 0, 18, 30),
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
