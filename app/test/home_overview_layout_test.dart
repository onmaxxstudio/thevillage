import 'package:ask_the_village/widgets/village_awaits_banner.dart';
import 'package:ask_the_village/screens/life_together_screen.dart';
import 'package:ask_the_village/services/admin_content_service.dart';
import 'package:ask_the_village/widgets/home_overview_layout.dart';
import 'package:ask_the_village/widgets/home_typography.dart';
import 'package:ask_the_village/widgets/village_tab_header.dart';
import 'package:flutter/material.dart';
import 'package:ask_the_village/widgets/village_responsive_layout.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final width in [356.0, 732.0, 1064.0]) {
    testWidgets('Village Awaits keeps two roomy destinations and preserves the wide banner height at $width', (tester) async {
      tester.view.physicalSize = Size(width, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final taps = <String>[];
      await tester.pumpWidget(MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(size: Size(width, 900), textScaler: TextScaler.linear(1.22)),
          child: Scaffold(body: Align(alignment: Alignment.topCenter,
            child: VillageAwaitsBanner(
              onAsk: () => taps.add('Ask the Village'),
              onLifeTogether: () => taps.add('Life Together'),
            ),
          )),
        ),
      ));
      await tester.pump();
      for (final label in ['Ask the Village', 'Life Together']) {
        await tester.tap(find.text(label));
        expect(taps.last, label);
      }
      for (final label in ['Book Club', 'Watch Parties', 'Meetups', 'Journey Partners']) {
        expect(find.text(label), findsNothing);
      }
      if (width >= 440) {
        expect(tester.getSize(find.byKey(const ValueKey('village-awaits-banner'))).height, 184);
        for (final label in ['Ask the Village', 'Life Together']) {
          expect(tester.getSize(find.byKey(ValueKey('village-awaits-$label'))).height, 84);
        }
      }
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Life Together shortcut filters real published events', (tester) async {
    const book = ManagedContentItem(id: 'book', data: {
      'community': 'Life Together', 'experienceType': 'bookClub',
      'title': 'Reading together', 'description': 'Weekly discussion',
    });
    const watch = ManagedContentItem(id: 'watch', data: {
      'community': 'life_together', 'experienceType': 'watchParties', 'title': 'Movie night',
    });
    const unrelated = ManagedContentItem(id: 'other', data: {
      'community': 'Moms', 'experienceType': 'bookClub', 'title': 'Other community event',
    });
    await tester.pumpWidget(MaterialApp(home: LifeTogetherScreen(
      initialExperience: LifeExperience.bookClub,
      events: Stream.value([book, watch, unrelated]),
    )));
    await tester.pumpAndSettle();
    expect(find.text('Reading together'), findsOneWidget);
    expect(find.text('Movie night'), findsNothing);
    expect(find.text('Other community event'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  test('Life Together accepts legacy event community IDs without leaking unrelated events', () {
    expect(isLifeTogetherEvent(const ManagedContentItem(id: '1',
      data: {'community': 'admin_life_together'})), isTrue);
    expect(isLifeTogetherEvent(const ManagedContentItem(id: '2',
      data: {'community': 'Wellness'})), isFalse);
    expect(lifeExperienceFor(const ManagedContentItem(id: '3',
      data: {'experienceType': 'watchParties'})), LifeExperience.watchParties);
    expect(lifeExperienceFor(const ManagedContentItem(id: '4', data: {})),
      LifeExperience.gatherings);
  });

  Future<void> overview(
    WidgetTester tester,
    Size size, {
    double textScale = 1,
    VoidCallback? onTap,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(
            size: size,
            textScaler: TextScaler.linear(textScale),
          ),
          child: Scaffold(
            body: HomeOverviewLayout(
              header: const SizedBox(height: 90),
              sections: [
                const SizedBox(height: 220),
                const SizedBox(height: 124),
                const SizedBox(height: 184),
                GestureDetector(
                  key: const ValueKey('last-card'),
                behavior: HitTestBehavior.opaque,
                  onTap: onTap,
                  child: const SizedBox(width: double.infinity, height: 320),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  for (final size in [const Size(393, 700), const Size(430, 800)]) {
    testWidgets('Compact overview fills $size without a bottom gap', (
      tester,
    ) async {
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      var tapped = false;
      await overview(tester, size, onTap: () => tapped = true);
      final last = find.byKey(const ValueKey('last-card'));
      expect(tester.getTopRight(last).dx - tester.getTopLeft(last).dx, closeTo(size.width * 732 / 768, .1));
      expect(
        size.height - tester.getBottomLeft(last).dy,
        closeTo(12 * size.width / 768, .1),
      );
      await tester.tap(last);
      expect(tapped, isTrue);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Wide web overview uses the available width and reflows at zoom',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1440, 900);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    const key = ValueKey('wide-section');
    await tester.pumpWidget(MaterialApp(
      builder: (_, child) => VillageResponsiveLayout(isPhone: false, child: child!),
      home: const Scaffold(body: HomeOverviewLayout(
        expandWide: true,
        header: SizedBox(height: 50),
        sections: [SizedBox(key: key, height: 50, width: double.infinity)],
      )),
    ));
    expect(tester.getSize(find.byKey(key)).width, 1404);
    tester.view.physicalSize = const Size(390, 700);
    await tester.pumpAndSettle();
    // No synthetic 768px canvas: desktop zoom can actually enlarge the content.
    expect(tester.getSize(find.byKey(key)).width, 354);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Short screens scroll to the final card', (tester) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await overview(tester, const Size(320, 350));
    final scrollable = tester.state<ScrollableState>(find.byType(Scrollable));
    expect(scrollable.position.maxScrollExtent, greaterThan(0));
    await tester.drag(
      find.byType(SingleChildScrollView),
      const Offset(0, -600),
    );
    await tester.pumpAndSettle();
    expect(
      tester.getBottomLeft(find.byKey(const ValueKey('last-card'))).dy,
      lessThanOrEqualTo(350),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('Larger accessibility text keeps native width and scrolls', (
    tester,
  ) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await overview(tester, const Size(393, 700), textScale: 2);
    expect(tester.getSize(find.byKey(const ValueKey('last-card'))).width, 357);
    expect(
      tester
          .state<ScrollableState>(find.byType(Scrollable))
          .position
          .maxScrollExtent,
      greaterThan(0),
    );
    expect(tester.takeException(), isNull);
  });
  testWidgets('Shared overview supports readable text without scaling geometry', (tester) async {
    tester.view.physicalSize = const Size(393, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    Future<double> visibleTextHeight(bool distribute, {double multiplier = 1}) async {
      await tester.pumpWidget(MaterialApp(home: Scaffold(
        body: HomeOverviewLayout(
          distributeSections: distribute,
          textScaleMultiplier: multiplier,
          header: const SizedBox(height: 30),
          sections: const [Text('Matching heading',
            key: ValueKey('heading'), style: TextStyle(fontSize: 19))],
        ),
      )));
      await tester.pump();
      final heading = find.byKey(const ValueKey('heading'));
      final paragraph = tester.renderObject(heading);
      return paragraph.paintBounds.height * paragraph.getTransformTo(null).storage[5];
    }

    final homeHeight = await visibleTextHeight(true);
    final circleHeight = await visibleTextHeight(false);
    expect(circleHeight, closeTo(homeHeight, .01));
    final readableHeight = await visibleTextHeight(false, multiplier: 1.45);
    expect(readableHeight, greaterThan(homeHeight * 1.3));
    expect(tester.takeException(), isNull);
  });


  testWidgets('Home and Circle use the same visible heading size on mobile', (tester) async {
    tester.view.physicalSize = const Size(393, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    Future<double> visibleHeight(int index, double multiplier) async {
      await tester.pumpWidget(MaterialApp(home: Scaffold(
        body: HomeTabTypography(
          tabIndex: index,
          child: HomeOverviewLayout(
            textScaleMultiplier: multiplier,
            header: const SizedBox(height: 30),
            sections: const [
              Text('Reference heading', key: ValueKey('scale-heading'), style: TextStyle(fontSize: 19)),
            ],
          ),
        ),
      )));
      final paragraph = tester.renderObject(find.byKey(const ValueKey('scale-heading')));
      return paragraph.paintBounds.height * paragraph.getTransformTo(null).storage[5];
    }
    final home = await visibleHeight(0, 1);
    final circle = await visibleHeight(1, 1.45);
    expect(circle, closeTo(home, .1));
    expect(tester.takeException(), isNull);
  });

  for (final width in [320.0, 393.0, 430.0]) {
    testWidgets('All five non-home tabs reduce mobile text without changing viewport at $width', (tester) async {
      tester.view.physicalSize = Size(width, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      for (final tab in [0, 1, 2, 3, 4, 5, 6]) {
        double? scale;
        Size? viewport;
        await tester.pumpWidget(MaterialApp(home: Scaffold(
          body: HomeTabTypography(tabIndex: tab, child: Builder(builder: (context) {
            scale = MediaQuery.textScalerOf(context).scale(16);
            viewport = MediaQuery.sizeOf(context);
            return const Text('Same tab layout', style: TextStyle(fontSize: 16));
          })),
        )));
        final reference = HomeTabTypography.referenceFactor(width);
        expect(scale, closeTo(16 * HomeTabTypography.tabFactor(tab, reference), .01));
        expect(viewport?.width, width);
        if (tab != 0 && tab != 2) expect(scale, lessThan(16));
        expect(tester.takeException(), isNull);
      }
    });
  }

  testWidgets('Tab normalization preserves larger accessibility text and desktop width', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 800);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    double? fontSize;
    Widget probe() => HomeTabTypography(tabIndex: 3, child: Builder(builder: (context) {
      fontSize = MediaQuery.textScalerOf(context).scale(16);
      return const Text('Accessible text');
    }));
    await tester.pumpWidget(MaterialApp(home: MediaQuery(
      data: const MediaQueryData(size: Size(390, 800), textScaler: TextScaler.linear(1.8)),
      child: Scaffold(body: probe()),
    )));
    expect(fontSize, closeTo(28.8, .01));
    await tester.pumpWidget(MaterialApp(
      builder: (_, child) => VillageResponsiveLayout(isPhone: false, child: child!),
      home: Scaffold(body: probe()),
    ));
    expect(fontSize, 16);
    expect(tester.takeException(), isNull);
  });


  for (final width in [390.0, 768.0, 1440.0]) {
    testWidgets('Native Circle uses Home visible text at $width', (tester) async {
      tester.view.physicalSize = Size(width, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      double renderedSize(Key key) {
        final paragraph = tester.renderObject(find.byKey(key));
        final context = tester.element(find.byKey(key));
        final widget = tester.widget<Text>(find.byKey(key));
        return MediaQuery.textScalerOf(context).scale(widget.style!.fontSize!) *
            paragraph.getTransformTo(null).storage[5];
      }
      const homeKey = ValueKey('home-parity');
      const circleKey = ValueKey('circle-parity');
      await tester.pumpWidget(MaterialApp(
        builder: (_, child) => VillageResponsiveLayout(isPhone: width < 600, child: child!),
        home: Scaffold(body: Builder(builder: (context) {
          final metrics = HomeOverviewTypography.of(context);
          return Column(children: [
            SizedBox(height: 200, child: HomeOverviewLayout(
              expandWide: true,
              header: const SizedBox(height: 10),
              sections: const [Text('Reference title', key: homeKey,
                style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700))],
            )),
            Text('Reference title', key: circleKey, style: TextStyle(
              fontSize: 19 * metrics.visibleFactor, fontWeight: FontWeight.w700)),
          ]);
        })),
      ));
      expect(renderedSize(circleKey), closeTo(renderedSize(homeKey), .01));
      expect(tester.takeException(), isNull);
    });
  }
  for (final width in [390.0, 768.0, 1440.0]) {
    testWidgets('Circle shares the branded root tab header at $width', (tester) async {
      tester.view.physicalSize = Size(width, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      Future<TextStyle> headerStyle(String title) async {
        await tester.pumpWidget(MaterialApp(
          builder: (_, child) => VillageResponsiveLayout(isPhone: width < 600, child: child!),
          home: Scaffold(body: VillageRootTabLayout(
            title: title,
            onMenu: () {},
            onNotifications: () {},
            child: const SizedBox(),
          )),
        ));
        expect(find.text('Ask the Village'), findsOneWidget);
        expect(find.byTooltip('Notifications'), findsOneWidget);
        expect(tester.takeException(), isNull);
        return tester.widget<Text>(find.text(title)).style!;
      }
      final reference = await headerStyle('Plan My Week');
      final circle = await headerStyle('My Circle');
      expect(circle, reference);
    });
  }
}
