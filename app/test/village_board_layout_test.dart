import 'package:ask_the_village/widgets/village_board_layout.dart';
import 'package:ask_the_village/widgets/village_conversation_page.dart';
import 'package:ask_the_village/widgets/village_starter_carousel.dart';
import 'package:ask_the_village/data/village_starters.dart';
import 'package:ask_the_village/data/village_conversation_types.dart';
import 'package:flutter/material.dart';
import 'package:ask_the_village/widgets/village_social_navigation.dart';
import 'package:ask_the_village/screens/share_village_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ask_the_village/navigation/village_navigation_scope.dart';

void main() {
  testWidgets('Feed composer retains the app navigation bar and returns to the feed', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    int? selected;
    await tester.pumpWidget(MaterialApp(home: VillageNavigationScope(
      selectedIndex: 3,
      onSelect: (index) => selected = index,
      onOpenMenu: () {},
      child: Scaffold(
        body: Navigator(
          onGenerateRoute: (_) => MaterialPageRoute<void>(builder: (context) => Scaffold(
            body: Center(child: TextButton(
              onPressed: () => openShareVillageComposer(context),
              child: const Text('Open feed composer'),
            )),
          )),
        ),
        bottomNavigationBar: VillageSocialNavigation(
          selectedIndex: 3, onSelect: (index) => selected = index,
        ),
      ),
    )));
    await tester.tap(find.text('Open feed composer'));
    await tester.pumpAndSettle();
    expect(find.byType(ShareVillageScreen), findsOneWidget);
    expect(find.byType(VillageSocialNavigation), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('social-tab-0')));
    expect(selected, 0);
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.text('Open feed composer'), findsOneWidget);
    expect(find.byType(ShareVillageScreen), findsNothing);
    expect(tester.takeException(), isNull);
  });

  for (final width in [320.0, 390.0, 768.0]) {
    testWidgets('Root composer has centered intro and draft header at $width', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 844);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      var openedMenu = false;
      await tester.pumpWidget(MaterialApp(home: VillageNavigationScope(
        selectedIndex: 2,
        onSelect: (_) {},
        onOpenMenu: () => openedMenu = true,
        child: const ShareVillageScreen(rootTab: true),
      )));
      expect(find.byTooltip('Notifications'), findsNothing);
      expect(find.byIcon(Icons.arrow_back_rounded), findsNothing);
      expect(find.byTooltip('Draft options'), findsOneWidget);
      expect(tester.widget<Text>(find.text('What’s happening in your life?')).textAlign, TextAlign.center);
      expect(tester.widget<Text>(find.text('Share a story, ask a question, vent or get advice. Your village is here to listen.')).textAlign, TextAlign.center);
      await tester.tap(find.byTooltip('Menu'));
      expect(openedMenu, isTrue);
      await tester.enterText(find.byType(TextField).first, 'A draft I want to keep.');
      await tester.tap(find.byTooltip('Draft options'));
      await tester.pumpAndSettle();
      expect(find.text('Save draft'), findsOneWidget);
      expect(find.text('Restore draft'), findsOneWidget);
      expect(tester.widget<TextField>(find.byType(TextField).first).controller!.text, 'A draft I want to keep.');
      expect(tester.takeException(), isNull);
    });
  }

  for (final width in [320.0, 390.0, 768.0]) {
    for (final scale in [1.0, 1.8]) {
      testWidgets('Sort tabs share a baseline at $width and text scale $scale', (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, 800);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        const labels = ['For You', 'Latest', 'Trending', 'My Villages'];
        final compact = width < 600;
        var selected = labels.first;
        await tester.pumpWidget(MaterialApp(home: MediaQuery(
          data: MediaQueryData(size: Size(width, 800), textScaler: TextScaler.linear(scale)),
          child: Scaffold(body: Column(children: [
            StatefulBuilder(builder: (context, setState) => VillageFeedSortTabs(
              compact: compact,
              selected: selected,
              onSelected: (value) => setState(() => selected = value),
            )),
          ])),
        )));
        expect(find.byIcon(Icons.local_fire_department_rounded),
          compact ? findsOneWidget : findsNothing);

        for (final active in labels) {
          await tester.tap(find.text(active));
          await tester.pumpAndSettle();
          expect(selected, active);
          final first = tester.getRect(find.byKey(const ValueKey('village-sort-indicator-For You')));
          var right = first.left;
          for (final label in labels) {
            final indicator = find.byKey(ValueKey('village-sort-indicator-$label'));
            final rect = tester.getRect(indicator);
            expect(rect.top, closeTo(first.top, .01));
            expect(rect.bottom, closeTo(first.bottom, .01));
            expect(rect.left, closeTo(right, .01));
            expect(rect.height, closeTo(compact ? 2.5 : 3, .01));
            final decoration = tester.widget<Container>(indicator).decoration! as BoxDecoration;
            expect(decoration.color, label == active
              ? const Color(0xFF124723)
              : const Color(0xFFE3D8C9).withValues(alpha: .55));
            right = rect.right;
          }
          expect(right, closeTo(width, .01));
          expect(tester.takeException(), isNull);
        }
      });
    }
  }

  testWidgets('Ask feed title is upright and has no illustrated wordmark', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(body: VillageAskTitle()),
    ));
    final title = tester.widget<Text>(find.text('Ask'));
    expect(title.style?.fontStyle, FontStyle.normal);
    expect(title.style?.fontWeight, FontWeight.w700);
    expect(title.style?.fontSize, 34);
    expect(title.style?.color, const Color(0xFF124723));
    expect(find.byType(VillageWordmark), findsNothing);
    expect(tester.takeException(), isNull);
  });

  for (final width in [320.0, 390.0]) {
    testWidgets('Larger Ask title fits the unchanged mobile toolbar at $width', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 800);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      await tester.pumpWidget(MaterialApp(home: Scaffold(
        appBar: AppBar(
          toolbarHeight: 49,
          leadingWidth: 52,
          leading: const SizedBox(),
          centerTitle: true,
          title: const VillageAskTitle(),
          actions: [
            IconButton(onPressed: () {}, icon: const Icon(Icons.notifications_none)),
            IconButton(onPressed: () {}, icon: const Icon(Icons.search)),
          ],
        ),
      )));
      final toolbar = tester.getRect(find.byType(AppBar));
      final title = tester.getRect(find.byType(VillageAskTitle));
      expect(toolbar.height, 49);
      expect(title.top, greaterThanOrEqualTo(toolbar.top));
      expect(title.bottom, lessThanOrEqualTo(toolbar.bottom));
      expect(title.center.dx, closeTo(width / 2, 0.1));
      expect(tester.takeException(), isNull);
    });
  }

  for (final width in [320.0, 390.0, 430.0]) {
    testWidgets('all six feed filters fill the available row at $width', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 800);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      const labels = ['All', 'Women', 'Men', 'Moms', 'Dads', 'Filters'];
      String? selected;
      await tester.pumpWidget(MaterialApp(home: Scaffold(
        body: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: VillageFeedFilterRow(children: [
            for (final label in labels)
              InkWell(
                key: ValueKey('test-filter-$label'),
                onTap: () => selected = label,
                child: SizedBox(
                  height: 28,
                  child: FittedBox(fit: BoxFit.scaleDown, child: Text(label)),
                ),
              ),
          ]),
        ),
      )));
      final row = tester.getRect(find.byKey(const ValueKey('village-feed-filter-row')));
      var previousRight = row.left;
      for (var index = 0; index < labels.length; index++) {
        final label = labels[index];
        final button = find.byKey(ValueKey('test-filter-$label'));
        final bounds = tester.getRect(button);
        expect(bounds.left, closeTo(previousRight + (index == 0 ? 0 : 4), .01));
        expect(bounds.top, row.top);
        expect(bounds.right, lessThanOrEqualTo(row.right + .01));
        await tester.tap(button);
        expect(selected, label);
        previousRight = bounds.right;
      }
      expect(row.left, 10);
      expect(previousRight, closeTo(width - 10, .01));
      expect(tester.takeException(), isNull);
    });
  }

  for (final width in [320.0, 390.0, 430.0, 768.0]) {
    testWidgets('Six expanding Village tabs fit and navigate at $width', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 800);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      int selected = 3;
      await tester.pumpWidget(MaterialApp(home: StatefulBuilder(
        builder: (context, setState) => Scaffold(
          bottomNavigationBar: VillageSocialNavigation(
            selectedIndex: selected,
            onSelect: (value) => setState(() => selected = value),
          ),
        ),
      )));
      for (final destination in villageSocialDestinations) {
        final tab = find.byKey(ValueKey('social-tab-${destination.$1}'));
        expect(tab, findsOneWidget);
        await tester.tap(tab);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 80));
        expect(tester.takeException(), isNull);
        await tester.pumpAndSettle();
        expect(selected, destination.$1);
        expect(find.text(destination.$4), findsOneWidget);
        expect(tester.getSize(find.byType(VillageSocialNavigation)).height, lessThanOrEqualTo(55));
        for (final other in villageSocialDestinations) {
          final otherTab = find.byKey(ValueKey('social-tab-${other.$1}'));
          final bounds = tester.getRect(otherTab);
          expect(bounds.left, greaterThanOrEqualTo(0));
          expect(bounds.right, lessThanOrEqualTo(width + .01));
          expect(bounds.width, greaterThanOrEqualTo(43.99));
          expect(bounds.height, 54);
          if (other.$1 != destination.$1) {
            expect(find.text(other.$4), findsNothing);
          }
        }
        expect(tester.takeException(), isNull);
      }
    });
  }

  testWidgets('Expanding Village navigation fits larger accessibility text', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 740);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(MaterialApp(home: MediaQuery(
      data: const MediaQueryData(size: Size(320, 740), textScaler: TextScaler.linear(1.8)),
      child: Scaffold(
        bottomNavigationBar: VillageSocialNavigation(selectedIndex: 6, onSelect: (_) {}),
      ),
    )));
    expect(find.text('Plan My Week'), findsOneWidget);
    expect(find.byType(Tooltip), findsNWidgets(6));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Am I Wrong and anonymous sharing are available in the social composer', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(const MaterialApp(home: ShareVillageScreen()));
    expect(tester.widget<Text>(find.text('What’s happening in your life?')).textAlign, TextAlign.center);
    expect(tester.widget<Text>(find.text('Share a story, ask a question, vent or get advice. Your village is here to listen.')).textAlign, TextAlign.center);
    expect(find.byTooltip('Back'), findsOneWidget);
    expect(find.byTooltip('Draft options'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'I want to share a real moment from my day.');
    await tester.tap(find.text('Am I Wrong?'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.byType(SwitchListTile), 180, scrollable: find.byType(Scrollable).first);
    await tester.ensureVisible(find.byType(SwitchListTile));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(SwitchListTile));
    await tester.pumpAndSettle();
    expect(tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value, isTrue);
    final submit = find.widgetWithText(FilledButton, 'Share with the Village');
    await tester.scrollUntilVisible(submit, 180, scrollable: find.byType(Scrollable).first);
    await tester.ensureVisible(submit);
    await tester.pumpAndSettle();
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(find.text('Post Anonymously?'), findsOneWidget);
    expect(find.text('Yes, Post Anonymously'), findsOneWidget);
    expect(find.text('Post with My Name'), findsOneWidget);
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.byType(TextField), -180, scrollable: find.byType(Scrollable).first);
    expect(tester.widget<TextField>(find.byType(TextField).first).controller?.text, 'I want to share a real moment from my day.');
    expect(tester.takeException(), isNull);
  });

  for (final width in [320.0, 393.0]) {
    testWidgets('compact conversation type cards save height at $width', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 700);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      String? selected;
      await tester.pumpWidget(MaterialApp(home: Scaffold(
        body: VillageConversationTypeBar(
          types: villageConversationTypes,
          selectedType: 'Dear Diary',
          compact: true,
          onSelected: (type) => selected = type,
        ),
      )));
      final first = find.byKey(const ValueKey('village-type-Am I Wrong?'));
      final second = find.byKey(const ValueKey('village-type-Dear Diary'));
      expect(tester.getSize(first).height, 53);
      expect(tester.widget<Text>(find.text('Am I\nWrong?')).style?.fontSize, 12);
      expect(tester.getSize(second).height, 53);
      final fifth = find.byKey(const ValueKey('village-type-Celebrate with Me'));
      expect(tester.getRect(fifth).right, lessThanOrEqualTo(width + .01));
      expect(tester.getRect(fifth).left, greaterThan(0));
      await tester.tap(first);
      expect(selected, 'Am I Wrong?');
      await tester.drag(find.byKey(const ValueKey('village-conversation-types')), const Offset(-300, 0));
      await tester.pumpAndSettle();
      final last = find.byKey(const ValueKey('village-type-Let’s Discuss'));
      await tester.ensureVisible(last);
      await tester.pumpAndSettle();
      await tester.tap(last);
      expect(selected, 'Let’s Discuss');
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('preview preserves the headline and separate body', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold(
      body: VillagePostPreviewText(text: 'A real question?\n\nA personal story and more detail.'),
    )));
    final headline = tester.widget<Text>(find.text('A real question?'));
    final body = tester.widget<Text>(find.text('A personal story and more detail.'));
    expect(headline.style?.fontWeight, FontWeight.w600);
    expect(body.style?.fontWeight, isNull);
    expect(headline.style?.fontSize, 17);
    expect(body.style?.fontSize, 15);
    expect(tester.takeException(), isNull);
  });

  for (final width in [320.0, 390.0, 768.0]) {
    testWidgets('Readable Village feed text fits at $width', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 740);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      await tester.pumpWidget(MaterialApp(home: Scaffold(
        body: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: const [
              VillageFeedMasthead(),
              VillagePostPreviewText(text: 'How do you make time for yourself?\n\nA real conversation about boundaries and taking care of yourself.'),
              VillageReplyText(text: 'Remember that you deserve to rest too.'),
            ],
          ),
        ),
      )));
      await tester.pumpAndSettle();
      expect(tester.widget<Text>(find.text('Real people. Real life. Real conversations.')).style?.fontSize, 13);
      expect(tester.widget<Text>(find.text('How do you make time for yourself?')).style?.fontSize, 17);
      expect(tester.widget<Text>(find.text('A real conversation about boundaries and taking care of yourself.')).style?.fontSize, 15);
      expect(tester.widget<Text>(find.text('Remember that you deserve to rest too.')).style?.fontSize, 15);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('compact board reserves more than half of its height for conversations', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(393, 600);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(MaterialApp(home: Scaffold(
      body: VillageBoardLayout(
        compact: true,
        header: const SizedBox(height: 500, child: Text('Feed filters')),
        itemCount: 10,
        itemBuilder: (_, i) => SizedBox(height: 70, child: Text('Conversation $i')),
        onRefresh: () async {},
      ),
    )));
    expect(tester.getSize(find.byKey(const ValueKey('village-board-conversations'))).height, greaterThan(300));
    expect(find.text('Conversation 0'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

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

  testWidgets('Desktop topics stay visible and clickable while posts scroll',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1120, 800);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    String selected = 'Men';
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: VillageBoardLayout(
        header: const SizedBox(height: 80, child: Text('Search')),
        topicSidebar: VillageTopicBar(
          topics: const [('Men', Icons.male), ('Relationships & Dating', Icons.favorite_border)],
          selectedTopic: selected,
          vertical: true,
          onSelected: (value) => selected = value,
        ),
        itemCount: 30,
        itemBuilder: (_, i) => SizedBox(height: 96, child: Text('Post $i')),
        onRefresh: () async {},
      )),
    ));
    final topic = find.text('Relationships & Dating');
    final origin = tester.getTopLeft(topic);
    await tester.drag(board, const Offset(0, -280));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(topic), origin);
    await tester.tap(topic);
    expect(selected, 'Relationships & Dating');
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

  testWidgets('Village feed back arrow returns to the same community in its tab',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Navigator(
        onGenerateRoute: (_) => MaterialPageRoute<void>(
          builder: (directoryContext) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.of(directoryContext).push(
                MaterialPageRoute<void>(builder: (communityContext) => Scaffold(
                  appBar: AppBar(title: const Text('Moms community')),
                  body: TextButton(
                    onPressed: () => Navigator.of(communityContext).push(
                      MaterialPageRoute<void>(builder: (_) => Scaffold(
                        appBar: AppBar(
                          leading: const VillageFeedLeading(color: Colors.black),
                          title: const Text('The Village'),
                        ),
                        body: const Text('Moms discussion'),
                      )),
                    ),
                    child: const Text('Open conversation'),
                  ),
                )),
              ),
              child: const Text('Open Moms'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('Open Moms'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open conversation'));
    await tester.pumpAndSettle();
    expect(find.text('Moms discussion'), findsOneWidget);
    expect(find.byType(BackButton), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('Moms community'), findsOneWidget);
    expect(find.text('Open conversation'), findsOneWidget);
    expect(find.text('Moms discussion'), findsNothing);
  });

  testWidgets('root Village feed leaves room for the shell menu, not a back arrow',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Navigator(
        onGenerateRoute: (_) => MaterialPageRoute<void>(
          builder: (_) => Scaffold(
            appBar: AppBar(
              leading: const VillageFeedLeading(color: Colors.black),
              title: const Text('The Village'),
            ),
          ),
        ),
      ),
    ));
    expect(find.byType(BackButton), findsNothing);
    expect(find.byType(VillageFeedLeading), findsOneWidget);
  });

  test('Village replies allow up to 2,000 characters', () {
    expect(villageReplyMaxLength, 2000);
  });

  testWidgets('long replies expand and collapse without losing text',
      (tester) async {
    final message = List.filled(10, 'A thoughtful reply.').join('\n');
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SizedBox(width: 240, child: VillageReplyText(text: message)),
      ),
    ));
    expect(tester.widget<Text>(find.text(message)).maxLines, 4);
    expect(find.text('Read more'), findsOneWidget);
    await tester.tap(find.text('Read more'));
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(find.text(message)).maxLines, isNull);
    expect(find.text('Read less'), findsOneWidget);
    await tester.tap(find.text('Read less'));
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(find.text(message)).maxLines, 4);
    expect(find.text('Read more'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('short replies do not show an unnecessary expand button',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: SizedBox(width: 240, child: VillageReplyText(text: 'Thank you!')),
      ),
    ));
    expect(find.text('Thank you!'), findsOneWidget);
    expect(find.text('Read more'), findsNothing);
  });

  testWidgets('conversation opens as a page, keeps the reply composer, and returns',
      (tester) async {
    final replies = <String>[];
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: Builder(builder: (context) => TextButton(
        onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => VillageConversationPage(
            currentHandle: '@Neighbor',
            discussionBuilder: (_, refresh) => Column(children: [
              const Text('A thoughtful question?'),
              for (final reply in replies) Text(reply),
            ]),
            onSubmit: (text, anonymous) async {
              replies.add(text);
              return null;
            },
          ),
        )),
        child: const Text('Open question'),
      ))),
    ));
    await tester.tap(find.text('Open question'));
    await tester.pumpAndSettle();
    expect(find.byType(VillageConversationPage), findsOneWidget);
    expect(find.byType(BottomSheet), findsNothing);
    expect(find.text('A thoughtful question?'), findsOneWidget);
    final field = find.byKey(const ValueKey('conversation-reply-field'));
    expect(tester.widget<TextField>(field).maxLength, 2000);
    await tester.enterText(field, 'A kind response');
    await tester.tap(find.text('Post as @Neighbor'));
    await tester.pumpAndSettle();
    expect(find.byType(VillageConversationPage), findsOneWidget);
    expect(find.text('A kind response'), findsOneWidget);
    expect(tester.widget<TextField>(field).controller!.text, isEmpty);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('Open question'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('reply composer preserves a failed anonymous draft on a phone',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 740);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    bool? submittedAnonymously;
    await tester.pumpWidget(MaterialApp(
      home: VillageConversationPage(
        currentHandle: '@Neighbor',
        discussionBuilder: (_, refresh) => const Text('A question for the Village'),
        onSubmit: (text, anonymous) async {
          submittedAnonymously = anonymous;
          return 'Please try again.';
        },
      ),
    ));
    final field = find.byKey(const ValueKey('conversation-reply-field'));
    await tester.enterText(field, 'My private perspective');
    await tester.tap(find.byKey(const ValueKey('anonymous-reply-toggle')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Post Anonymous Reply'));
    await tester.pumpAndSettle();
    expect(submittedAnonymously, isTrue);
    expect(tester.widget<TextField>(field).controller!.text, 'My private perspective');
    expect(find.text('Please try again.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Village topics have room for their entire label on narrow screens',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 740);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    const topics = [
      ('All Topics', Icons.grid_view),
      ('Men', Icons.male),
      ('Women', Icons.female),
      ('Relationships & Dating', Icons.favorite_border),
    ];
    var selected = 'Men';
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: MediaQuery(
          data: const MediaQueryData(
            size: Size(390, 740),
            textScaler: TextScaler.linear(1.3),
          ),
          child: StatefulBuilder(
            builder: (_, setState) => VillageTopicBar(
              topics: topics,
              selectedTopic: selected,
              onSelected: (value) => setState(() => selected = value),
            ),
          ),
        ),
      ),
    ));
    for (final topic in topics) {
      final label = find.text(topic.$1);
      final chip = find.byKey(ValueKey('village-topic-${topic.$1}'));
      await tester.ensureVisible(chip);
      await tester.pumpAndSettle();
      final labelBounds = tester.getRect(label);
      final buttonBounds = tester.getRect(chip);
      expect(buttonBounds.right - labelBounds.right, greaterThanOrEqualTo(11));
      expect(labelBounds.left - buttonBounds.left, greaterThan(20));
      expect(tester.widget<Text>(label).overflow, TextOverflow.visible);
      expect(tester.widget<Text>(label).softWrap, isFalse);
    }
    await tester.ensureVisible(find.text('Women'));
    await tester.tap(find.text('Women'));
    await tester.pumpAndSettle();
    expect(selected, 'Women');
    expect(tester.takeException(), isNull);
  });

  test('starter prompts match selected topics and All Topics mixes categories', () {
    final today = DateTime.utc(2026, 12, 26);
    for (final category in villageStarters.map((s) => s.category).toSet()) {
      final selected = villageStartersForTopic(category, today);
      expect(selected.length, 3);
      expect(selected.every((s) => s.category == category), isTrue);
    }
    final all = villageStartersForTopic('All Topics', today);
    expect(all.length, 3);
    expect(all.map((s) => s.category).toSet().length, 3);
    final next = villageStartersForTopic('All Topics', today.add(const Duration(days: 1)));
    expect(next.map((s) => s.category).toSet(), isNot(all.map((s) => s.category).toSet()));
  });

  testWidgets('compact starter carousel rotates, pauses during touch, and supports swiping',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 740);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final starters = villageStartersForTopic('Men', DateTime.utc(2026, 12, 26));
    VillageStarter? opened;
    await tester.pumpWidget(MaterialApp(home: Scaffold(
      body: Column(children: [
        VillageStarterCarousel(
          starters: starters,
          questionStyle: const TextStyle(fontSize: 17.5, height: 1.25),
          actionLabel: (_) => 'Share a perspective',
          onOpen: (starter) async { opened = starter; },
        ),
        const Text('Real conversations'),
      ]),
    )));
    final pages = find.byKey(const ValueKey('village-starter-pages'));
    double? page() => tester.widget<PageView>(pages).controller!.page;
    expect(page(), 0);
    expect(tester.getSize(pages).height, lessThan(170));
    expect(tester.getTopLeft(find.text('Real conversations')).dy, lessThan(220));
    final gesture = await tester.startGesture(tester.getCenter(pages));
    await tester.pump(const Duration(seconds: 9));
    expect(page(), 0);
    await gesture.cancel();
    await tester.pump(const Duration(seconds: 7));
    expect(page(), 0);
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(page(), 1);
    await tester.drag(pages, const Offset(-340, 0));
    await tester.pumpAndSettle();
    expect(page(), 2);
    await tester.tap(find.byKey(const ValueKey('starter-dot-0')));
    await tester.pumpAndSettle();
    expect(page(), 0);
    await tester.tap(find.text(starters.first.question));
    await tester.pumpAndSettle();
    expect(opened, same(starters.first));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  for (final width in [320.0, 390.0, 768.0, 1440.0]) {
    testWidgets('Compact feed cards reduce short-post height and retain actions at $width', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 900);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final invoked = <String>[];
      const card = ValueKey('post-density-card');
      Future<double> measure({required bool dense, required String message, double scale = 1}) async {
        final spacing = VillagePostCardSpacing(dense: dense);
        final style = TextButton.styleFrom(
          minimumSize: Size(40, spacing.actionHeight),
          padding: const EdgeInsets.symmetric(horizontal: 7),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          textStyle: const TextStyle(fontSize: VillageFeedTypography.control, fontWeight: FontWeight.w500),
        );
        await tester.pumpWidget(MaterialApp(home: MediaQuery(
          data: MediaQueryData(size: Size(width, 900), textScaler: TextScaler.linear(scale)),
          child: Scaffold(body: Center(child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 620),
            child: VillagePostCardFrame(
              key: card,
              compact: width < 600,
              spacing: spacing,
              header: Row(children: [
                const CircleAvatar(radius: 17.5),
                const SizedBox(width: 7),
                const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('@VillageMember', maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: VillageFeedTypography.author, height: 1.2, fontWeight: FontWeight.w800)),
                  Text('Men • 1 day ago', maxLines: 2,
                    style: TextStyle(fontSize: VillageFeedTypography.metadata, height: 1.2)),
                ])),
                SizedBox(width: spacing.menuSize, height: spacing.menuSize,
                  child: IconButton(onPressed: () => invoked.add('options'),
                    icon: const Icon(Icons.more_horiz), tooltip: 'Post options')),
              ]),
              badges: Padding(
                padding: EdgeInsets.symmetric(vertical: spacing.badgeVerticalPadding),
                child: const Text('Needs support', style: TextStyle(
                  fontSize: VillageFeedTypography.metadata, height: 1.15, fontWeight: FontWeight.w700)),
              ),
              content: SizedBox(width: double.infinity, child: VillagePostPreviewText(text: message)),
              actions: Row(children: [
                TextButton.icon(style: style, onPressed: () => invoked.add('support'),
                  icon: const Icon(Icons.favorite_border, size: 19), label: const Text('0')),
                TextButton.icon(style: style, onPressed: () => invoked.add('reply'),
                  icon: const Icon(Icons.chat_bubble_outline, size: 18), label: const Text('Reply')),
                const Spacer(),
                SizedBox(width: spacing.menuSize, height: spacing.actionHeight,
                  child: IconButton(onPressed: () => invoked.add('save'),
                    icon: const Icon(Icons.bookmark_border), tooltip: 'Save post')),
              ]),
            ),
          ))),
        )));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        return tester.getSize(find.byKey(card)).height;
      }

      final oldHeight = await measure(dense: false, message: 'Feeling more confident');
      final compactHeight = await measure(dense: true, message: 'Feeling more confident');
      expect(compactHeight, lessThan(oldHeight * .85));
      expect(find.text('Feeling more confident'), findsOneWidget);
      final preview = tester.widget<Text>(find.text('Feeling more confident'));
      expect(preview.style!.fontSize, VillageFeedTypography.headline);
      await tester.tap(find.text('0'));
      await tester.tap(find.text('Reply'));
      await tester.tap(find.byTooltip('Save post'));
      await tester.tap(find.byTooltip('Post options'));
      expect(invoked, ['support', 'reply', 'save', 'options']);
      final longHeight = await measure(dense: true,
          message: 'A longer conversation\n${List.filled(9, 'There is more to tell about this experience.').join(' ')}');
      expect(longHeight, greaterThan(compactHeight));
      await measure(dense: false, message: 'Feeling more confident', scale: 1.8);
    });
  }

  test('Village post date labels use singular day and plural days correctly', () {
    final now = DateTime(2026, 12, 29, 22);
    expect(villageFeedTimeLabel(now.subtract(const Duration(hours: 24)), now: now), '1 day ago');
    expect(villageFeedTimeLabel(now.subtract(const Duration(hours: 47)), now: now), '1 day ago');
    expect(villageFeedTimeLabel(now.subtract(const Duration(days: 2)), now: now), '2 days ago');
    expect(villageFeedTimeLabel(now.subtract(const Duration(hours: 23)), now: now), '23 hr ago');
    expect(villageFeedTimeLabel(now.subtract(const Duration(minutes: 15)), now: now), '15 min ago');
  });

  testWidgets('Desktop tiles are shorter and enlarged text still fits', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1000, 800);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    Future<void> render(double scale) async {
      await tester.pumpWidget(MaterialApp(home: MediaQuery(
        data: MediaQueryData(size: const Size(1000, 800), textScaler: TextScaler.linear(scale)),
        child: Scaffold(body: VillageConversationTypeBar(
          types: villageConversationTypes,
          selectedType: null,
          onSelected: (_) {},
        )),
      )));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
    final first = find.byKey(const ValueKey('village-type-Am I Wrong?'));
    await render(1);
    expect(tester.getSize(first).height, 67);
    await render(1.8);
    expect(tester.getSize(first).height, greaterThan(67));
  });
}


