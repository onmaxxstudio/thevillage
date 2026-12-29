import 'package:flutter/material.dart';

import 'village_reply_editor_stub.dart'
    if (dart.library.js_interop) 'village_reply_editor_web.dart' as browser;

/// Keep Flutter's standard input except for Safari conversation replies,
/// which can opt into an independently isolated browser editor.
class VillageReplyField extends StatelessWidget {
  const VillageReplyField({
    super.key,
    this.fieldKey,
    required this.controller,
    required this.maxLength,
    required this.maxLines,
    this.minLines,
    this.enabled = true,
    this.useSafariConversationEditor = false,
    this.onChanged,
    required this.decoration,
  });

  final Key? fieldKey;
  final TextEditingController controller;
  final int maxLength;
  final int maxLines;
  final int? minLines;
  final bool enabled;
  final bool useSafariConversationEditor;
  final ValueChanged<String>? onChanged;
  final InputDecoration decoration;

  @override
  Widget build(BuildContext context) {
    final standard = TextField(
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
    if (!useSafariConversationEditor) return standard;
    return browser.safariConversationEditor(
      fieldKey: fieldKey,
      controller: controller,
      maxLength: maxLength,
      minLines: minLines ?? maxLines,
      maxLines: maxLines,
      enabled: enabled,
      decoration: decoration,
      onChanged: onChanged,
      standard: standard,
    ) ?? standard;
  }
}
