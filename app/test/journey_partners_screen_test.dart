import 'package:ask_the_village/screens/journey_partners_screen.dart';
import 'package:ask_the_village/screens/life_experience_hosting.dart';
import 'package:ask_the_village/screens/life_together_screen.dart';
import 'package:ask_the_village/services/admin_content_service.dart';
import 'package:ask_the_village/widgets/home_typography.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:ask_the_village/widgets/village_tab_header.dart';
import 'package:ask_the_village/widgets/growth_reference_art.dart';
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

class FakeExperienceApi implements LifeExperienceGateway {
  bool joined = false;
  final bool admin;
  FakeExperienceApi({this.admin = false});
  @override
  Future<ExperienceRow> call(String action, [ExperienceRow fields = const {}]) async {
    if (action == 'join') joined = true;
    if (action == 'leave') joined = false;
    return {
      'version': 1, 'admin': admin, 'mine': [], 'review': [],
      'upcoming': [{
        'id': 'test_event', 'title': 'Sunday Book Club', 'description': 'Read together',
        'category': 'bookClub', 'scope': 'village', 'format': 'virtual',
        'startsAt': DateTime.now().add(const Duration(days: 2)).millisecondsSinceEpoch,
        'duration': 60, 'capacity': 5, 'count': joined ? 1 : 0,
        'host': '@host', 'status': 'published', 'official': false, 'mine': false,
        'joined': joined,
        if (joined) 'location': 'https://example.com/private',
      }],
    };
  }
}

class FakeDiscoveryApi implements LifeExperienceGateway {
  @override
  Future<ExperienceRow> call(String action, [ExperienceRow fields = const {}]) async => {
    'version': 1, 'admin': true, 'mine': [], 'review': [], 'upcoming': [],
  };
}

