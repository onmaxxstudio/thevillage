import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/admin_content_service.dart';
import '../services/village_community_catalog.dart';
import '../widgets/home_typography.dart';
import '../widgets/life_experience_icon.dart';
import 'journey_partners_screen.dart';
import 'life_experience_hosting.dart';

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
  final community = item.text('community').trim().toLowerCase();
  return community == lifeTogetherId || community == 'life together' ||
      community == 'admin_$lifeTogetherId';
}

LifeExperience lifeExperienceFor(ManagedContentItem item) {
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
  static const cream = Color(0xFFFAF8ED);
  static const green = Color(0xFF073E29);
  static const line = Color(0xFFE1DDD1);
  static const pale = Color(0xFFE1E6D7);
  late LifeExperience? selected = widget.initialExperience;
  late final Stream<List<ManagedContentItem>> events =
      widget.events ?? AdminContentService().watchPublished('events');

  final _upcomingKey = GlobalKey();
  int _featuredPage = 0;
  final _featuredController = PageController();
  static const _choices = <_DiscoveryChoice>[
    _DiscoveryChoice(LifeExperience.bookClub, 'Book Club', Icons.menu_book_outlined, 'book'),
    _DiscoveryChoice(LifeExperience.watchParties, 'Watch Parties', Icons.movie_outlined, 'watch'),
    _DiscoveryChoice(LifeExperience.meetups, 'Meetups', Icons.coffee_outlined, 'meet'),
    _DiscoveryChoice(LifeExperience.activities, 'Shared Activities', Icons.directions_bike_outlined, 'activity'),
    _DiscoveryChoice(LifeExperience.gatherings, 'Village Gatherings', Icons.groups_outlined, 'gather'),
    _DiscoveryChoice(null, 'Journey Partners', Icons.eco_outlined, 'journey'),
  ];

  @override
  void initState() {
    super.initState();
    if (selected != null) _scrollToUpcoming();
  }

  @override
  void dispose() {
    _featuredController.dispose();
    super.dispose();
  }

  void _moveFeatured(int direction) {
    if (!_featuredController.hasClients) return;
    final pages = (_choices.length + 1) ~/ 2;
    final target = (_featuredPage + direction + pages) % pages;
    _featuredController.animateToPage(target,
      duration: const Duration(milliseconds: 280), curve: Curves.easeInOut);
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
    setState(() => selected = selected == choice.experience ? null : choice.experience);
    _scrollToUpcoming();
  }

  @override
  Widget build(BuildContext context) {
    final type = HomeCardTypography.forNativeOverview(context);
    final metrics = HomeOverviewTypography.of(context);
    return Scaffold(
      backgroundColor: cream,
      appBar: AppBar(backgroundColor: cream, foregroundColor: green,
        centerTitle: true, elevation: 0, scrolledUnderElevation: 0,
        title: Text('Life Together', style: HomeOverviewTypography.header(context, native: true, tablet: metrics.canvasWidth >= 700, color: green))),
      body: SafeArea(
        child: Center(child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 820),
          child: StreamBuilder<List<ManagedContentItem>>(
            stream: events,
            builder: (context, snapshot) {
              final all = (snapshot.data ?? const <ManagedContentItem>[])
                  .where(isLifeTogetherEvent).toList();
              final visible = all.where((event) => selected == null ||
                  lifeExperienceFor(event) == selected).toList();
              return ListView(
                padding: const EdgeInsets.fromLTRB(13, 18, 13, 42),
                children: [
                  Padding(padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const Icon(Icons.diversity_1_outlined, color: Color(0xFFC4A45F), size: 40),
                      const SizedBox(height: 3),
                      Text('Life is better together.', style: GoogleFonts.playfairDisplay(
                        color: green, fontWeight: FontWeight.w600,
                        fontSize: (metrics.canvasWidth >= 664 ? 38.0 : 21.0) * metrics.visibleFactor, height: 1.12)),
                      const SizedBox(height: 7),
                      Text('Make real connections through things you love.',
                        style: type.subtitle.copyWith(color: green, height: 1.35)),
                    ])),
                  LifeExperienceHosting(
                    gateway: widget.gateway,
                    selectedCategory: selected?.name,
                    onFind: () => setState(() => selected = null),
                    discovery: _discovery(type),
                    upcomingKey: _upcomingKey,
                    hasOfficial: visible.isNotEmpty,
                    official: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      if (selected != null)
                        Row(children: [
                          Expanded(child: Text(selected!.label, style: type.subtitle.copyWith(color: green, fontWeight: FontWeight.w700))),
                          TextButton(onPressed: () => setState(() => selected = null), child: const Text('Show all')),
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
                ],
              );
            },
          ),
        )),
      ),
    );
  }

  Widget _discovery(HomeCardTypography type) {
    final featured = _choices.skip(_featuredPage * 2).take(2).toList();
    final more = _choices.where((choice) => !featured.contains(choice)).toList();
    return LayoutBuilder(builder: (context, constraints) {
      final single = constraints.maxWidth < 275 ||
          MediaQuery.textScalerOf(context).scale(1) > 1.35;
      Widget pair(List<_DiscoveryChoice> pair, bool photos) {
        final cards = pair.map((choice) => photos
          ? _photoCard(choice, type) : _compactCard(choice, type)).toList();
        if (single) return Column(crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [cards[0], const SizedBox(height: 8), cards[1]]);
        return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: cards[0]), const SizedBox(width: 8), Expanded(child: cards[1]),
        ]);
      }
      // Reserve enough room for the longest label at the current text scale.
      // Keep the existing two-card sizing and compact tiles below the carousel.
      final cardWidth = single ? constraints.maxWidth : (constraints.maxWidth - 8) / 2;
      final photoHeight = (cardWidth * .825).clamp(92.0, 300.0).toDouble();
      final titleStyle = type.title.copyWith(color: green, height: 1.12);
      double heightFor(_DiscoveryChoice choice) {
        final painter = TextPainter(
          text: TextSpan(text: choice.label, style: titleStyle),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
        )..layout(maxWidth: (cardWidth - 50).clamp(1.0, double.infinity).toDouble());
        final height = photoHeight + 20 + (painter.height < 20 ? 20.0 : painter.height) + 2;
        painter.dispose();
        return height;
      }
      final pageCount = (_choices.length + 1) ~/ 2;
      double carouselHeight = 0;
      for (var page = 0; page < pageCount; page++) {
        final first = heightFor(_choices[page * 2]);
        final second = heightFor(_choices[page * 2 + 1]);
        final height = single ? first + second + 8 : (first > second ? first : second);
        if (height > carouselHeight) carouselHeight = height;
      }
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(
          height: carouselHeight,
          child: ScrollConfiguration(
            behavior: ScrollConfiguration.of(context).copyWith(dragDevices: {
              ...ScrollConfiguration.of(context).dragDevices,
              PointerDeviceKind.mouse,
            }),
            child: PageView.builder(
              key: const ValueKey('life-experiences-carousel'),
              controller: _featuredController,
              itemCount: pageCount,
              onPageChanged: (page) => setState(() => _featuredPage = page),
              itemBuilder: (context, page) => Align(
                alignment: Alignment.topCenter,
                child: pair(_choices.skip(page * 2).take(2).toList(), true),
              ),
            ),
          ),
        ),
        SizedBox(height: 24, child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          IconButton(tooltip: 'Previous featured activities',
            visualDensity: VisualDensity.compact, padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 32, minHeight: 24),
            onPressed: () => _moveFeatured(-1),
            icon: const Icon(Icons.chevron_left, color: green, size: 20)),
          for (var i = 0; i < pageCount; i++)
            Semantics(label: 'Featured activities page ${i + 1}', selected: i == _featuredPage,
              child: Container(width: i == _featuredPage ? 16 : 6, height: 6,
                margin: const EdgeInsets.symmetric(horizontal: 3),
                decoration: BoxDecoration(color: i == _featuredPage ? green : pale,
                  borderRadius: BorderRadius.circular(8)))),
          IconButton(tooltip: 'Next featured activities',
            visualDensity: VisualDensity.compact,
            onPressed: () => _moveFeatured(1),
            icon: const Icon(Icons.chevron_right, color: green, size: 20)),
        ])),
        Padding(padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Text('Explore more', style: lifeSectionTitle(context))),
        const SizedBox(height: 8),
        pair(more.take(2).toList(), false),
        const SizedBox(height: 8),
        pair(more.skip(2).take(2).toList(), false),
      ]);
    });
  }

  bool _active(_DiscoveryChoice choice) =>
      choice.experience != null && choice.experience == selected;

  Widget _photoCard(_DiscoveryChoice choice, HomeCardTypography type) => Material(
    color: _active(choice) ? pale : cream,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15),
      side: BorderSide(color: _active(choice) ? green : line)),
    clipBehavior: Clip.antiAlias,
    child: InkWell(onTap: () => _choose(choice),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        LayoutBuilder(builder: (context, constraints) => Image.asset(
          'assets/images/life_feature_${choice.photo}.webp',
          height: (constraints.maxWidth * .825).clamp(92.0, 300.0).toDouble(),
          fit: BoxFit.cover, excludeFromSemantics: true,
          errorBuilder: (_, __, ___) => Container(
            height: (constraints.maxWidth * .825).clamp(92.0, 300.0).toDouble(),
            color: pale, alignment: Alignment.center,
            child: LifeExperienceIcon(icon: choice.icon, color: green, size: 32)),
        )),
        Padding(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(children: [
            Expanded(child: Text(choice.label, style: type.title.copyWith(color: green, height: 1.12))),
            const SizedBox(width: 3),
            Icon(_active(choice) ? Icons.check_circle_outline : Icons.arrow_forward,
              color: const Color(0xFF967A32), size: 17),
          ])),
      ])),
  );

  Widget _compactCard(_DiscoveryChoice choice, HomeCardTypography type) => Material(
    color: _active(choice) ? pale : cream,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15),
      side: BorderSide(color: _active(choice) ? green : line)),
    clipBehavior: Clip.antiAlias,
    child: InkWell(onTap: () => _choose(choice),
      child: ConstrainedBox(constraints: const BoxConstraints(minHeight: 51),
        child: Padding(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Row(children: [
            Container(width: 37, height: 37, decoration: const BoxDecoration(color: pale, shape: BoxShape.circle),
              child: LifeExperienceIcon(icon: choice.icon, color: green, size: 23)),
            const SizedBox(width: 10),
            Expanded(child: Text(choice.label, style: type.title.copyWith(color: green, height: 1.12))),
            const SizedBox(width: 2),
            Icon(_active(choice) ? Icons.check_circle_outline : Icons.chevron_right_rounded,
              color: const Color(0xFFAD8845), size: 17),
          ])))),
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
  const _DiscoveryChoice(this.experience, this.label, this.icon, this.photo);
  final LifeExperience? experience;
  final String label;
  final IconData icon;
  final String photo;
}
