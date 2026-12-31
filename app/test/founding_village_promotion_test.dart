import 'package:ask_the_village/services/founding_village_promotion.dart';
import 'package:ask_the_village/widgets/founding_village_banner.dart';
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
}
