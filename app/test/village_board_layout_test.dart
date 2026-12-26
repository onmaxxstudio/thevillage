import 'package:ask_the_village/widgets/village_board_layout.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const headerKey = ValueKey('test-fixed-controls');
  final board = find.byKey(const ValueKey('village-board-conversations'));

  Widget fixture() => MaterialApp(
    home: Scaffold(
      body: VillageBoardLayout(
        header: const SizedBox(
          key: headerKey, height: 170, child: Text('Search and filters'),
        ),
        itemCount: 30,
        itemBuilder: (_, i) => SizedBox(
          height: 96, child: Text('Conversation $i'),
        ),
        onRefresh: () async {},
      ),
    ),
  );

  testWidgets('search and filters stay still while conversations scroll',
      (tester) async {
    await tester.pumpWidget(fixture());
    final origin = tester.getTopLeft(find.byKey(headerKey));
    final first = tester.getTopLeft(find.text('Conversation 0'));
    await tester.drag(board, const Offset(0, -280));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.byKey(headerKey)), origin);
    expect(find.text('Conversation 0').evaluate().isEmpty ||
        tester.getTopLeft(find.text('Conversation 0')).dy < first.dy, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a short viewport retains scrollable board space',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 220);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(fixture());
    expect(tester.getSize(board).height, greaterThan(0));
    final origin = tester.getTopLeft(find.byKey(headerKey));
    await tester.drag(board, const Offset(0, -60));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.byKey(headerKey)), origin);
    expect(tester.takeException(), isNull);
  });
}
