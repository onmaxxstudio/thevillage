import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/admin_content_service.dart';
import '../services/village_community_catalog.dart';
import '../widgets/home_typography.dart';
import '../widgets/life_experience_icon.dart';
import '../widgets/village_tab_header.dart';
import 'journey_partners_screen.dart';
import 'life_experience_hosting.dart';
import 'notifications_screen.dart';

enum LifeExperience {
  bookClub('Book Club', 'Read and reflect together.', Icons.menu_book_outlined),
  watchParties('Watch Parties', 'Enjoy a movie or show with your village.', Icons.movie_outlined),
  meetups('Meetups', 'Coffee, conversations and new connections.', Icons.coffee_outlined),
  activities('Shared Activities', 'Make, learn and try something together.', Icons.palette_outlined),
  gatherings('Village Gatherings', 'Workshops and group experiences.', Icons.calendar_month_outlined);

  const LifeExperience(this.label, this.description, this.icon);
  final String label, description;
  final IconData icon;
}

bool isLifeTogetherEvent(ManagedContentItem item) {
  if (AdminContentService.isVillagePlusCrossPostActive(item)) return true;
  final community = item.text('community').trim().toLowerCase();
  return community == lifeTogetherId || community == 'life together' ||
      community == 'admin_$lifeTogetherId';
}

LifeExperience lifeExperienceFor(ManagedContentItem item) {
  if (AdminContentService.isVillagePlusCrossPostActive(item)) return LifeExperience.gatherings;
  final type = item.text('experienceType').trim().toLowerCase();
  for (final experience in LifeExperience.values) {
    if (type == experience.name.toLowerCase() ||
        type == experience.label.toLowerCase()) return experience;
  }
  return LifeExperience.gatherings;
}

class LifeTogetherScreen extends StatefulWidget {
  const LifeTogetherScreen({super.key, this.initialExperience, this.events, this.gateway});
  final LifeExperience? initialExperience;
  // Inject the published stream for deterministic viewport tests.
  final Stream<List<ManagedContentItem>>? events;
  final LifeExperienceGateway? gateway;

  @override
  State<LifeTogetherScreen> createState() => _LifeTogetherScreenState();
}

class _LifeTogetherScreenState extends State<LifeTogetherScreen> {
  static const cream = Color(0xFFFFFAF1);
  static const green = Color(0xFF073E29);
  static const line = Color(0xFFD3C7AA);
  static const pale = Color(0xFFE5E7D0);
  static const gold = Color(0xFF967316);
  late LifeExperience? selected = widget.initialExperience;
  late final Stream<List<ManagedContentItem>> events =
      widget.events ?? AdminContentService().watchPublished('events');

  final _upcomingKey = GlobalKey();
  final _experienceSearch = TextEditingController();
  int _featuredPage = 0;
  final _featuredController = ScrollController();
  static const _choices = <_DiscoveryChoice>[
    _DiscoveryChoice(LifeExperience.bookClub, 'Book Clubs', 'Read. Reflect. Connect.', Icons.menu_book_outlined, 'book'),
    _DiscoveryChoice(LifeExperience.watchParties, 'Watch Parties', 'Watch together.', Icons.play_circle_outline, 'watch'),
    _DiscoveryChoice(LifeExperience.meetups, 'Meetups', 'Make time for connection.', Icons.groups_outlined, 'meet'),
    _DiscoveryChoice(LifeExperience.activities, 'Shared Activities', 'Try something new together.', Icons.eco_outlined, 'activity'),
    _DiscoveryChoice(LifeExperience.gatherings, 'Village Gatherings', 'Come together as a community.', Icons.groups_rounded, 'gather'),
    _DiscoveryChoice(null, 'Journey Partners', 'Grow alongside someone.', Icons.spa_outlined, 'journey'),
  ];

  @override
  void initState() {
    super.initState();
    _featuredController.addListener(_updateFeatured);
    if (selected != null) _scrollToUpcoming();
  }

