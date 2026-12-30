import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/admin_content_service.dart';
import '../services/village_community_catalog.dart';
import '../widgets/home_typography.dart';
import '../widgets/life_experience_icon.dart';
import 'journey_partners_screen.dart';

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
  const LifeTogetherScreen({super.key, this.initialExperience, this.events});
  final LifeExperience? initialExperience;
  // Inject the published stream for deterministic viewport tests.
  final Stream<List<ManagedContentItem>>? events;

  @override
  State<LifeTogetherScreen> createState() => _LifeTogetherScreenState();
}

class _LifeTogetherScreenState extends State<LifeTogetherScreen> {
  static const cream = Color(0xFFFFFAF1);
  static const green = Color(0xFF073C24);
  static const line = Color(0xFFE3D8C9);
  static const pale = Color(0xFFE8EBDD);
  late LifeExperience? selected = widget.initialExperience;
  late final Stream<List<ManagedContentItem>> events =
      widget.events ?? AdminContentService().watchPublished('events');

  @override
  Widget build(BuildContext context) {
    final type = HomeCardTypography.forNativeOverview(context);
    return Scaffold(
      backgroundColor: cream,
      appBar: AppBar(backgroundColor: cream, foregroundColor: green,
        title: Text('Life Together', style: HomeOverviewTypography.header(context, native: true))),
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
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 32),
                children: [
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(color: green, borderRadius: BorderRadius.circular(22)),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const Icon(Icons.diversity_1_outlined, color: Color(0xFFE4C48A), size: 35),
                      const SizedBox(height: 9),
                      Text('Life is better together.', style: type.title.copyWith(
                        color: cream, fontSize: 25)),
                      const SizedBox(height: 6),
                      Text('Find companionship through shared experiences.',
                        style: type.subtitle.copyWith(color: cream, height: 1.4)),
                    ]),
                  ),
                  if (selected != null) ...[
                  const SizedBox(height: 12),
                  Row(children: [
                    Expanded(child: Text(selected?.label ?? 'Upcoming experiences',
                      style: type.title.copyWith(color: green))),
                    if (selected != null)
                      TextButton(onPressed: () => setState(() => selected = null),
                        child: const Text('Show all')),
                  ]),
                  if (selected == LifeExperience.watchParties)
                    Padding(padding: const EdgeInsets.only(bottom: 12),
                      child: Text('Watch through your own authorized streaming service. '
                        'Life Together does not broadcast movies or shows.',
                        style: type.subtitle.copyWith(height: 1.4))),
                  if (snapshot.hasError)
                    const Padding(padding: EdgeInsets.all(12),
                      child: Text('Experiences could not be loaded. Please come back later.'))
                  else if (snapshot.connectionState == ConnectionState.waiting && !snapshot.hasData)
                    const Padding(padding: EdgeInsets.all(20),
                      child: Center(child: CircularProgressIndicator()))
                  else if (visible.isEmpty)
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(color: pale, borderRadius: BorderRadius.circular(16)),
                      child: Text('No experiences have been scheduled here yet. '
                        'Check back for new events.', style: type.subtitle.copyWith(height: 1.4)),
                    )
                  else
                    for (final event in visible) _eventCard(event, type),
                  ],
                  const SizedBox(height: 16),
                  Text('Explore experiences', style: type.title.copyWith(color: green)),
                  const SizedBox(height: 10),
                  for (final experience in LifeExperience.values)
                    Padding(padding: const EdgeInsets.only(bottom: 8),
                      child: _entry(
                        experience.icon, experience.label, experience.description,
                        selected == experience, () => setState(() {
                          selected = selected == experience ? null : experience;
                        }), type)),
                  Padding(padding: const EdgeInsets.only(bottom: 8),
                    child: _entry(Icons.groups_outlined, 'Journey Partners',
                      'Find an accountability partner or small group.', false,
                      () => Navigator.of(context).push<void>(MaterialPageRoute<void>(
                        builder: (_) => const JourneyPartnersScreen())), type)),
                  if (selected == null) ...[
                  const SizedBox(height: 12),
                  Row(children: [
                    Expanded(child: Text(selected?.label ?? 'Upcoming experiences',
                      style: type.title.copyWith(color: green))),
                    if (selected != null)
                      TextButton(onPressed: () => setState(() => selected = null),
                        child: const Text('Show all')),
                  ]),
                  if (selected == LifeExperience.watchParties)
                    Padding(padding: const EdgeInsets.only(bottom: 12),
                      child: Text('Watch through your own authorized streaming service. '
                        'Life Together does not broadcast movies or shows.',
                        style: type.subtitle.copyWith(height: 1.4))),
                  if (snapshot.hasError)
                    const Padding(padding: EdgeInsets.all(12),
                      child: Text('Experiences could not be loaded. Please come back later.'))
                  else if (snapshot.connectionState == ConnectionState.waiting && !snapshot.hasData)
                    const Padding(padding: EdgeInsets.all(20),
                      child: Center(child: CircularProgressIndicator()))
                  else if (visible.isEmpty)
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(color: pale, borderRadius: BorderRadius.circular(16)),
                      child: Text('No experiences have been scheduled here yet. '
                        'Check back for new events.', style: type.subtitle.copyWith(height: 1.4)),
                    )
                  else
                    for (final event in visible) _eventCard(event, type),
                  ],
                ],
              );
            },
          ),
        )),
      ),
    );
  }

  Widget _entry(IconData icon, String name, String description, bool active,
      VoidCallback onTap, HomeCardTypography type) => Material(
    color: active ? pale : const Color(0xFFFFFCF6),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16),
      side: BorderSide(color: active ? green : line)),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(children: [
          Container(width: 42, height: 42,
            decoration: const BoxDecoration(color: pale, shape: BoxShape.circle),
            child: LifeExperienceIcon(icon: icon, color: green, size: 23)),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(name, style: type.title.copyWith(color: green)),
            const SizedBox(height: 3),
            Text(description, style: type.subtitle),
          ])),
          Icon(active ? Icons.check_circle_outline : Icons.chevron_right_rounded, color: green),
        ]),
      ),
    ),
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
        Text(lifeExperienceFor(event).label, style: type.subtitle.copyWith(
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
