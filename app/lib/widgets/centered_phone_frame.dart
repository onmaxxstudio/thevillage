import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Centers the existing phone-sized Navigator on larger web screens.
/// The Navigator, dialogs, drawers and bottom bar share the same bounds.
/// Native apps and physical phone web sessions retain their original width.
class CenteredPhoneFrame extends StatelessWidget {
  const CenteredPhoneFrame({
    super.key,
    required this.child,
    this.preservePhoneWidth = false,
  });

  static const double maxContentWidth = 460;
  final Widget child;
  final bool preservePhoneWidth;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final available = constraints.maxWidth;
        final width = preservePhoneWidth
            ? available
            : math.min(available, maxContentWidth);
        final gutter = (available - width) / 2;

        EdgeInsets insideFrame(EdgeInsets insets) => EdgeInsets.fromLTRB(
          math.max(0.0, insets.left - gutter),
          insets.top,
          math.max(0.0, insets.right - gutter),
          insets.bottom,
        );

        return ColoredBox(
          color: Theme.of(context).scaffoldBackgroundColor,
          child: Align(
            alignment: Alignment.topCenter,
            child: SizedBox(
              width: width,
              height: constraints.maxHeight,
              child: MediaQuery(
                data: width == available
                    ? media
                    : media.copyWith(
                        size: Size(width, media.size.height),
                        padding: insideFrame(media.padding),
                        viewPadding: insideFrame(media.viewPadding),
                        viewInsets: insideFrame(media.viewInsets),
                      ),
                child: child,
              ),
            ),
          ),
        );
      },
    );
  }
}