  @override
  void dispose() {
    _featuredController.dispose();
    _experienceSearch.dispose();
    super.dispose();
  }

  void _updateFeatured() {
    if (!_featuredController.hasClients) return;
    final extent = _featuredController.position.maxScrollExtent;
    final page = extent <= 0 ? 0 : (_featuredController.offset / extent * 2).round().clamp(0, 2).toInt();
    if (page != _featuredPage && mounted) setState(() => _featuredPage = page);
  }

  void _moveFeatured(int page) {
    if (!_featuredController.hasClients) return;
    _featuredController.animateTo(_featuredController.position.maxScrollExtent * page / 2,
      duration: const Duration(milliseconds: 280), curve: Curves.easeInOut);
  }

  void _searchChanged(String value) {
    setState(() => selected = null);
  }

  void _find() {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => selected = null);
    _scrollToUpcoming();
  }

  Future<void> _viewAll(HomeCardTypography type) async {
    final choice = await showModalBottomSheet<_DiscoveryChoice>(
      context: context, backgroundColor: cream, showDragHandle: true,
      builder: (sheetContext) => SafeArea(child: ListView(
        shrinkWrap: true, padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        children: [
          Text('Find your kind of together', style: lifeSectionTitle(context)),
          const SizedBox(height: 8),
          for (final choice in _choices.take(5))
            ListTile(
              leading: LifeExperienceIcon(icon: choice.icon, color: gold, size: 24),
              title: Text(choice.label, style: type.title.copyWith(color: green)),
              subtitle: Text(choice.description, style: type.subtitle),
              trailing: const Icon(Icons.chevron_right, color: gold),
              onTap: () => Navigator.pop(sheetContext, choice),
            ),
        ],
      )),
    );
    if (mounted && choice != null) _choose(choice);
  }

  void _scrollToUpcoming() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final target = _upcomingKey.currentContext;
      if (target != null) {
        Scrollable.ensureVisible(target, duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut, alignment: 0);
      }
    });
  }

  void _choose(_DiscoveryChoice choice) {
    if (choice.experience == null) {
      Navigator.of(context).push<void>(MaterialPageRoute<void>(
        builder: (_) => const JourneyPartnersScreen()));
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    _experienceSearch.clear();
    setState(() => selected = selected == choice.experience ? null : choice.experience);
    _scrollToUpcoming();
  }

  @override
  Widget build(BuildContext context) {
    final type = HomeCardTypography.forNativeOverview(context);
    final metrics = HomeOverviewTypography.of(context);
    return Scaffold(
      backgroundColor: cream,
      body: Column(children: [
        VillageTabHeader(
          title: 'Life Together',
          onMenu: () => Navigator.maybePop(context),
          onBack: () => Navigator.maybePop(context),
          onNotifications: () => Navigator.of(context).push<void>(
            MaterialPageRoute<void>(builder: (_) => const NotificationsScreen())),
        ),
        Expanded(child: SafeArea(
        top: false,
        child: Center(child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 820),
          child: StreamBuilder<List<ManagedContentItem>>(
            stream: events,
            builder: (context, snapshot) {
              final all = AdminContentService.withVillagePlusGatherings(
                      snapshot.data ?? const <ManagedContentItem>[],
                      includeCurrentGathering: widget.events == null)
                  .where(isLifeTogetherEvent).toList();
              final query = _experienceSearch.text;
              final visible = all.where((event) =>
                  (selected == null || lifeExperienceFor(event) == selected) &&
                  matchesExperienceSearch(query, [
                    event.text('title'), event.text('description'),
                    event.text('dateTimeLabel'), event.text('format'),
                    event.text('experienceType'), lifeExperienceFor(event).label,
                    if (lifeExperienceFor(event) == LifeExperience.bookClub) 'Book Clubs',
                  ])).toList();
              return ListView(
                padding: const EdgeInsets.only(bottom: 12),
                children: [
                  _hero(type, metrics),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: LifeExperienceHosting(
                      gateway: widget.gateway,
                      selectedCategory: selected?.name,
                      onFind: _find,
                      searchController: _experienceSearch,
                      onSearchChanged: _searchChanged,
                      discovery: _discovery(type),
                      more: _more(type),
                      upcomingKey: _upcomingKey,
                      hasOfficial: visible.isNotEmpty,
                      officialReady: snapshot.connectionState != ConnectionState.waiting && !snapshot.hasError,
                      official: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        if (selected != null)
                          Row(children: [
                            Expanded(child: Text(selected!.label, style: type.subtitle.copyWith(color: green, fontWeight: FontWeight.w700))),
                            TextButton(
                              onPressed: () => setState(() => selected = null),
                              style: TextButton.styleFrom(
                                foregroundColor: gold,
                                textStyle: type.subtitle.copyWith(fontWeight: FontWeight.w600)),
                              child: const Text('Show all')),
                          ]),
                        if (selected == LifeExperience.watchParties)
                          Padding(padding: const EdgeInsets.only(bottom: 8),
                            child: Text('Watch through your own authorized streaming service. '
                              'Life Together does not broadcast movies or shows.',
                              style: type.subtitle.copyWith(height: 1.4))),
                        if (snapshot.hasError)
                          const Text('Official experiences could not be loaded.'),
                        if (snapshot.connectionState == ConnectionState.waiting && !snapshot.hasData)
                          const LinearProgressIndicator(),
                        for (final event in visible) _eventCard(event, type),
                      ])),
                  ),
                ],
              );
            },
          ),
        )),
      )),
      ]),
    );
  }

  Widget _hero(HomeCardTypography type, HomeOverviewTypography metrics) {
    final headline = GoogleFonts.playfairDisplay(
      color: cream, fontWeight: FontWeight.w700, height: 1.1,
      fontSize: (metrics.canvasWidth >= 664 ? 38.0 : 21.0) * metrics.visibleFactor);
    return LayoutBuilder(builder: (context, constraints) {
      final height = (constraints.maxWidth * .425).clamp(162.0, 340.0).toDouble();
      return Container(
        constraints: BoxConstraints(minHeight: height),
        child: Stack(children: [
          Positioned.fill(child: Image.asset('assets/images/life_option3_hero.webp',
            fit: BoxFit.cover, alignment: Alignment.topCenter,
            excludeFromSemantics: true,
            errorBuilder: (_, __, ___) => Image.asset('assets/images/life_feature_gather.webp', fit: BoxFit.cover))),
          Positioned.fill(child: DecoratedBox(decoration: const BoxDecoration(
            gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter,
              colors: [Colors.transparent, Color(0x10000000), Color(0xCC101A0C)], stops: [0, .43, 1])))),
          ConstrainedBox(
            constraints: BoxConstraints(minHeight: height),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 28, 16, 13),
              child: Column(mainAxisAlignment: MainAxisAlignment.end, crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min, children: [
                  Text('Life is better together.', style: headline),
                  const SizedBox(height: 3),
                  Text('Find your people. Make memories.', style: type.subtitle.copyWith(color: Colors.white, fontWeight: FontWeight.w500, height: 1.2)),
                  const SizedBox(height: 7),
                  Container(width: 104, height: 3,
                    decoration: BoxDecoration(color: const Color(0xFFC39A36), borderRadius: BorderRadius.circular(6))),
                ]),
            ),
          ),
          Positioned(left: 0, right: 0, bottom: -1, height: 5,
            child: DecoratedBox(decoration: BoxDecoration(color: cream,
              borderRadius: const BorderRadius.vertical(top: Radius.elliptical(36, 8))))),
        ]),
      );
    });
  }

  Widget _discovery(HomeCardTypography type) => LayoutBuilder(builder: (context, constraints) {
    final heading = type.title.copyWith(color: green, height: 1.12);
    final viewport = constraints.maxWidth;
    final iconSize = (viewport * .038).clamp(12.0, 21.0).toDouble();
    // Measure the longest unbroken word, including the first-line symbol.
    // Keep the shared Home font size; widen cards only when a narrow screen or
    // accessibility setting actually needs the room. Extra room covers late
    // font loading and rounding differences on Safari.
    double wordWidth(String word) {
      final painter = TextPainter(
        text: TextSpan(text: word, style: heading),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
        maxLines: 1,
      )..layout();
      final width = painter.width;
      painter.dispose();
      return width;
    }
    double minimumWidth = 86;
    for (final choice in _choices.take(5)) {
      final words = choice.label.split(' ');
      for (var i = 0; i < words.length; i++) {
        final requiredWidth = wordWidth(words[i]) + 16 + (i == 0 ? iconSize + 3 : 0);
        if (requiredWidth > minimumWidth) minimumWidth = requiredWidth;
      }
    }
    final enlarged = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    final preferredWidth = (enlarged ? viewport * .54 : (viewport - 15) / 4)
        .clamp(86.0, 220.0).toDouble();
    final cardWidth = (minimumWidth > preferredWidth ? minimumWidth : preferredWidth)
        .clamp(1.0, viewport).toDouble();
    final photoHeight = cardWidth * .83;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(child: Text('Find your kind of together', style: lifeSectionTitle(context))),
        TextButton(
          onPressed: () => _viewAll(type),
          style: TextButton.styleFrom(foregroundColor: gold,
            textStyle: type.subtitle.copyWith(fontWeight: FontWeight.w600),
            padding: const EdgeInsets.symmetric(horizontal: 4)),
          child: const Row(mainAxisSize: MainAxisSize.min, children: [
            Text('View all'), Icon(Icons.chevron_right, size: 19),
          ]),
        ),
      ]),
      const SizedBox(height: 2),
      ScrollConfiguration(
        behavior: ScrollConfiguration.of(context).copyWith(dragDevices: {
          ...ScrollConfiguration.of(context).dragDevices, PointerDeviceKind.mouse,
        }),
        child: SingleChildScrollView(
          key: const ValueKey('life-experiences-carousel'),
          controller: _featuredController,
          scrollDirection: Axis.horizontal,
          // A short, fixed list of five cards can use their actual intrinsic
          // heights rather than guessing text metrics. All cards stay equal
          // height, even after a web font arrives or the user changes zoom.
          child: IntrinsicHeight(
            child: Row(mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var index = 0; index < 5; index++) ...[
                  if (index > 0) const SizedBox(width: 5),
                  SizedBox(width: cardWidth,
                    child: _photoCard(_choices[index], type, photoHeight, iconSize)),
                ],
              ]),
          ),
        ),
      ),
      SizedBox(height: 26, child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        for (var i = 0; i < 3; i++)
          Semantics(button: true, label: 'Featured activities page ${i + 1}', selected: _featuredPage == i,
            child: GestureDetector(onTap: () => _moveFeatured(i),
              behavior: HitTestBehavior.opaque,
              child: SizedBox(width: 24, height: 26, child: Center(
                child: AnimatedContainer(duration: const Duration(milliseconds: 160),
                  width: i == _featuredPage ? 17 : 6, height: 5,
                  decoration: BoxDecoration(color: i == _featuredPage ? green : const Color(0xFFBCB9A4),
                    borderRadius: BorderRadius.circular(8))))))),
      ])),
    ]);
  });

  bool _active(_DiscoveryChoice choice) =>
      choice.experience != null && choice.experience == selected;

  Widget _photoCard(_DiscoveryChoice choice, HomeCardTypography type, double photoHeight, double iconSize) {
    final asset = choice.photo == 'gather'
      ? 'assets/images/life_feature_gather.webp'
      : 'assets/images/life_option3_${choice.photo}.webp';
    return Material(
      key: ValueKey('life-card-${choice.photo}'),
      color: _active(choice) ? pale : const Color(0xFFF4EBD8),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11),
        side: BorderSide(color: _active(choice) ? green : line)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(onTap: () => _choose(choice),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Image.asset(asset, height: photoHeight, fit: BoxFit.cover, excludeFromSemantics: true,
            errorBuilder: (_, __, ___) => Image.asset(
              'assets/images/life_feature_${choice.photo}.webp', height: photoHeight, fit: BoxFit.cover)),
          Padding(padding: const EdgeInsets.fromLTRB(6, 7, 6, 2),
            child: Semantics(
              label: choice.label,
              excludeSemantics: true,
              // Break between words, never inside a word. Each word retains
              // Home typography; the scale-down guard only applies if a
              // single word would exceed even the full available card width.
              child: Wrap(
                key: ValueKey('life-card-title-${choice.photo}'),
                spacing: 3, runSpacing: 0,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  LifeExperienceIcon(icon: choice.icon, color: gold, size: iconSize),
                  for (final (index, word) in choice.label.split(' ').indexed)
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(word,
                        key: ValueKey('life-card-word-${choice.photo}-$index'),
                        maxLines: 1, softWrap: false,
                        style: type.title.copyWith(color: green, height: 1.12)),
                    ),
                ],
              ),
            )),
          Padding(padding: const EdgeInsets.fromLTRB(6, 1, 6, 7),
            child: Text(choice.description,
              key: ValueKey('life-card-description-${choice.photo}'),
              style: type.subtitle.copyWith(color: const Color(0xFF172019), height: 1.26))),
        ])),
    );
  }

  Widget _more(HomeCardTypography type) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Text('More ways to connect', style: lifeSectionTitle(context)),
    const SizedBox(height: 7),
    for (final choice in _choices.skip(4)) ...[
      _compactCard(choice, type),
      const SizedBox(height: 6),
    ],
  ]);

  Widget _compactCard(_DiscoveryChoice choice, HomeCardTypography type) => Material(
    color: _active(choice) ? pale : cream,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12),
      side: BorderSide(color: _active(choice) ? green : line)),
    clipBehavior: Clip.antiAlias,
    child: InkWell(onTap: () => _choose(choice),
      child: Padding(padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 6),
        child: Row(children: [
          Container(width: 36, height: 36, decoration: const BoxDecoration(color: pale, shape: BoxShape.circle),
            child: LifeExperienceIcon(icon: choice.icon, color: green, size: 25)),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(choice.label, style: type.title.copyWith(color: green, height: 1.12)),
            const SizedBox(height: 2),
            Text(choice.description, style: type.subtitle),
          ])),
          const SizedBox(width: 3),
          Icon(_active(choice) ? Icons.check_circle_outline : Icons.chevron_right_rounded, color: gold, size: 20),
        ]))),
  );

  Widget _eventCard(ManagedContentItem event, HomeCardTypography type) {
    final uri = Uri.tryParse(event.text('joinUrl').trim());
    final validLink = uri != null && uri.scheme == 'https' && uri.host.isNotEmpty;
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: Colors.white,
        borderRadius: BorderRadius.circular(16), border: Border.all(color: line)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('${lifeExperienceFor(event).label} · Official Village event', style: type.subtitle.copyWith(
          color: green, fontWeight: FontWeight.w700)),
        const SizedBox(height: 4),
        Text(event.text('title', 'Village experience'), style: type.title),
        const SizedBox(height: 5),
        Text(event.text('dateTimeLabel', 'Date to be announced'), style: type.subtitle),
        if (event.text('description').isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(event.text('description'), style: type.subtitle.copyWith(height: 1.4)),
        ],
        if (validLink) ...[
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () async {
              try {
                if (await launchUrl(uri!, mode: LaunchMode.externalApplication)) return;
              } on Object {
                // A failed external link should not break the event page.
              }
              if (mounted) ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Could not open the event link. Try again later.')));
            },
            icon: const Icon(Icons.open_in_new),
            label: const Text('Open event link'),
          ),
        ],
      ]),
    );
  }
}


class _DiscoveryChoice {
  const _DiscoveryChoice(this.experience, this.label, this.description, this.icon, this.photo);
  final LifeExperience? experience;
  final String label, description;
  final IconData icon;
  final String photo;
}
