import 'package:ask_the_village/widgets/centered_phone_frame.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const bodyKey = ValueKey('route-body');
const navKey = ValueKey('bottom-navigation');
const nextKey = ValueKey('next-route');
const mediaWidthKey = ValueKey('media-width');

Widget testApp({bool preservePhoneWidth = false}) => MaterialApp(
  builder: (_, child) => CenteredPhoneFrame(
    preservePhoneWidth: preservePhoneWidth,
    child: child!,
  ),
  home: Scaffold(
    body: Builder(
      builder: (context) => SizedBox.expand(
        key: bodyKey,
        child: Column(
          children: [
            Text('${MediaQuery.sizeOf(context).width}', key: mediaWidthKey),
            TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const Scaffold(
                    body: SizedBox.expand(key: nextKey),
                  ),
                ),
              ),
              child: const Text('Open page'),
            ),
          ],
        ),
      ),
    ),
    bottomNavigationBar: const SizedBox(key: navKey, height: 52),
  ),
);

void main() {
  for (final size in [
    const Size(320, 640),
    const Size(390, 844),
    const Size(430, 932),
    const Size(768, 1024),
    const Size(1024, 768),
    const Size(1440, 900),
  ]) {
    testWidgets('Phone frame and navigation at $size', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      await tester.pumpWidget(testApp());

      final expected = size.width > 460 ? 460.0 : size.width;
      final body = find.byKey(bodyKey);
      final nav = find.byKey(navKey);
      expect(tester.getSize(body).width, expected);
      expect(tester.getSize(nav).width, expected);
      expect(tester.getTopLeft(body).dx, (size.width - expected) / 2);
      expect(tester.getTopLeft(nav).dx, (size.width - expected) / 2);
      expect(find.text('$expected'), findsOneWidget);
      expect(tester.getBottomLeft(nav).dy, size.height);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Physical phone landscape preserves existing view', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(844, 390);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(testApp(preservePhoneWidth: true));
    expect(tester.getSize(find.byKey(bodyKey)).width, 844);
    expect(tester.getTopLeft(find.byKey(bodyKey)).dx, 0);
  });

  testWidgets('Nested route stays centered and reflows on browser zoom', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1440, 900);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(testApp());
    await tester.tap(find.text('Open page'));
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byKey(nextKey)).width, 460);

    // Browser zoom may reduce the available CSS viewport width.
    tester.view.physicalSize = const Size(360, 450);
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byKey(nextKey)).width, 360);
    expect(tester.getTopLeft(find.byKey(nextKey)).dx, 0);
    expect(tester.takeException(), isNull);
  });
}
