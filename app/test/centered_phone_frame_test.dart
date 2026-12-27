import 'package:ask_the_village/widgets/village_responsive_layout.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const bodyKey = ValueKey('route-body');
const navKey = ValueKey('bottom-navigation');
const nextKey = ValueKey('next-route');

Widget testApp({required bool isPhone}) => MaterialApp(
  builder: (_, child) => VillageResponsiveLayout(
    isPhone: isPhone,
    child: child!,
  ),
  home: Builder(
    builder: (context) {
      final desktop = VillageResponsiveLayout.isDesktop(context);
      return Scaffold(
        body: Row(children: [
          if (desktop)
            VillageDesktopNavigation(
              selectedIndex: 0,
              onSelect: (_) {},
              onOpenMenu: () {},
            ),
          Expanded(
            child: SizedBox.expand(
              key: bodyKey,
              child: Column(children: [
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
              ]),
            ),
          ),
        ]),
        bottomNavigationBar: desktop
            ? null
            : const SizedBox(key: navKey, height: 52),
      );
    },
  ),
);

void main() {
  for (final size in [
    const Size(320, 640),
    const Size(390, 844),
    const Size(430, 932),
    const Size(844, 390),
    const Size(768, 1024),
    const Size(1024, 768),
    const Size(1440, 900),
  ]) {
    final phone = size.shortestSide <= 600;
    final desktop = !phone && size.width >= 1100;
    testWidgets('Adaptive navigation at $size', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      await tester.pumpWidget(testApp(isPhone: phone));
      final body = find.byKey(bodyKey);
      expect(tester.getSize(body).width, size.width - (desktop ? 208 : 0));
      expect(tester.getTopLeft(body).dx, desktop ? 208 : 0);
      expect(find.byType(VillageDesktopNavigation),
          desktop ? findsOneWidget : findsNothing);
      expect(find.byKey(navKey), desktop ? findsNothing : findsOneWidget);
      if (!desktop) {
        expect(tester.getSize(find.byKey(navKey)).width, size.width);
        expect(tester.getBottomLeft(find.byKey(navKey)).dy, size.height);
      }
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Desktop route reflows as browser zoom changes available width',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1440, 900);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(testApp(isPhone: false));
    await tester.tap(find.text('Open page'));
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byKey(nextKey)).width, 1440);
    tester.view.physicalSize = const Size(360, 450);
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byKey(nextKey)).width, 360);
    tester.view.physicalSize = const Size(1440, 900);
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byKey(nextKey)).width, 1440);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Grid columns adapt only on non-phone web layouts', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(768, 1024);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    Widget fixture(bool phone) => MaterialApp(
      builder: (_, child) => VillageResponsiveLayout(isPhone: phone, child: child!),
      home: Builder(builder: (context) => Text(
        '${VillageResponsiveLayout.homeColumns(context, 730)} / '
        '${VillageResponsiveLayout.communityColumns(context, 730)}',
      )),
    );
    await tester.pumpWidget(fixture(true));
    expect(find.text('2 / 2'), findsOneWidget);
    await tester.pumpWidget(fixture(false));
    expect(find.text('3 / 3'), findsOneWidget);
    tester.view.physicalSize = const Size(1440, 900);
    await tester.pumpWidget(MaterialApp(
      builder: (_, child) => VillageResponsiveLayout(isPhone: false, child: child!),
      home: Builder(builder: (context) => Text(
        '${VillageResponsiveLayout.homeColumns(context, 1100)} / '
        '${VillageResponsiveLayout.communityColumns(context, 1100)}',
      )),
    ));
    expect(find.text('4 / 4'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
