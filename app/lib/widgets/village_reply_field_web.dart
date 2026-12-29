import 'dart:js_interop';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:web/web.dart' as web;

Widget? nativeReplyField({
  Key? key,
  required TextEditingController controller,
  required int maxLength,
  required int minLines,
  required int maxLines,
  required bool enabled,
  required ValueChanged<String>? onChanged,
  required InputDecoration decoration,
}) => defaultTargetPlatform == TargetPlatform.iOS
    ? _NativeReplyField(
        key: key,
        controller: controller,
        maxLength: maxLength,
        minLines: minLines,
        maxLines: maxLines,
        enabled: enabled,
        onChanged: onChanged,
        decoration: decoration,
      )
    : null;

/// Browser owns the editing buffer. Never assign textarea.value in response
/// to its own input/selection events: doing so resets the caret and interferes
/// with autocorrect, predictive text and IME composition.
class NativeReplyEditingBinding {
  NativeReplyEditingBinding(this.element, this.controller, this.onChanged) {
    element.value = controller.text;
    _input = ((web.Event _) => _read()).toJS;
    _select = ((web.Event _) => _read()).toJS;
    element.addEventListener('input', _input);
    element.addEventListener('select', _select);
    element.addEventListener('compositionend', _input);
    controller.addListener(_writeExternalChange);
  }

  final web.HTMLTextAreaElement element;
  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  late final JSFunction _input;
  late final JSFunction _select;

  void _read() {
    final text = element.value;
    final changed = text != controller.text;
    final selection = TextSelection(
      baseOffset: element.selectionStart ?? text.length,
      extentOffset: element.selectionEnd ?? text.length,
    );
    final value = TextEditingValue(text: text, selection: selection);
    if (controller.value != value) controller.value = value;
    if (changed) onChanged(text);
  }

  void _writeExternalChange() {
    final text = controller.text;
    if (element.value == text) return;
    // Only deliberate external changes (e.g. clearing after posting) write
    // back to the browser. Preserve the controller's valid selection.
    element.value = text;
    final selected = controller.selection;
    if (selected.isValid && selected.end <= text.length) {
      element.setSelectionRange(selected.start, selected.end);
    } else {
      element.setSelectionRange(text.length, text.length);
    }
  }

  void dispose() {
    controller.removeListener(_writeExternalChange);
    element.removeEventListener('input', _input);
    element.removeEventListener('select', _select);
    element.removeEventListener('compositionend', _input);
  }
}

class _NativeReplyField extends StatefulWidget {
  const _NativeReplyField({
    super.key,
    required this.controller,
    required this.maxLength,
    required this.minLines,
    required this.maxLines,
    required this.enabled,
    required this.onChanged,
    required this.decoration,
  });

  final TextEditingController controller;
  final int maxLength;
  final int minLines;
  final int maxLines;
  final bool enabled;
  final ValueChanged<String>? onChanged;
  final InputDecoration decoration;

  @override
  State<_NativeReplyField> createState() => _NativeReplyFieldState();
}

class _NativeReplyFieldState extends State<_NativeReplyField> {
  web.HTMLTextAreaElement? _element;
  NativeReplyEditingBinding? _binding;
  JSFunction? _focus;
  JSFunction? _blur;
  bool _focused = false;
  double? _height;
  late String _lastText;
  double _lineHeight = 24;
  double _fontSize = 16;

  @override
  void initState() {
    super.initState();
    _lastText = widget.controller.text;
    widget.controller.addListener(_controllerChanged);
  }

  void _controllerChanged() {
    if (!mounted || _lastText == widget.controller.text) return;
    _lastText = widget.controller.text;
    // Height is measured after the browser has accepted the edit.
    setState(() {
      if (_lastText.isEmpty) _height = null;
    });
  }

  void _measure() {
    final element = _element;
    if (element == null || !mounted || element.scrollHeight == 0) return;
    final min = _lineHeight * widget.minLines;
    final max = _lineHeight * widget.maxLines;
    final next = element.scrollHeight.toDouble().clamp(min, max).toDouble();
    if (next != (_height ?? min)) setState(() => _height = next);
  }

