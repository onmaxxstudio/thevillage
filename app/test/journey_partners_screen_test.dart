import 'package:ask_the_village/screens/journey_partners_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeJourneyApi implements JourneyPartnerGateway {
  bool active = false;
  bool invited = false;
  final requests = <String>[];
  Map<String,dynamic> get home => {
    'profile': active ? {'active': true, 'topic': 'Personal growth', 'rhythm': 'Weekly check-ins'} : null,
    'rooms': invited ? [{'id':'fake_id', 'topic':'Personal growth','status':'pending','incoming':false}] : [],
  };
  @override
  Future<Map<String,dynamic>> call(String action, [Map<String,dynamic> fields = const {}]) async {
    requests.add(action);
    switch(action) {
      case 'home': return home;
      case 'enroll': active = true; return home;
      case 'search': return {'candidates': [{'alias':'fake_alias','topic':'Personal growth','rhythm':'Weekly check-ins'}]};
      case 'request': invited = true; return home;
      default: return home;
    }
  }
}

void main() {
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
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }
      expect(find.text('Join anonymously'), findsOneWidget);
      await tapText('Join anonymously');
      expect(find.text('Your journey'), findsOneWidget);
      expect(find.byType(BottomSheet), findsNothing);
      await tapText('Personal growth');
      await tapText('Weekly check-ins');
      await tapText('I am 18 or older and want to join the anonymous directory.');
      await tapText('Join anonymously');
      expect(api.active, isTrue);
      await tapText('Find matching partners');
      expect(find.text('Anonymous Village member'), findsOneWidget);
      await tapText('Invite to journey');
      expect(api.invited, isTrue);
      expect(find.text('Your anonymous invitation was sent. A connection opens only after acceptance.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
