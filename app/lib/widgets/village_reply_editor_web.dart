import 'dart:async';
import 'dart:js_interop';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:web/web.dart' as web;

bool get _appleTouchBrowser {
  final navigator = web.window.navigator;
  return RegExp(r'iPhone|iPad|iPod', caseSensitive: false)
          .hasMatch(navigator.userAgent) ||
      (navigator.platform == 'MacIntel' && navigator.maxTouchPoints > 1);
}

/// An iframe creates a separate browsing context. In contrast to a textarea
/// directly mounted inside Flutter's view, its native keyboard events do not
/// propagate into Flutter's keyboard shortcuts or pointer gesture recognizers.
Widget? safariConversationEditor({
  Key? fieldKey,
  required TextEditingController controller,
  required int maxLength,
  required int minLines,
  required int maxLines,
  required bool enabled,
  required InputDecoration decoration,
  required ValueChanged<String>? onChanged,
  required Widget standard,
}) => _appleTouchBrowser
    ? _SafariConversationEditor(
        fieldKey: fieldKey,
        controller: controller,
        maxLength: maxLength,
        minLines: minLines,
        maxLines: maxLines,
        enabled: enabled,
        decoration: decoration,
        onChanged: onChanged,
        standard: standard,
      )
    : null;

class _SafariConversationEditor extends StatefulWidget {
  const _SafariConversationEditor({
    required this.fieldKey,
    required this.controller,
    required this.maxLength,
    required this.minLines,
    required this.maxLines,
    required this.enabled,
    required this.decoration,
    required this.onChanged,
    required this.standard,
  });

  final Key? fieldKey;
  final TextEditingController controller;
  final int maxLength;
  final int minLines;
  final int maxLines;
  final bool enabled;
  final InputDecoration decoration;
  final ValueChanged<String>? onChanged;
  final Widget standard;

  @override
  State<_SafariConversationEditor> createState() =>
      _SafariConversationEditorState();
}

class _SafariConversationEditorState extends State<_SafariConversationEditor> {
  web.HTMLIFrameElement? _frame;
  web.HTMLTextAreaElement? _input;
  JSFunction? _load;
  JSFunction? _read;
  JSFunction? _focus;
  JSFunction? _blur;
  Timer? _loadTimeout;
  bool _useSafari = true;
  bool _ready = false;
  bool _focused = false;
  double _fontSize = 16;
  late String _lastText;

  @override
  void initState() {
    super.initState();
    _lastText = widget.controller.text;
    widget.controller.addListener(_syncController);
  }

  void _syncController() {
    final text = widget.controller.text;
    final input = _input;
    // Never rewrite an identical value, even for selection-only updates.
    // WebKit owns the editing buffer, native selection and IME.
    if (input != null && input.value != text) {
      input.value = text;
      final selection = widget.controller.selection;
      if (selection.isValid && selection.end <= text.length) {
        input.setSelectionRange(
          selection.start, selection.end,
          selection.baseOffset > selection.extentOffset ? 'backward' : 'forward',
        );
      } else {
        input.setSelectionRange(text.length, text.length);
      }
    }
    if (mounted && _lastText != text) {
      setState(() => _lastText = text);
    }
  }

  void _readInput() {
    final input = _input;
    if (input == null || !mounted) return;
    final text = input.value;
    final changed = widget.controller.text != text;
    final start = input.selectionStart ?? text.length;
    final end = input.selectionEnd ?? text.length;
    final backwards = input.selectionDirection == 'backward';
    final value = TextEditingValue(
      text: text,
      selection: TextSelection(
        baseOffset: backwards ? end : start,
        extentOffset: backwards ? start : end,
      ),
    );
    if (widget.controller.value != value) widget.controller.value = value;
    if (changed) widget.onChanged?.call(text);
  }

  void _configureInput() {
    final input = _input;
    if (input == null) return;
    final hint = widget.decoration.hintText ?? 'Reply with kindness…';
    if (input.disabled == widget.enabled) input.disabled = !widget.enabled;
    if (input.maxLength != widget.maxLength) input.maxLength = widget.maxLength;
    if (input.placeholder != hint) input.placeholder = hint;
    if (input.getAttribute('aria-label') != hint) {
      input.setAttribute('aria-label', hint);
    }
    final fontSize = '${_fontSize}px';
    if (input.style.getPropertyValue('font-size') != fontSize) {
      input.style.setProperty('font-size', fontSize);
      input.style.setProperty('line-height', '${_fontSize * 1.5}px');
    }
  }