  void _attachBinding() {
    final element = _element;
    if (element == null) return;
    _binding?.dispose();
    _binding = NativeReplyEditingBinding(element, widget.controller, (text) {
      _measure();
      widget.onChanged?.call(text);
    });
  }

  void _configure() {
    final element = _element;
    if (element == null) return;
    final hint = widget.decoration.hintText ?? widget.decoration.labelText ?? 'Write a reply';
    if (element.disabled == widget.enabled) element.disabled = !widget.enabled;
    if (element.maxLength != widget.maxLength) element.maxLength = widget.maxLength;
    if (element.placeholder != hint) element.placeholder = hint;
    if (element.getAttribute('aria-label') != hint) element.setAttribute('aria-label', hint);
    void style(String name, String value) {
      if (element.style.getPropertyValue(name) != value) {
        element.style.setProperty(name, value);
      }
    }
    style('font-size', '${_fontSize}px');
    style('line-height', '${_lineHeight}px');
  }

  void _created(Object view) {
    if (!mounted) return;
    final element = view as web.HTMLTextAreaElement;
    _element = element;
    element
      ..setAttribute('autocapitalize', 'sentences')
      ..setAttribute('autocorrect', 'on')
      ..setAttribute('spellcheck', 'true')
      ..setAttribute('inputmode', 'text')
      ..setAttribute('enterkeyhint', 'enter');
    element.style
      ..setProperty('box-sizing', 'border-box')
      ..setProperty('width', '100%')
      ..setProperty('height', '100%')
      ..setProperty('margin', '0')
      ..setProperty('padding', '0')
      ..setProperty('border', '0')
      ..setProperty('outline', 'none')
      ..setProperty('background', 'transparent')
      ..setProperty('color', '#172019')
      ..setProperty('font-family', 'system-ui, sans-serif')
      ..setProperty('resize', 'none')
      ..setProperty('overflow-y', 'auto')
      ..setProperty('touch-action', 'auto')
      ..setProperty('-webkit-user-select', 'text')
      ..setProperty('user-select', 'text')
      ..setProperty('-webkit-touch-callout', 'default');
    _focus = ((web.Event _) {
      if (mounted) setState(() => _focused = true);
    }).toJS;
    _blur = ((web.Event _) {
      if (mounted) setState(() => _focused = false);
    }).toJS;
    element.addEventListener('focus', _focus);
    element.addEventListener('blur', _blur);
    _configure();
    _attachBinding();
  }

  @override
  void didUpdateWidget(covariant _NativeReplyField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_controllerChanged);
      widget.controller.addListener(_controllerChanged);
      _lastText = widget.controller.text;
      _attachBinding();
    }
    _configure();
  }

  @override
  void dispose() {
    widget.controller.removeListener(_controllerChanged);
    _binding?.dispose();
    _element?.removeEventListener('focus', _focus);
    _element?.removeEventListener('blur', _blur);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // At least 16px prevents Safari from zooming the page when typing.
    _fontSize = MediaQuery.textScalerOf(context).scale(16).clamp(16.0, 32.0).toDouble();
    _lineHeight = _fontSize * 1.5;
    _configure();
    final counter = widget.decoration.counterText ??
        '${widget.controller.text.length}/${widget.maxLength}';
    return InputDecorator(
      isFocused: _focused,
      isEmpty: widget.controller.text.isEmpty,
      decoration: widget.decoration.copyWith(
        enabled: widget.enabled,
        hintText: '',
        counterText: counter,
      ),
      child: SizedBox(
        height: (_height ?? _lineHeight * widget.minLines)
            .clamp(_lineHeight * widget.minLines, _lineHeight * widget.maxLines)
            .toDouble(),
        child: HtmlElementView.fromTagName(
          tagName: 'textarea',
          onElementCreated: _created,
        ),
      ),
    );
  }
}
