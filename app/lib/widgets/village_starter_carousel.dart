import 'dart:async';

import 'package:flutter/material.dart';

import '../data/village_starters.dart';

/// A compact, swipeable row of prompts, with a fresh 15-second dwell after
/// each manual interaction. The rest of the Village feed remains scrollable.
class VillageStarterCarousel extends StatefulWidget {
  const VillageStarterCarousel({
    super.key,
    required this.starters,
    required this.questionStyle,
    required this.actionLabel,
    required this.onOpen,
    this.enabled = true,
    this.active = true,
  });

  final List<VillageStarter> starters;
  final TextStyle questionStyle;
  final String Function(VillageStarter) actionLabel;
  final Future<void> Function(VillageStarter) onOpen;
  final bool enabled;
  final bool active;

  @override
  State<VillageStarterCarousel> createState() => _VillageStarterCarouselState();
}

class _VillageStarterCarouselState extends State<VillageStarterCarousel>
    with WidgetsBindingObserver {
  static const _sage = Color(0xFF355C3B);
  static const _line = Color(0xFFE3D8C9);
  final _pages = PageController();
  final _pointers = <int>{};
  Timer? _timer;
  int _index = 0;
  bool _hovered = false;
  bool _focused = false;
  bool _opening = false;
  bool _dragging = false;
  bool _foreground = true;
  bool _routeActive = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final state = WidgetsBinding.instance.lifecycleState;
    _foreground = state == null || state == AppLifecycleState.resumed;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _routeActive = TickerMode.of(context) &&
        (ModalRoute.of(context)?.isCurrent ?? true);
    _restart();
  }

  @override
  void didUpdateWidget(covariant VillageStarterCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active != widget.active || oldWidget.enabled != widget.enabled ||
        oldWidget.starters.length != widget.starters.length) {
      if (_index >= widget.starters.length) _index = 0;
      _restart();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _restart();
  }

  void _restart() {
    _timer?.cancel();
    if (!mounted || !widget.active || !widget.enabled || !_foreground ||
        !_routeActive || widget.starters.length < 2 || _opening ||
        _hovered || _focused || _dragging || _pointers.isNotEmpty) return;
    _timer = Timer(const Duration(seconds: 15), () {
      if (!mounted || !_pages.hasClients) return;
      if (_index == widget.starters.length - 1) {
        _pages.jumpToPage(0);
      } else {
        _pages.animateToPage(_index + 1,
          duration: const Duration(milliseconds: 300), curve: Curves.easeInOut);
      }
      _restart();
    });
  }

  void _goTo(int index) {
    if (_pages.hasClients && index != _index) {
      _pages.animateToPage(index,
        duration: const Duration(milliseconds: 300), curve: Curves.easeInOut);
    }
    _restart();
  }

  Future<void> _open(VillageStarter starter) async {
    if (!widget.enabled || _opening) return;
    setState(() => _opening = true);
    _restart();
    try {
      await widget.onOpen(starter);
    } finally {
      if (mounted) {
        setState(() => _opening = false);
        _restart();
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _pages.dispose();
    super.dispose();
  }

  double _textHeight(BuildContext context, String text, TextStyle style, double width) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      locale: Localizations.maybeLocaleOf(context),
    )..layout(maxWidth: width);
    final height = painter.height;
    painter.dispose();
    return height;
  }

  @override
  Widget build(BuildContext context) {
    if (widget.starters.isEmpty) return const SizedBox.shrink();
    final defaultStyle = DefaultTextStyle.of(context).style;
    final categoryStyle = defaultStyle.merge(const TextStyle(
      color: _sage, fontSize: 12, height: 1.2, fontWeight: FontWeight.w700,
    ));
    final questionStyle = defaultStyle.merge(widget.questionStyle);
    final actionStyle = defaultStyle.merge(const TextStyle(
      color: _sage, fontSize: 12.5, height: 1.2, fontWeight: FontWeight.w600,
    ));
    return MouseRegion(
      onEnter: (_) { _hovered = true; _restart(); },
      onExit: (_) { _hovered = false; _restart(); },
      child: Focus(
        onFocusChange: (focused) { _focused = focused; _restart(); },
        child: Listener(
          onPointerDown: (event) { _pointers.add(event.pointer); _restart(); },
          onPointerUp: (event) { _pointers.remove(event.pointer); _restart(); },
          onPointerCancel: (event) { _pointers.remove(event.pointer); _restart(); },
          child: LayoutBuilder(
            builder: (context, constraints) {
              final textWidth = (constraints.maxWidth - 26).clamp(1.0, double.infinity).toDouble();
              double height = 0;
              for (final starter in widget.starters) {
                final measured = 28 +
                    _textHeight(context, starter.category, categoryStyle, textWidth) +
                    _textHeight(context, starter.question, questionStyle, textWidth) +
                    _textHeight(context, widget.actionLabel(starter), actionStyle, textWidth);
                if (measured > height) height = measured;
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Text('Conversation starters', style: TextStyle(
                          color: _sage, fontSize: 14, fontWeight: FontWeight.w700,
                        )),
                      ),
                      if (widget.starters.length > 1)
                        for (var i = 0; i < widget.starters.length; i++)
                          Semantics(
                            button: true,
                            selected: _index == i,
                            label: 'Starter ${i + 1} of ${widget.starters.length}',
                            child: InkWell(
                              key: ValueKey('starter-dot-$i'),
                              borderRadius: BorderRadius.circular(18),
                              onTap: () => _goTo(i),
                              child: SizedBox(
                                width: 30,
                                height: 34,
                                child: Center(
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 150),
                                    width: _index == i ? 17 : 7,
                                    height: 7,
                                    decoration: BoxDecoration(
                                      color: _index == i ? _sage : const Color(0xFFB7BEAD),
                                      borderRadius: BorderRadius.circular(5),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  SizedBox(
                    height: height.ceilToDouble() + 6,
                    child: NotificationListener<ScrollNotification>(
                      onNotification: (notification) {
                        if (notification is ScrollStartNotification && notification.dragDetails != null) {
                          _dragging = true;
                          _restart();
                        } else if (notification is ScrollEndNotification) {
                          _dragging = false;
                          _restart();
                        }
                        return false;
                      },
                      child: PageView.builder(
                        key: const ValueKey('village-starter-pages'),
                        controller: _pages,
                        itemCount: widget.starters.length,
                        onPageChanged: (index) {
                          setState(() => _index = index);
                          _restart();
                        },
                        itemBuilder: (context, index) {
                          final starter = widget.starters[index];
                          final shape = RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(13),
                            side: const BorderSide(color: _line),
                          );
                          return Material(
                            color: const Color(0xFFF1F1E7),
                            shape: shape,
                            child: InkWell(
                              customBorder: shape,
                              onTap: !widget.enabled || _opening ? null : () => _open(starter),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(starter.category, style: categoryStyle),
                                    const SizedBox(height: 4),
                                    Text(starter.question, style: questionStyle),
                                    const SizedBox(height: 6),
                                    Text(widget.actionLabel(starter), style: actionStyle),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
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
}
