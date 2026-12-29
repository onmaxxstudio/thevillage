import 'package:flutter/material.dart';

/// Keep one Flutter text-input client on every platform. A separate DOM
/// textarea can compete with Flutter's keyboard handling on iOS.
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
  Widget build(BuildContext context) => TextField(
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
