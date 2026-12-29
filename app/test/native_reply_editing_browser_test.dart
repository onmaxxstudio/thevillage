@TestOn('browser')
library;

import 'package:ask_the_village/widgets/village_reply_field_web.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:web/web.dart' as web;

void main() {
  test('native editing preserves selection, replacement and surrounding text', () {
    final area = web.HTMLTextAreaElement();
    final controller = TextEditingController(text: 'First bad idea');
    final changes = <String>[];
    final binding = NativeReplyEditingBinding(area, controller, changes.add);
    addTearDown(() {
      binding.dispose();
      controller.dispose();
    });

    // Selecting and replacing a word must not rewrite the browser's editing
    // buffer, lose the selection or delete adjacent characters.
    area.setSelectionRange(6, 9);
    area.dispatchEvent(web.Event('select'));
    expect(controller.selection, const TextSelection(baseOffset: 6, extentOffset: 9));
    expect(area.selectionStart, 6);
    expect(area.selectionEnd, 9);
    expect(changes, isEmpty);

    area.setRangeText('good', 6, 9, 'end');
    area.dispatchEvent(web.Event('input'));
    expect(controller.text, 'First good idea');
    expect(area.value, 'First good idea');
    expect(area.selectionStart, 10);
    expect(area.selectionEnd, 10);

    // Middle-of-message deletion leaves unrelated words in place.
    area.setRangeText('', 6, 11, 'end');
    area.dispatchEvent(web.Event('input'));
    expect(controller.text, 'First idea');
    expect(area.selectionStart, 6);

    // IME / autocorrect can finish after input. Do not duplicate or undo it.
    area.setRangeText('great ', 6, 6, 'end');
    area.dispatchEvent(web.Event('input'));
    area.dispatchEvent(web.Event('compositionend'));
    expect(controller.text, 'First great idea');
    expect(changes, ['First good idea', 'First idea', 'First great idea']);
    expect(area.selectionStart, 12);

    // A successful submission may deliberately clear the field.
    controller.clear();
    expect(area.value, '');
    expect(area.selectionStart, 0);
  });
}
