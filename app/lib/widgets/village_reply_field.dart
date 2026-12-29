import 'package:flutter/material.dart';

import 'village_reply_field_stub.dart'
    if (dart.library.js_interop) 'village_reply_field_web.dart' as platform;

/// A normal Flutter field everywhere except iOS browsers, where a real web
/// textarea lets WebKit own the caret, selection handles and keyboard IME.
class VillageReplyField extends StatelessWidget {
  const VillageReplyField({
    super.key,
    this.fieldKey,
    required this.controller,
    required this.maxLength,
    required this.maxLines,
    this.minLines,
    this.enabled = true,
    this.onChanged,
    required this.decoration,
  });

  final Key? fieldKey;
  final TextEditingController controller;
  final int maxLength;
  final int maxLines;
  final int? minLines;
  final bool enabled;
  final ValueChanged<String>? onChanged;
  final InputDecoration decoration;

  @override
  Widget build(BuildContext context) =>
      platform.nativeReplyField(
        key: fieldKey,
        controller: controller,
        maxLength: maxLength,
        minLines: minLines ?? maxLines,
        maxLines: maxLines,
        enabled: enabled,
        onChanged: onChanged,
        decoration: decoration,
      ) ??
      TextField(
        key: fieldKey,
        controller: controller,
        enabled: enabled,
        minLines: minLines,
        maxLines: maxLines,
        maxLength: maxLength,
        keyboardType: TextInputType.multiline,
        textInputAction: TextInputAction.newline,
        textCapitalization: TextCapitalization.sentences,
        autocorrect: true,
        enableSuggestions: true,
        enableInteractiveSelection: true,
        onChanged: onChanged,
        decoration: decoration,
      );
}
