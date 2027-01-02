import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ask_the_village/widgets/planner_viewport.dart';
import 'package:ask_the_village/screens/life_experience_hosting.dart';
import 'package:ask_the_village/screens/community_hub_events_feed.dart';
import 'package:ask_the_village/services/admin_content_service.dart';

class _EditExperienceGateway implements LifeExperienceGateway {
  _EditExperienceGateway({required this.mine, required this.admin});
  final bool mine, admin;
  String? lastAction;
  String title = 'Community book club';
  ExperienceRow? lastFields;
  @override
  Future<ExperienceRow> call(String action, [ExperienceRow fields = const {}]) async {
    lastAction = action;
    lastFields = fields;
    final event = <String, dynamic>{
      'id': 'event-1', 'title': title,
      'description': 'Read together', 'category': 'bookClub',
      'scope': 'village', 'communityId': '', 'format': 'virtual',
      'startsAt': DateTime.now().add(const Duration(days: 3)).millisecondsSinceEpoch,
      'duration': 60, 'capacity': 4, 'count': 3, 'host': '@host',
      'status': 'published', 'official': false, 'mine': mine, 'joined': false,
      if (mine || admin) 'location': 'https://meet.example.com/private',
    };
    return {'admin': admin, 'upcoming': [event], 'mine': [], 'review': []};
  }
}

void main() {
  for (final inHub in [false, true]) {
  for (final role in ['host', 'administrator', 'other']) {
    testWidgets('${inHub ? 'Community Hub' : 'Life Together'} experience edit is limited to $role permissions', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final gateway = _EditExperienceGateway(mine: role == 'host', admin: role == 'administrator');
      final stream = Stream.value(const [ManagedContentItem(id: 'official-fixture', data: {
        'title': 'Official gathering fixture', 'description': 'An official event', 'community': 'Life Together',
      })]);
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: inHub
        ? CommunityHubEventsFeed(events: stream, gateway: gateway)
        : SingleChildScrollView(child: LifeExperienceHosting(gateway: gateway)),
      )));
      await tester.pumpAndSettle();
      expect(find.text('Community book club'), findsOneWidget);
      if (inHub) {
        expect(find.text('Official gathering fixture'), findsOneWidget);
        expect(find.byKey(const ValueKey('edit-official-event-official-fixture')), role == 'administrator' ? findsOneWidget : findsNothing);
      }
      final edit = find.byKey(const ValueKey('edit-experience-event-1'));
      if (role == 'other') {
        expect(edit, findsNothing);
        return;
      }
      expect(edit, findsOneWidget);
      await tester.ensureVisible(edit);
      await tester.pumpAndSettle();
      await tester.tap(edit);
      await tester.pumpAndSettle();
      expect(find.text('Edit experience'), findsOneWidget);
      expect(tester.widget<TextFormField>(find.byType(TextFormField).first).controller!.text, 'Community book club');
      await tester.enterText(find.byType(TextFormField).first, 'Updated book club');
      final safety = find.byType(CheckboxListTile);
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      final formScroll = find.descendant(of: find.byType(ListView), matching: find.byType(Scrollable)).first;
      await tester.scrollUntilVisible(safety, 250, scrollable: formScroll);
      await tester.ensureVisible(safety);
      await tester.pumpAndSettle();
      await tester.tap(safety);
      await tester.pumpAndSettle();
      expect(tester.widget<CheckboxListTile>(safety).value, isTrue);
      final save = find.text(role == 'administrator' ? 'Save changes' : 'Submit changes for approval');
      await tester.scrollUntilVisible(save, 120, scrollable: formScroll);
      await tester.ensureVisible(save);
      await tester.pumpAndSettle();
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(gateway.lastAction, 'edit');
      expect(gateway.lastFields?['id'], 'event-1');
      expect(gateway.lastFields?['title'], 'Updated book club');
      expect(gateway.lastFields?['capacity'], 4);
      expect(tester.takeException(), isNull);
    });
  }
  }
  testWidgets('Community Hub refreshes the same hosted event when revisited', (tester) async {
    final gateway = _EditExperienceGateway(mine: true, admin: false);
    final stream = Stream.value(const <ManagedContentItem>[]);
    Widget app(int revision) => MaterialApp(home: Scaffold(
      body: CommunityHubEventsFeed(events: stream, gateway: gateway, refreshToken: revision),
    ));
    await tester.pumpWidget(app(0));
    await tester.pumpAndSettle();
    expect(find.text('Community book club'), findsOneWidget);
    gateway.title = 'Renamed in Life Together';
    await tester.pumpWidget(app(1));
    await tester.pumpAndSettle();
    expect(find.text('Renamed in Life Together'), findsOneWidget);
    expect(find.text('Community book club'), findsNothing);
    expect(find.byKey(const ValueKey('edit-experience-event-1')), findsOneWidget);
  });
  testWidgets('community phone canvas fits the approved compact proportions', (tester) async {
    tester.view.physicalSize = const Size(393, 750);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    late Size canvas;
    await tester.pumpWidget(MaterialApp(home: PlannerViewport(
      scale: .75,
      child: Builder(builder: (context) {
        canvas = MediaQuery.sizeOf(context);
        return const SizedBox.expand();
      }),
    )));
    expect(canvas.width, 524);
    expect(canvas.height, 1000);
    expect(tester.takeException(), isNull);
  });
}
