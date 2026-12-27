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
  });

  final Widget header;
  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;
  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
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
