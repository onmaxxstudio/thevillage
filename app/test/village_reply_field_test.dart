import 'package:ask_the_village/widgets/village_conversation_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('editing in the middle retains the draft and caret across refreshes',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 740);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    late VoidCallback refresh;
    String? submitted;
    await tester.pumpWidget(MaterialApp(home: VillageConversationPage(
      currentHandle: '@Neighbor',
      discussionBuilder: (_, callback) {
        refresh = callback;
        return const Text('A Village question');
      },
      onSubmit: (text, anonymous) async {
        submitted = text;
        return 'Please try again.';
      },
    )));
    final field = find.byKey(const ValueKey('conversation-reply-field'));
    await tester.enterText(field, 'This bad word stays');
    final controller = tester.widget<TextField>(field).controller!;
    tester.testTextInput.updateEditingValue(const TextEditingValue(
      text: 'This bad word stays',
      selection: TextSelection(baseOffset: 5, extentOffset: 8),
    ));
    await tester.pump();
    refresh();
    await tester.pump();
    expect(controller.selection, const TextSelection(baseOffset: 5, extentOffset: 8));

    tester.testTextInput.updateEditingValue(const TextEditingValue(
      text: 'This good word stays',
      selection: TextSelection.collapsed(offset: 9),
    ));
    await tester.pump();
    refresh();
    await tester.pump();
    expect(controller.text, 'This good word stays');
    expect(controller.selection, const TextSelection.collapsed(offset: 9));

    await tester.tap(find.text('Post as @Neighbor'));
    await tester.pumpAndSettle();
    expect(submitted, 'This good word stays');
    expect(controller.text, 'This good word stays');
    expect(tester.takeException(), isNull);
  });
}
