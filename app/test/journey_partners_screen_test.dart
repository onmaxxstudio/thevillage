import 'package:ask_the_village/screens/journey_partners_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeJourneyApi implements JourneyPartnerGateway {
  FakeJourneyApi({this.lifeReady = false});
  final bool lifeReady;
  Map<String,dynamic>? enrollment;
  bool active = false;
  bool invited = false;
  final requests = <String>[];
  Map<String,dynamic> get home => {
    if (lifeReady) 'lifeTogetherVersion': 1,
    'profile': active ? {'active': true, 'topic': 'Personal growth', 'rhythm': 'Weekly check-ins'} : null,
    'rooms': invited ? [{'id':'fake_id', 'topic':'Personal growth','status':'pending','incoming':false}] : [],
  };
  @override
  Future<Map<String,dynamic>> call(String action, [Map<String,dynamic> fields = const {}]) async {
    requests.add(action);
    switch(action) {
      case 'home': return home;
      case 'enroll': enrollment = fields; active = true; return home;
      case 'search': return {'candidates': [{'alias':'fake_alias','topic':'Personal growth','rhythm':'Weekly check-ins', if (lifeReady) ...{'mode':'group','goal':'Read together'}}]};
      case 'request': invited = true; return home;
      default: return home;
    }
  }
}

void main() {
  testWidgets('Life Together posts a group request and invites through existing gateway', (tester) async {
    final api = FakeJourneyApi(lifeReady: true);
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(home: JourneyPartnersScreen(gateway: api)));
    await tester.pumpAndSettle();
    Future<void> tapText(String label) async {
      final finder = find.text(label);
      await tester.scrollUntilVisible(finder, 150, scrollable: find.byType(Scrollable).first);
      await tester.ensureVisible(finder);
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }
    await tapText('Post a request');
    await tester.enterText(find.byType(TextField).first, 'Build a reading habit');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tapText('Small group (up to 5)');
    await tapText('Personal growth');
    await tapText('Weekly check-ins');
    await tapText('I am 18 or older and want to join the anonymous directory.');
    await tapText('Publish request');
    expect(api.enrollment?['mode'], 'group');
    expect(api.enrollment?['goal'], 'Build a reading habit');
    await tapText('Find matching partners');
    await tapText('Request to join');
    expect(api.invited, isTrue);
    expect(tester.takeException(), isNull);
  });
  for (final width in [320.0, 390.0, 768.0, 1440.0]) {
    testWidgets('anonymous journey discovery uses dedicated pages at width $width', (tester) async {
      final api = FakeJourneyApi();
      tester.view.physicalSize = Size(width, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(MaterialApp(home: JourneyPartnersScreen(gateway: api)));
      await tester.pumpAndSettle();
      Future<void> tapText(String text) async {
        final finder = find.text(text);
        await tester.scrollUntilVisible(finder, 150, scrollable: find.byType(Scrollable).first);
        await tester.pumpAndSettle();
        await tester.ensureVisible(finder);
        await tester.pumpAndSettle();
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }
      await tapText('Join anonymously');
      expect(find.text('Your journey'), findsOneWidget);
      expect(find.byType(BottomSheet), findsNothing);
      await tapText('Personal growth');
      await tapText('Weekly check-ins');
      await tapText('I am 18 or older and want to join the anonymous directory.');
      await tapText('Join anonymously');
      expect(api.active, isTrue);
      await tapText('Find matching partners');
      await tapText('Invite to journey');
      expect(api.invited, isTrue);
      expect(api.requests, containsAllInOrder(['enroll', 'search', 'request']));
      expect(tester.takeException(), isNull);
    });
  }
}
