import 'package:ask_the_village/services/founding_village_promotion.dart';
import 'package:ask_the_village/services/daily_village_question_service.dart';
import 'package:ask_the_village/widgets/founding_village_banner.dart';
import 'package:ask_the_village/widgets/village_home_rotator.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  DateTime? ends(DateTime now, {bool registered = true, Map<String, dynamic>? config}) =>
      foundingVillageEnd(now: now, registered: registered, configuration: config);
  test('default dates honor Eastern time including DST', () {
    expect(ends(DateTime.utc(2026, 12, 31, 4, 59, 59)), isNull);
    expect(ends(DateTime.utc(2026, 12, 31, 5)), foundingVillageDefaultEnd);
    expect(ends(DateTime.utc(2027, 4, 1, 3, 59, 59)), foundingVillageDefaultEnd);
    expect(ends(DateTime.utc(2027, 4, 1, 4)), isNull);
    expect(ends(DateTime.utc(2027, 2, 1), registered: false), isNull);
  });
  test('server override controls expiration and invalid config fails closed', () {
    final customEnd = DateTime.utc(2027, 5, 1, 4);
    final config = {'endsAt': Timestamp.fromDate(customEnd)};
    expect(ends(DateTime.utc(2027, 4, 15), config: config), customEnd);
    expect(ends(customEnd, config: config), isNull);
    expect(ends(DateTime.utc(2027, 2, 1), config: {'endsAt': 'invalid'}), isNull);
  });
  testWidgets('banner fits narrow phone and contains no payment CTA', (tester) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(home: Scaffold(
      body: FoundingVillageBanner(end: foundingVillageDefaultEnd),
    )));
    expect(tester.takeException(), isNull);
    expect(find.text('Free access to Village Plus for 3 months'), findsOneWidget);
    expect(find.textContaining('No credit card'), findsOneWidget);
    expect(find.byType(FilledButton), findsNothing);
  });

  for (final width in [320.0, 390.0, 1100.0]) {
    for (final scale in [1.0, 2.0]) {
      testWidgets('complimentary carousel remains compact and rotates at $width / $scale',
          (tester) async {
        tester.view.physicalSize = Size(width, 1400);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: Scaffold(body: SingleChildScrollView(
            child: VillageHomeRotator(
              isPlusMember: width == 1100 || scale == 2,
              promotionalEnd: foundingVillageDefaultEnd,
              questionStream: Stream.value([
                VillageQuestionSummary(id: 'legacy-id', question: 'What helps you grow?',
                  publishAt: DateTime.utc(2026, 12, 30, 5)),
              ]),
            ),
          )),
        ));
        await tester.pump();
        final slide = find.byKey(const ValueKey('village-plus-carousel-slide'));
        expect(tester.widget<Opacity>(slide).opacity, 0);
        final initial = tester.getSize(find.byType(VillageHomeRotator));
        expect(find.text('The Village Question'), findsOneWidget);
        expect(find.text('What helps you grow?'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pump(const Duration(seconds: 15));
        expect(tester.widget<Opacity>(slide).opacity, 1);
        expect(find.text('Free access to Village Plus for 3 months'), findsOneWidget);
        expect(find.text('Explore Village Plus'), findsOneWidget);
        expect(find.textContaining('March 31, 2027'), findsOneWidget);
        expect(tester.getSize(find.byType(VillageHomeRotator)), initial);
        expect(tester.takeException(), isNull);
        await tester.pump(const Duration(seconds: 15));
        expect(tester.widget<Opacity>(slide).opacity, 0);
        expect(find.text('What helps you grow?'), findsOneWidget);
        await tester.pumpWidget(const SizedBox.shrink());
      });
    }
  }
}
