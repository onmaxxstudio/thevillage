import 'package:ask_the_village/widgets/village_conversation_page.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('iOS reply uses Flutter input and accepts spaces and corrections',
      (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    try {
      await tester.pumpWidget(MaterialApp(home: VillageConversationPage(
        currentHandle: '@Neighbor',
        discussionBuilder: (_, refresh) => const Text('A Village question'),
        onSubmit: (_, _) async => null,
      )));
      final field = find.byKey(const ValueKey('conversation-reply-field'));
      expect(field, findsOneWidget);
      final textField = tester.widget<TextField>(field);
      expect(textField.enableInteractiveSelection, isTrue);
      await tester.enterText(field, 'One');
      for (final value in ['One ', 'One t', 'One two', 'One two ']) {
        tester.testTextInput.updateEditingValue(TextEditingValue(
          text: value,
          selection: TextSelection.collapsed(offset: value.length),
        ));
        await tester.pump();
        expect(textField.controller!.text, value);
        expect(textField.controller!.selection.baseOffset, value.length);
      }
      tester.testTextInput.updateEditingValue(const TextEditingValue(
        text: 'One two ',
        selection: TextSelection(baseOffset: 4, extentOffset: 7),
      ));
      await tester.pump();
      tester.testTextInput.updateEditingValue(const TextEditingValue(
        text: 'One three ',
        selection: TextSelection.collapsed(offset: 9),
      ));
      await tester.pump();
      expect(textField.controller!.text, 'One three ');
      expect(tester.takeException(), isNull);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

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