void main() {
  for (final width in [320.0, 390.0, 768.0, 1440.0]) {
    testWidgets('discovery leads Life Together at width $width', (tester) async {
      tester.view.physicalSize = Size(width, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(MaterialApp(home: LifeTogetherScreen(
        events: Stream<List<ManagedContentItem>>.value(const []), gateway: FakeDiscoveryApi(),
      )));
      await tester.pumpAndSettle();
      for (final label in ['Life is better together.', 'Find your people. Make memories.',
        'Journey Partners', 'Host an experience', 'View all']) {
        expect(find.text(label), findsOneWidget);
      }
      expect(find.text('Village Gatherings'), findsWidgets);
      expect(find.byType(VillageTabHeader), findsOneWidget);
      expect(find.byType(GrowthLeafSprig), findsNWidgets(2));
      expect(find.text('Ask the Village'), findsOneWidget);
      expect(find.byTooltip('Back'), findsOneWidget);
      expect(find.byTooltip('Notifications'), findsOneWidget);
      expect(tester.getTopLeft(find.text('Find your kind of together')).dy,
        lessThan(tester.getTopLeft(find.text('Happening in the Village')).dy));
      expect(tester.getTopLeft(find.text('Happening in the Village')).dy,
        lessThan(tester.getTopLeft(find.text('More ways to connect')).dy));
      final searchField = find.byKey(const ValueKey('life-experience-search'));
      expect(searchField, findsOneWidget);
      final slot = find.byKey(const ValueKey('life-experience-search-slot'));
      final oldButton = find.descendant(of: slot, matching: find.byWidgetPredicate((widget) => widget is FilledButton));
      expect(tester.getRect(slot), tester.getRect(oldButton));
      expect(tester.getTopLeft(searchField).dy,
        lessThan(tester.getTopLeft(find.text('Find your kind of together')).dy));
      final typography = HomeCardTypography.forNativeOverview(
        tester.element(find.text('Find your kind of together')));
      for (final label in ['Find your kind of together', 'More ways to connect',
        'Happening in the Village', 'Good things start with someone.']) {
        expect(tester.widget<Text>(find.text(label)).style!.fontSize,
          typography.title.fontSize, reason: 'Match Home typography for $label');
      }
      for (final photo in ['book', 'watch', 'meet', 'activity', 'gather']) {
        final title = find.byKey(ValueKey('life-card-title-$photo'));
        expect(title, findsOneWidget);
        final word = find.byKey(ValueKey('life-card-word-$photo-0'));
        expect(tester.widget<Text>(word).style!.fontSize, typography.title.fontSize);
        expect(tester.widget<Text>(find.byKey(ValueKey('life-card-description-$photo'))).style!.fontSize,
          typography.subtitle.fontSize);
      }
      final empty = find.text('No upcoming experiences yet. Be the person who brings the Village together.');
      expect(tester.widget<Text>(empty).style!.fontSize, typography.subtitle.fontSize);
      expect(empty, findsOneWidget);
      expect(find.text('Start something'), findsOneWidget);
      expect(find.text('Manage experiences'), findsOneWidget);
      expect(find.byTooltip('Refresh experiences'), findsNothing);
      await tester.ensureVisible(find.text('Manage experiences'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Manage experiences'));
      await tester.pumpAndSettle();
      expect(find.text('Manage experiences (0 pending)'), findsOneWidget);
      expect(find.text('Refresh experiences'), findsOneWidget);
      await tester.ensureVisible(find.text('Hide management'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Hide management'));
      await tester.pumpAndSettle();
      final carousel = find.byKey(const ValueKey('life-experiences-carousel'));
      await tester.ensureVisible(carousel);
      await tester.pumpAndSettle();
      final controller = tester.widget<SingleChildScrollView>(carousel).controller!;
      expect(controller.offset, closeTo(0, .01));
      await tester.drag(carousel, Offset(-tester.getSize(carousel).width * .8, 0));
      await tester.pumpAndSettle();
      expect(controller.offset, greaterThan(0));
      await tester.drag(carousel, Offset(tester.getSize(carousel).width * .8, 0));
      await tester.pumpAndSettle();
      expect(controller.offset, closeTo(0, .01));
      await tester.ensureVisible(find.text('View all'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('View all'));
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsOneWidget);
      final modalWatch = find.descendant(of: find.byType(BottomSheet),
        matching: find.text('Watch Parties'));
      await tester.ensureVisible(modalWatch);
      await tester.tap(modalWatch);
      await tester.pumpAndSettle();
      expect(find.textContaining('authorized streaming service'), findsOneWidget);
      expect(find.text('Show all'), findsOneWidget);
      await tester.ensureVisible(find.text('Host an experience'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Host an experience'));
      await tester.pumpAndSettle();
      expect(find.text('Experience name'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Publish experience'), 180,
        scrollable: find.byType(Scrollable).first);
      await tester.pumpAndSettle();
      expect(find.text('Publish experience'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  // Reproduce the phone screenshot (including a scrolled/selected card)
  // and verify that actual rendered words and descriptions remain inside.
  for (final width in [320.0, 375.0, 390.0, 430.0, 768.0, 1440.0]) {
    for (final scale in [1.0, 1.5]) {
      testWidgets('Life Together words never split or clip at $width / $scale', (tester) async {
        tester.view.physicalSize = Size(width, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: LifeTogetherScreen(
            events: Stream<List<ManagedContentItem>>.value(const []),
            gateway: FakeDiscoveryApi(),
          ),
        ));
        await tester.pumpAndSettle();
        final carousel = find.byKey(const ValueKey('life-experiences-carousel'));
        await tester.ensureVisible(carousel);
        await tester.pumpAndSettle();
        for (final photo in ['book', 'watch', 'meet', 'activity', 'gather']) {
          final card = find.byKey(ValueKey('life-card-$photo'));
          final title = find.byKey(ValueKey('life-card-title-$photo'));
          final description = find.byKey(ValueKey('life-card-description-$photo'));
          final cardRect = tester.getRect(card);
          final titleRect = tester.getRect(title);
          final descriptionRect = tester.getRect(description);
          expect(titleRect.left, greaterThanOrEqualTo(cardRect.left));
          expect(titleRect.right, lessThanOrEqualTo(cardRect.right));
          expect(descriptionRect.bottom, lessThanOrEqualTo(cardRect.bottom - 1),
            reason: 'Full description visible for $photo');
          // Each atomic word has a real one-line paragraph and remains
          // fully within the card. The full title stays available to readers.
          final words = find.descendant(of: title, matching: find.byType(Text));
          expect(words, findsWidgets);
          for (final word in words.evaluate()) {
            final wordFinder = find.byWidget(word.widget);
            final wordRect = tester.getRect(wordFinder);
            expect(wordRect.left, greaterThanOrEqualTo(cardRect.left));
            expect(wordRect.right, lessThanOrEqualTo(cardRect.right + .01));
            final label = (word.widget as Text).data!;
            final paragraph = tester.renderObject<RenderParagraph>(
              find.descendant(of: wordFinder, matching: find.byType(RichText)).first);
            final boxes = paragraph.getBoxesForSelection(TextSelection(
              baseOffset: 0, extentOffset: label.length));
            expect(boxes, isNotEmpty);
            expect(boxes.map((box) => box.top).toSet().length, 1,
              reason: 'Keep $label together on one line at $width / $scale');
          }
        }
        final controller = tester.widget<SingleChildScrollView>(carousel).controller!;
        controller.jumpTo(controller.position.maxScrollExtent);
        await tester.pumpAndSettle();
        final gather = find.byKey(const ValueKey('life-card-gather'));
        await tester.tap(gather);
        await tester.pumpAndSettle();
        expect(find.text('Show all'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }

  for (final width in [320.0, 390.0, 768.0, 1440.0]) {
    testWidgets('Life Together hosting and RSVP fit width $width', (tester) async {
      final api = FakeExperienceApi();
      tester.view.physicalSize = Size(width, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: SingleChildScrollView(
        child: LifeExperienceHosting(gateway: api, onFind: () {}),
      ))));
      await tester.pumpAndSettle();
      expect(find.text('Host an experience'), findsOneWidget);
      expect(find.text('Sunday Book Club'), findsOneWidget);
      expect(find.text('Open meeting link'), findsNothing);
      await tester.ensureVisible(find.text('RSVP'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('RSVP'));
      await tester.pumpAndSettle();
      expect(api.joined, true);
      expect(find.text('Open meeting link'), findsOneWidget);
      expect(find.text('Cancel RSVP'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets('experience search filters both sources and restores results when cleared', (tester) async {
    await tester.pumpWidget(MaterialApp(home: LifeTogetherScreen(
      events: Stream.value(const [
        ManagedContentItem(id: 'official', data: {
          'community': 'Life Together', 'experienceType': 'meetups',
          'title': 'Coffee with neighbors', 'description': 'An outdoor gathering',
          'dateTimeLabel': 'January 15', 'format': 'In person',
        }),
      ]),
      gateway: FakeExperienceApi(),
    )));
    await tester.pumpAndSettle();
    final search = find.byKey(const ValueKey('life-experience-search'));
    expect(find.text('Sunday Book Club'), findsOneWidget);
    expect(find.text('Coffee with neighbors'), findsOneWidget);
    await tester.enterText(search, 'VIRTUAL book');
    await tester.pumpAndSettle();
    expect(find.text('Sunday Book Club'), findsOneWidget);
    expect(find.text('Coffee with neighbors'), findsNothing);
    await tester.enterText(search, 'coffee');
    await tester.pumpAndSettle();
    expect(find.text('Sunday Book Club'), findsNothing);
    expect(find.text('Coffee with neighbors'), findsOneWidget);
    await tester.enterText(search, 'no matching activity');
    await tester.pumpAndSettle();
    expect(find.text('No experiences match your search.'), findsOneWidget);
    await tester.tap(find.byTooltip('Clear search'));
    await tester.pumpAndSettle();
    expect(find.text('Sunday Book Club'), findsOneWidget);
    expect(find.text('Coffee with neighbors'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('member hosting opens a dedicated creation form', (tester) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: SingleChildScrollView(
      child: LifeExperienceHosting(gateway: FakeExperienceApi()),
    ))));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Host an experience'));
    await tester.pumpAndSettle();
    expect(find.text('Experience name'), findsOneWidget);
    expect(find.text('Description'), findsOneWidget);
    expect(find.textContaining('moderator will review'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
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
      await tester.pumpAndSettle();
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