  void _frameLoaded() {
    if (!mounted || !_useSafari) return;
    final node = _frame?.contentDocument?.getElementById('village-reply');
    // A newly created iframe may first load about:blank. Wait for the real
    // document, and fall back automatically if the local asset cannot load.
    if (node == null) return;
    _removeInputListeners();
    final input = node as web.HTMLTextAreaElement;
    _input = input;
    _read = ((web.Event _) => _readInput()).toJS;
    _focus = ((web.Event _) {
      if (mounted && !_focused) setState(() => _focused = true);
    }).toJS;
    _blur = ((web.Event _) {
      _readInput();
      if (mounted && _focused) setState(() => _focused = false);
    }).toJS;
    for (final event in ['input', 'select', 'compositionend', 'keyup']) {
      input.addEventListener(event, _read);
    }
    input.addEventListener('focus', _focus);
    input.addEventListener('blur', _blur);
    _configureInput();
    _syncController();
    _loadTimeout?.cancel();
    setState(() => _ready = true);
  }

  void _created(Object view) {
    if (!mounted || !_useSafari) return;
    final frame = view as web.HTMLIFrameElement;
    _frame = frame;
    frame
      ..title = 'Village reply editor'
      ..setAttribute('scrolling', 'no');
    frame.style
      ..setProperty('border', '0')
      ..setProperty('width', '100%')
      ..setProperty('height', '100%')
      ..setProperty('background', 'transparent')
      ..setProperty('display', 'block');
    _load = ((web.Event _) => _frameLoaded()).toJS;
    frame.addEventListener('load', _load);
    // Same-origin local asset; all input events remain in the iframe document.
    frame.src = 'reply-editor.html?v=1';
    _loadTimeout = Timer(const Duration(seconds: 5), () {
      if (mounted && !_ready) _switchEditor(false);
    });
  }

  void _removeInputListeners() {
    final input = _input;
    if (input == null) return;
    for (final event in ['input', 'select', 'compositionend', 'keyup']) {
      input.removeEventListener(event, _read);
    }
    input.removeEventListener('focus', _focus);
    input.removeEventListener('blur', _blur);
    _input = null;
    _read = null;
    _focus = null;
    _blur = null;
  }

  void _detachFrame() {
    _loadTimeout?.cancel();
    _removeInputListeners();
    _frame?.removeEventListener('load', _load);
    _frame = null;
    _load = null;
  }

  void _switchEditor(bool useSafari) {
    if (useSafari == _useSafari) return;
    if (!useSafari) {
      _readInput();
      _detachFrame();
    } else {
      FocusScope.of(context).unfocus();
    }
    setState(() {
      _useSafari = useSafari;
      _ready = false;
      _focused = false;
    });
  }

  @override
  void didUpdateWidget(covariant _SafariConversationEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_syncController);
      widget.controller.addListener(_syncController);
      _lastText = widget.controller.text;
      _syncController();
    }
    _configureInput();
  }

  @override
  void dispose() {
    widget.controller.removeListener(_syncController);
    _detachFrame();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Keep the native field at a stable physical size while typing; it scrolls
    // internally rather than shifting the cursor as the discussion reflows.
    _fontSize = math.max(16.0, MediaQuery.textScalerOf(context).scale(16));
    _configureInput();
    final counter = widget.decoration.counterText ??
        '${widget.controller.text.length}/${widget.maxLength}';
    final lineCount = math.min(widget.maxLines, math.max(widget.minLines, 3));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (_useSafari)
          InputDecorator(
            key: widget.fieldKey,
            isFocused: _focused,
            isEmpty: widget.controller.text.isEmpty,
            decoration: widget.decoration.copyWith(
              enabled: widget.enabled,
              hintText: '',
              counterText: counter,
            ),
            child: SizedBox(
              height: _fontSize * 1.5 * lineCount,
              child: HtmlElementView.fromTagName(
                tagName: 'iframe',
                onElementCreated: _created,
              ),
            ),
          )
        else
          widget.standard,
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            onPressed: widget.enabled ? () => _switchEditor(!_useSafari) : null,
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              minimumSize: const Size(0, 28),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              visualDensity: VisualDensity.compact,
              textStyle: const TextStyle(fontSize: 12),
            ),
            child: Text(_useSafari ? 'Use standard editor' : 'Use Safari editor'),
          ),
        ),
      ],
    );
  }
}
