import 'package:flutter/material.dart';

/// Reset only the currently displayed route's outer page scroll views.
/// Keep the route, widgets, controllers and PageStorage alive so drafts,
/// loaded data and in-tab back history are not recreated.
void resetVillageRouteScroll(Route<dynamic>? route) {
  if (route is! ModalRoute<dynamic> || !route.isCurrent) return;
  final root = route.subtreeContext;
  if (root == null || !root.mounted) return;

  final positions = <ScrollPosition>{};

  void visit(Element element) {
    final widget = element.widget;
    // Do not traverse hidden sections or the scrollable inside a text editor.
    if (widget is Offstage && widget.offstage ||
        widget is Visibility && !widget.visible ||
        widget is EditableText) {
      return;
    }

    if (element is StatefulElement && element.state is ScrollableState) {
      final scrollable = element.state as ScrollableState;
      final position = scrollable.position;
      // Main page lists scroll down. Preserve carousels, reversed chat lists
      // and nested scrollables (e.g. a card's own editor or carousel).
      if (scrollable.widget.axisDirection == AxisDirection.down &&
          position.hasContentDimensions &&
          position.hasPixels) {
        positions.add(position);
      }
      return;
    }
    element.visitChildren(visit);
  }

  root.visitChildElements(visit);
  for (final position in positions) {
    if (position.pixels != position.minScrollExtent) {
      position.jumpTo(position.minScrollExtent);
    }
  }
}
