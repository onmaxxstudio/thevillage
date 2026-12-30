import 'package:flutter/material.dart';
import '../widgets/village_tab_header.dart';
import '../widgets/home_overview_layout.dart';
import '../widgets/village_responsive_layout.dart';
import 'package:google_fonts/google_fonts.dart';

import '../services/admin_content_service.dart';
import '../services/community_hub_service.dart';
import '../services/community_hub_feature_service.dart';
import '../services/village_community_catalog.dart';
import '../services/village_post_service.dart';
import 'ask_village_screen.dart';
import 'community_detail_screen.dart';
import 'journey_partners_screen.dart';
import 'find_help_screen.dart';
import 'village_feed_screen.dart';

enum _CommunityTab { mine, browse, create }

class CommunityHubLiveScreen extends StatefulWidget {
  const CommunityHubLiveScreen({super.key});

  @override
  State<CommunityHubLiveScreen> createState() => _CommunityHubLiveScreenState();
}

class _CommunityHubLiveScreenState extends State<CommunityHubLiveScreen> {
  static const cream = Color(0xFFFFFAF1);
  static const sage = Color(0xFF355C3B);
  static const ink = Color(0xFF172019);
  static const gold = Color(0xFFB78943);
  static const line = Color(0xFFE7DED1);

  final admin = AdminContentService();
  final hub = CommunityHubService();
  final featuresService = CommunityHubFeatureService();
  final postService = VillagePostService();
  final searchController = TextEditingController();
  late final PageController featurePager;

  int selected = 0;
  _CommunityTab communityTab = _CommunityTab.browse;
  int featuredIndex = 1;
  String query = '';
  Set<String> joined = {};
  final Set<String> membershipUpdates = {};
  int membershipGeneration = 0;
  bool membershipLoading = true;
  bool membershipReady = false;
  bool memberDirectoryReady = false;
  bool memberDirectoryFailed = false;
  late final Stream<CommunityHubFeatures> featuresStream;
  late final Stream<List<ManagedContentItem>> resourcesStream;
  late final Stream<List<ManagedContentItem>> eventsStream;
  late final Stream<List<ManagedContentItem>> communitiesStream;
  List<VillageCommunity> memberCommunities = [];
  Map<String, int> memberCounts = {};
  List<VillagePost> pulsePosts = const [];

  static const categoryGroups = <_CommunityGroup>[
    _CommunityGroup('women', 'Women', ['women', 'relationships', 'friendship']),
    _CommunityGroup('men', 'Men', ['men', 'career', 'friendship']),
    _CommunityGroup('parenting', 'Parenting', ['moms', 'caregivers', 'relationships']),
    _CommunityGroup('wellness', 'Wellness', ['wellness', 'grief', 'friendship']),
    _CommunityGroup('new_start', 'New Start', ['new_beginnings', 'personal_growth', lifeTogetherId, 'career', 'caregivers']),
    _CommunityGroup('faith', 'Faith', ['faith', 'grief', 'new_beginnings']),
  ];

  static const builtIns = villageCommunities;

  @override
  void initState() {
    super.initState();
    featurePager = PageController(initialPage: 1, viewportFraction: .76);
    featuresStream = featuresService.watch();
    resourcesStream = admin.watchPublished('resources');
    eventsStream = admin.watchPublished('events');
    communitiesStream = admin.watchPublished('communities');
    _loadMemberships();
    _loadPosts();
    _loadMemberCommunities();
  }

  @override
  void dispose() {
    featurePager.dispose();
    searchController.dispose();
    super.dispose();
  }

  Future<void> _loadMemberships() async {
    final generation = ++membershipGeneration;
    if (mounted) setState(() { membershipLoading = true; membershipReady = false; });
    try {
      final values = await Future.wait<Object>([
        hub.joinedCommunities(requireServer: admin.cloudReady),
        hub.memberCounts(builtIns.map((e) => e.id)),
      ]);
      if (!mounted || generation != membershipGeneration) return;
      setState(() {
        joined = values[0] as Set<String>;
        memberCounts.addAll(values[1] as Map<String, int>);
        membershipReady = true;
        membershipLoading = false;
      });
    } on Object {
      if (mounted && generation == membershipGeneration) {
        setState(() { membershipReady = false; membershipLoading = false; });
      }
    }
  }

  Future<void> _loadMemberCommunities() async {
    try {
      final rows = await hub.memberCommunities();
      final values = rows.map((item) {
        final id = (item['id'] ?? '').toString();
        final name = (item['name'] ?? '').toString();
        if (id.isEmpty || name.isEmpty) return null;
        return VillageCommunity(
          id,
          name,
          (item['description'] ?? '').toString(),
          name,
          (item['imageUrl'] ?? '').toString(),
        );
      }).whereType<VillageCommunity>().toList();
      if (!mounted) return;
      setState(() { memberCommunities = values; memberDirectoryReady = true; memberDirectoryFailed = false; });
      final counts = await hub.memberCounts(values.map((community) => community.id));
      if (mounted) setState(() => memberCounts.addAll(counts));
    } on Object {
      if (mounted) setState(() => memberDirectoryFailed = true);
    }
  }

  Future<void> _loadPosts() async {
    final posts = await postService.load();
    if (mounted) setState(() => pulsePosts = posts);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: cream,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 6),
              child: Column(
                children: [
                  if (!VillageRootTabLayout.hasHeader(context)) ...[
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Image.asset(
                        'assets/images/welcome_branch.png',
                        height: 18,
                      ),
                      const SizedBox(height: 5),
                      Text(
                        'Community Hub',
                        textAlign: TextAlign.center,
                        style: GoogleFonts.playfairDisplay(
                          color: sage,
                          fontSize: HomeTabTypography.isApplied(context) ? 30 : 42,
                          height: .95,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'GOOD PEOPLE  •  BRIGHTER DAYS',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: gold,
                          fontSize: 9,
                          letterSpacing: 3.1,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  ],
                  _tabs(),
                ],
              ),
            ),
            Expanded(child: IndexedStack(index: selected, children: [_communities(), const FindHelpScreen(), _managedList('events', 'Happening in the Village', Icons.calendar_month_outlined), _shopView()])),
          ],
        ),
      ),
    );
  }

  Widget _tabs() => Wrap(
        alignment: WrapAlignment.center,
        runSpacing: 4,
        children: [
          _topTab('Communities', 0),
          _topTab('Resources', 1),
          _topTab('Events', 2),
          _topTab('Village Marketplace', 3),
        ],
      );

  Widget _topTab(String label, int index) => InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: () => setState(() => selected = index),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(color: selected == index ? sage : Colors.transparent, borderRadius: BorderRadius.circular(24)),
          child: Text(label, style: TextStyle(color: selected == index ? Colors.white : ink, fontWeight: selected == index ? FontWeight.w800 : FontWeight.w500, fontSize: 12.5)),
        ),
      );

  Widget _communities() {
    return StreamBuilder<CommunityHubFeatures>(
      stream: featuresStream,
      builder: (context, configSnapshot) => StreamBuilder<List<ManagedContentItem>>(
        stream: resourcesStream,
        builder: (context, resourcesSnapshot) =>
            StreamBuilder<List<ManagedContentItem>>(
          stream: eventsStream,
          builder: (context, eventsSnapshot) =>
              StreamBuilder<List<ManagedContentItem>>(
            stream: communitiesStream,
            builder: (context, communitiesSnapshot) => _communityHome(
              [
                ..._merge(communitiesSnapshot.data ?? const []),
                ...memberCommunities,
              ],
              configSnapshot.data ?? const CommunityHubFeatures(),
              resourcesSnapshot.data ?? const [],
              eventsSnapshot.data ?? const [],
               directoryReady: communitiesSnapshot.hasData && !communitiesSnapshot.hasError && memberDirectoryReady,
               directoryFailed: communitiesSnapshot.hasError || memberDirectoryFailed,
            ),
          ),
        ),
      ),
    );
  }

  Widget _communityHome(
    List<VillageCommunity> availableCommunities,
    CommunityHubFeatures features,
    List<ManagedContentItem> resources,
    List<ManagedContentItem> events, {
    required bool directoryReady,
    required bool directoryFailed,
  }) {
    final communities = orderCommunityDirectory(
      availableCommunities,
      extraOrder: features.communityOrder,
    );
    final joinedCommunities = communities
        .where((community) => joined.contains(community.id))
        .toList();
    final browseResults = _filter(communities);
    const featuredIds = ['men', 'women', 'relationships'];
    final carouselItems = [
      for (final id in featuredIds)
        ...browseResults.where((community) => community.id == id),
      ...browseResults.where((community) => !featuredIds.contains(community.id)),
    ];
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
          child: Wrap(
            alignment: WrapAlignment.center,
            spacing: 6,
            children: [
              for (final (tab, label) in const [
                (_CommunityTab.browse, 'Browse All'),
                (_CommunityTab.mine, 'My Communities'),
                (_CommunityTab.create, 'Create a Community'),
              ])
                ChoiceChip(
                  label: Text(label, style: const TextStyle(fontSize: 12)),
                  selected: communityTab == tab,
                  showCheckmark: false,
                  onSelected: (_) {
                    FocusScope.of(context).unfocus();
                    setState(() => communityTab = tab);
                  },
                ),
            ],
          ),
        ),
        Expanded(
          child: ListView(
            key: ValueKey(communityTab),
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 36),
            children: [
              if (communityTab == _CommunityTab.browse) ...[
                TextField(
                  controller: searchController,
                  onChanged: (value) => setState(() => query = value.trim().toLowerCase()),
                  decoration: InputDecoration(
                    hintText: 'Search communities...',
                    prefixIcon: const Icon(Icons.search_rounded, color: sage),
                    filled: true,
                    fillColor: Colors.white,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(22), borderSide: const BorderSide(color: line)),
                    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(22), borderSide: const BorderSide(color: line)),
                  ),
                ),
                const SizedBox(height: 16),
                if (query.isEmpty && carouselItems.isNotEmpty) ...[
                  _clubhousePager(carouselItems),
                  const SizedBox(height: 10),
                  if (directoryReady) _carouselPosition(carouselItems.length)
                   else Text(directoryFailed ? 'Showing available communities' : 'Loading community directory…', textAlign: TextAlign.center, style: const TextStyle(fontSize: 12)),
                  const SizedBox(height: 16),
                  _quickSpaces(communities),
                  const SizedBox(height: 10),
                ],
                if (browseResults.isEmpty)
                  const Padding(padding: EdgeInsets.all(20), child: Text('No communities found. Try another search or create your own.'))
                else
                  LayoutBuilder(builder: (context, constraints) {
                    final columns = VillageResponsiveLayout.communityColumns(context, constraints.maxWidth);
                    return GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: browseResults.length,
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: columns,
                        crossAxisSpacing: 12,
                        mainAxisSpacing: 12,
                        mainAxisExtent: ((constraints.maxWidth - 12 * (columns - 1)) / columns) * .75 + 112 +
                            (browseResults.any((community) => community.id == 'love' || community.id == 'caregivers') ? 24 : 0) +
                            (MediaQuery.textScalerOf(context).scale(120) - 120).clamp(0.0, double.infinity).toDouble(),
                      ),
                      itemBuilder: (_, i) => _directoryCard(browseResults[i]),
                    );
                  }),
              ],
              if (communityTab == _CommunityTab.mine) ...[
                _premiumSectionHeader('My Communities', null),
                const SizedBox(height: 12),
                if (membershipLoading)
                   const Text('Loading your communities…')
                 else if (!membershipReady)
                   TextButton(onPressed: _loadMemberships, child: const Text('Could not load memberships. Try again.'))
                 else if (joinedCommunities.isEmpty)
                   const Text('Communities you join will appear here.')
                else
                  SizedBox(height: 145, child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: joinedCommunities.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 10),
                    itemBuilder: (_, i) => _joinedPremiumCard(joinedCommunities[i]),
                  )),
              ],
              if (communityTab == _CommunityTab.create)
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(color: const Color(0xFFF0EFE3), borderRadius: BorderRadius.circular(22)),
                  child: Column(children: [
                    Text('Start a community', textAlign: TextAlign.center, style: GoogleFonts.playfairDisplay(fontSize: 21, fontWeight: FontWeight.w700, color: ink)),
                    const SizedBox(height: 6),
                    const Text('Give people a place to connect around something they share.', textAlign: TextAlign.center),
                    const SizedBox(height: 12),
                    FilledButton.icon(onPressed: () => _createCommunity(communities), icon: const Icon(Icons.add_circle_outline), label: const Text('Create a Community'), style: FilledButton.styleFrom(backgroundColor: sage)),
                  ]),
                ),
            ],
          ),
        ),
      ],
    );
  }

  static const _directorySummaries = <String, String>{
    'men': 'Real talk, purpose, and support.',
    'relationships': 'Love, trust, and connection.',
    'women': 'Support for every season of life.',
    'moms': 'Motherhood, shared together.',
    'friendship': 'Find connection. Build belonging.',
    'faith': 'Prayer, hope, and encouragement.',
    'wellness': 'Mental health, fitness, and self-care.',
    'career': 'Confidence for your next move.',
    'grief': 'A gentle place to heal.',
    'new_beginnings': 'Support for your fresh start.',
    'caregivers': 'Support for those caring for family.',
    'personal_growth': 'Discover yourself and build confidence.',
    'love': 'Budget, save, and build financial confidence.',
  };

  Widget _directoryCard(VillageCommunity community) {
    final isJoined = joined.contains(community.id);
    final count = memberCounts[community.id] ?? 0;
    final summary = _directorySummaries[community.id] ?? community.description;
    Widget photo(BoxFit fit) => community.imageUrl.isEmpty
        ? Image.asset('assets/images/my_space_growth.jpg', fit: fit)
        : Image.network(community.imageUrl, fit: fit,
             frameBuilder: (_, child, frame, sync) => sync || frame != null ? child : _fallback(),
             errorBuilder: (_, __, ___) => Image.asset(
              'assets/images/my_space_growth.jpg', fit: fit));
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFFFFFDF8),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: line.withValues(alpha: .75)),
        boxShadow: const [BoxShadow(color: Color(0x08355C3B), blurRadius: 10, offset: Offset(0, 3))],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        AspectRatio(aspectRatio: 4 / 3, child: InkWell(
          onTap: () => _open(community),
          child: SizedBox.expand(child: community.id == 'personal_growth'
              ? ColoredBox(color: const Color(0xFFF3F2F0), child: photo(BoxFit.contain))
              : photo(BoxFit.cover)),
        )),
        Expanded(child: Padding(
          padding: const EdgeInsets.fromLTRB(11, 10, 11, 10),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(community.name, maxLines: (community.id == 'love' || community.id == 'caregivers') ? 2 : 1, overflow: TextOverflow.ellipsis,
              style: GoogleFonts.playfairDisplay(fontSize: (community.id == 'love' || community.id == 'caregivers') ? 14 : 16, height: 1.1,
                fontWeight: FontWeight.w700, color: sage)),
            const SizedBox(height: 5),
            Text(summary, maxLines: 2, overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 11, height: 1.3, color: Color(0xFF60665E))),
            const Spacer(),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(child: count > 0
                ? Text('$count ${count == 1 ? 'member' : 'members'}',
                    maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: sage, fontSize: 10))
                : const SizedBox.shrink()),
              SizedBox(height: 32, child: FilledButton(
                onPressed: membershipUpdates.contains(community.id) ? null : (!membershipReady || isJoined ? () => _open(community) : () => _toggleJoin(community)),
                style: FilledButton.styleFrom(
                  backgroundColor: sage, foregroundColor: Colors.white,
                  minimumSize: const Size(62, 32),
                  padding: const EdgeInsets.symmetric(horizontal: 13),
                  tapTargetSize: MaterialTapTargetSize.padded,
                  textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                ),
                child: Text(membershipUpdates.contains(community.id) ? 'Updating…' : (!membershipReady || isJoined ? 'Open →' : 'Join')),
              )),
            ]),
          ]),
        )),
      ]),
    );
  }

  Future<void> _createCommunity(List<VillageCommunity> existing) async {
    final name = TextEditingController();
    final description = TextEditingController();
    final purpose = TextEditingController();
    String? error;
    var saving = false;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, update) {
          final slug = CommunityHubService.communitySlug(name.text);
          final matches = existing.where((community) {
            final candidate = CommunityHubService.communitySlug(community.name);
            return slug.isNotEmpty &&
                (candidate == slug ||
                    candidate.contains(slug) ||
                    slug.contains(candidate));
          }).toList();
          final exact = matches.any((community) =>
              CommunityHubService.communitySlug(community.name) == slug);
          return AlertDialog(
            backgroundColor: cream,
            title: Text('Create your community',
                style: GoogleFonts.playfairDisplay(color: sage)),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('Look for a similar space first, or create a unique community. You can create up to 3.'),
                  TextField(
                    controller: name,
                    maxLength: 50,
                    onChanged: (_) => update(() {}),
                    decoration: const InputDecoration(labelText: 'Community name'),
                  ),
                  if (matches.isNotEmpty) ...[
                    const Align(
                      alignment: Alignment.centerLeft,
                      child: Text('Similar communities',
                          style: TextStyle(fontWeight: FontWeight.bold)),
                    ),
                    for (final match in matches.take(5))
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(match.name),
                        subtitle: Text(match.description, maxLines: 2,
                            overflow: TextOverflow.ellipsis),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () {
                          Navigator.pop(dialogContext);
                          _open(match);
                        },
                      ),
                  ],
                  TextField(
                    controller: description,
                    maxLength: 180,
                    maxLines: 2,
                    decoration: const InputDecoration(
                        labelText: 'Community description'),
                  ),
                  TextField(
                    controller: purpose,
                    maxLength: 300,
                    maxLines: 2,
                    decoration: const InputDecoration(
                        labelText: 'What makes this space unique?'),
                  ),
                  if (error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(error!,
                          style: const TextStyle(color: Colors.red)),
                    ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: saving ? null : () => Navigator.pop(dialogContext),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: saving || exact
                    ? null
                    : () async {
                        if (name.text.trim().length < 3 ||
                            description.text.trim().length < 15 ||
                            purpose.text.trim().length < 15) {
                          update(() => error =
                              'Add a name and descriptions of at least 15 characters.');
                          return;
                        }
                        update(() {
                          saving = true;
                          error = null;
                        });
                        try {
                          await hub.createMemberCommunity(
                            name: name.text,
                            description: description.text,
                            purpose: purpose.text,
                            reservedSlugs: existing
                                .map((community) =>
                                    CommunityHubService.communitySlug(
                                        community.name))
                                .toSet()..add('caregivers'),
                          );
                          if (!dialogContext.mounted) return;
                          Navigator.pop(dialogContext);
                          await _loadMemberCommunities();
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                  content: Text('Your community is ready to explore.')),
                            );
                          }
                        } on Object catch (exception) {
                          update(() => error = exception
                              .toString()
                              .replaceFirst('Bad state: ', ''));
                        } finally {
                          if (dialogContext.mounted) {
                            update(() => saving = false);
                          }
                        }
                      },
                child: Text(exact
                    ? 'Already exists'
                    : saving
                        ? 'Creating…'
                        : 'Create community'),
              ),
            ],
          );
        },
      ),
    );
    name.dispose();
    description.dispose();
    purpose.dispose();
  }

  Widget _premiumSectionHeader(String title, String? action,
      {VoidCallback? onAction}) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: Text(
            title,
            style: GoogleFonts.playfairDisplay(
              fontSize: 25,
              fontWeight: FontWeight.w700,
              color: ink,
            ),
          ),
        ),
        if (action != null)
          TextButton.icon(
            onPressed: onAction,
            style: TextButton.styleFrom(
              foregroundColor: gold,
              visualDensity: VisualDensity.compact,
            ),
            label: Text(action,
                style: const TextStyle(
                    fontSize: 11.5, fontWeight: FontWeight.w800)),
            icon: const Icon(Icons.arrow_forward_rounded, size: 15),
            iconAlignment: IconAlignment.end,
          ),
      ],
    );
  }

  Widget _joinedPremiumCard(VillageCommunity community) {
    return InkWell(
      onTap: () => _open(community),
      borderRadius: BorderRadius.circular(18),
      child: SizedBox(
        width: 154,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: Stack(
            fit: StackFit.expand,
            children: [
              community.imageUrl.isEmpty
                  ? _fallback()
                  : Image.network(community.imageUrl,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => _fallback()),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0x12000000), Color(0xD9000000)],
                    stops: [.35, 1],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Spacer(),
                    Text(
                      community.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.playfairDisplay(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        height: 1.05,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Row(
                      children: [
                        const Icon(Icons.people_outline_rounded,
                            color: Colors.white, size: 13),
                        const SizedBox(width: 4),
                        Text('${memberCounts[community.id] ?? 0} members',
                            style: const TextStyle(
                                color: Colors.white,
                                fontSize: 9.5,
                                fontWeight: FontWeight.w700)),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _pulseCard(VillagePost post) {
    return InkWell(
      onTap: () => Navigator.of(context)
          .push(MaterialPageRoute<void>(
              builder: (_) => VillageFeedScreen(initialSearch: post.question)))
          .then((_) => _loadPosts()),
      borderRadius: BorderRadius.circular(18),
      child: Container(
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: .76),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: line),
          boxShadow: const [
            BoxShadow(
              color: Color(0x0D172019),
              blurRadius: 16,
              offset: Offset(0, 5),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: const Color(0xFFE8EBDD),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(Icons.forum_outlined, color: sage),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(post.question,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.playfairDisplay(
                          fontSize: 16,
                          height: 1.12,
                          fontWeight: FontWeight.w700,
                          color: ink)),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 5,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(post.communityName ?? post.category,
                          style: const TextStyle(
                              fontSize: 10.5,
                              color: sage,
                              fontWeight: FontWeight.w700)),
                      if (post.needsSupport)
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF5EAD6),
                            borderRadius: BorderRadius.circular(99),
                          ),
                          child: const Text('Needs Support Today',
                              style: TextStyle(
                                  color: gold,
                                  fontSize: 9,
                                  fontWeight: FontWeight.w800)),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: sage),
          ],
        ),
      ),
    );
  }

  Widget _spotlightCard(VillageCommunity community) {
    return InkWell(
      onTap: () => _open(community),
      borderRadius: BorderRadius.circular(22),
      child: Container(
        height: 205,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: line),
        ),
        clipBehavior: Clip.antiAlias,
        child: Row(
          children: [
            Expanded(
              flex: 5,
              child: community.imageUrl.isEmpty
                  ? _fallback()
                  : Image.network(community.imageUrl,
                      fit: BoxFit.cover,
                      height: double.infinity,
                      errorBuilder: (_, __, ___) => _fallback()),
            ),
            Expanded(
              flex: 6,
              child: Padding(
                padding: const EdgeInsets.all(15),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('FEATURED COMMUNITY',
                        style: TextStyle(
                            color: gold,
                            fontSize: 8.5,
                            letterSpacing: 1.5,
                            fontWeight: FontWeight.w900)),
                    const SizedBox(height: 7),
                    Text(community.name,
                        style: GoogleFonts.playfairDisplay(
                            color: ink,
                            fontSize: 22,
                            fontWeight: FontWeight.w700)),
                    const SizedBox(height: 5),
                    Expanded(
                      child: Text(community.description,
                          maxLines: 4,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              color: Color(0xFF626A63),
                              fontSize: 11.5,
                              height: 1.35)),
                    ),
                    Text('${memberCounts[community.id] ?? 0} members',
                        style: const TextStyle(
                            color: sage,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800)),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: sage,
                        borderRadius: BorderRadius.circular(99),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text('Explore Community',
                              style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800)),
                          SizedBox(width: 5),
                          Icon(Icons.arrow_forward_rounded,
                              color: Colors.white, size: 13),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _communityChips(List<VillageCommunity> communities) {
    final items = communities;
    return Wrap(
      spacing: 8,
      runSpacing: 9,
      children: items.map((community) {
        final label = switch (community.id) {
          'moms' => 'Parenting',
          'career' => 'Work & Money',
          _ => community.name,
        };
        return ActionChip(
          avatar: Icon(_spaceIcon(community.id), color: sage, size: 17),
          label: Text(label),
          labelStyle: const TextStyle(
              color: ink, fontSize: 11, fontWeight: FontWeight.w700),
          backgroundColor: const Color(0xFFE9EEE4),
          side: BorderSide.none,
          shape: const StadiumBorder(),
          onPressed: () => _open(community),
        );
      }).toList(),
    );
  }

  Widget _previewCard({
    required IconData icon,
    required String eyebrow,
    required String title,
    required String action,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        height: 150,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: .72),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: line),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: sage, size: 23),
            const SizedBox(height: 9),
            Text(eyebrow,
                style: const TextStyle(
                    color: gold,
                    fontSize: 7.5,
                    letterSpacing: 1,
                    fontWeight: FontWeight.w900)),
            const SizedBox(height: 5),
            Text(title,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.playfairDisplay(
                    color: ink, fontSize: 15, fontWeight: FontWeight.w700)),
            const Spacer(),
            Text('$action  →',
                style: const TextStyle(
                    color: sage, fontSize: 10, fontWeight: FontWeight.w800)),
          ],
        ),
      ),
    );
  }

  void _showTrustSafety() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: cream,
      showDragHandle: true,
      builder: (_) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 4, 22, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.shield_outlined, color: sage, size: 30),
              const SizedBox(height: 10),
              Text('Trust & Safety',
                  style: GoogleFonts.playfairDisplay(
                      fontSize: 27,
                      fontWeight: FontWeight.w700,
                      color: ink)),
              const SizedBox(height: 8),
              const Text(
                'The Village is built for supportive conversation. You can post anonymously, report harmful content, block members, and find crisis support when you need it.',
                style: TextStyle(
                    color: Color(0xFF626A63), fontSize: 13, height: 1.5),
              ),
            ],
          ),
        ),
      ),
    );
  }

  VillageCommunity? _communityById(List<VillageCommunity> communities, String id) {
    for (final community in communities) {
      if (community.id == id) return community;
    }
    return null;
  }

  Widget _clubhousePager(List<VillageCommunity> items) => SizedBox(
        height: (MediaQuery.sizeOf(context).width * .86).clamp(280.0, 390.0).toDouble(),
        child: PageView.builder(
          controller: featurePager,
          itemCount: items.length,
          onPageChanged: (index) => setState(() => featuredIndex = index),
          itemBuilder: (_, index) => AnimatedBuilder(
            animation: featurePager,
            builder: (_, child) {
              final page = featurePager.hasClients
                  ? featurePager.page ?? featurePager.initialPage.toDouble()
                  : featurePager.initialPage.toDouble();
              final distance = (page - index).abs().clamp(0.0, 1.0);
              return Transform.scale(
                scale: 1 - (.075 * distance),
                child: Opacity(opacity: 1 - (.28 * distance), child: child),
              );
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 7),
              child: _clubhouseCard(items[index]),
            ),
          ),
        ),
      );

  Widget _clubhouseCard(VillageCommunity community) {
    final joinedAlready = joined.contains(community.id);
    return InkWell(
      onTap: () => _open(community),
      borderRadius: BorderRadius.circular(27),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(27),
        child: Stack(
          fit: StackFit.expand,
          children: [
            community.imageUrl.isEmpty
                ? _fallback()
                : Image.network(
                    community.imageUrl,
                     fit: BoxFit.cover,
                     frameBuilder: (_, child, frame, sync) => sync || frame != null ? child : _fallback(),
                     errorBuilder: (_, __, ___) => _fallback(),
                  ),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0x08000000), Color(0xEC000000)],
                  stops: [.28, 1],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(19, 18, 19, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  const Spacer(),
                  Text(
                    communityCarouselTagline(community),
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Color(0xFFFFE4B4),
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 2.2,
                    ),
                  ),
                  const SizedBox(height: 9),
                  Text(
                    community.name,
                    textAlign: TextAlign.center,
                    style: GoogleFonts.playfairDisplay(
                      color: Colors.white,
                      fontSize: 35,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 13),
                  FilledButton(
                    onPressed: membershipUpdates.contains(community.id) ? null : (!membershipReady || joinedAlready ? () => _open(community) : () => _toggleJoin(community)),
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFFD0A456),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 39,
                        vertical: 13,
                      ),
                      shape: const StadiumBorder(),
                    ),
                    child: Text(membershipUpdates.contains(community.id) ? 'Updating…' : (!membershipReady || joinedAlready ? 'Open' : 'Join')),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }



  Widget _carouselPosition(int count) {
    final position = (featuredIndex + 1).clamp(1, count);
    return Center(
      child: Semantics(
        label: 'Community $position of $count',
        excludeSemantics: true,
        child: Text(
          '$position / $count',
          style: const TextStyle(color: ink, fontSize: 12),
        ),
      ),
    );
  }

  Widget _quickSpaces(List<VillageCommunity> communities) => SizedBox(
        height: 78,
        child: LayoutBuilder(builder: (context, constraints) {
          final bubblesWidth = 60.0 * categoryGroups.length +
              12.0 * (categoryGroups.length - 1);
          final centered = constraints.maxWidth >= bubblesWidth + 38;
          final horizontalPadding = centered
              ? (constraints.maxWidth - bubblesWidth) / 2
              : 19.0;
          return ListView.separated(
          padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
          scrollDirection: Axis.horizontal,
          itemCount: categoryGroups.length,
          separatorBuilder: (_, __) => const SizedBox(width: 12),
          itemBuilder: (_, index) {
            final group = categoryGroups[index];
            return InkWell(
              onTap: () => _showCategory(group, communities),
              borderRadius: BorderRadius.circular(40),
              child: SizedBox(
                width: 60,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(child: Container(
                      width: 46,
                      height: 46,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: paleColor(group.name),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        _groupIcon(group.id),
                        color: sage,
                        size: 22,
                      ),
                    )),
                    const SizedBox(height: 4),
                    Text(
                      group.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: ink,
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
          );
        }),
      );

  IconData _groupIcon(String id) {
    return switch (id) {
      'women' => Icons.groups_2_outlined,
      'men' => Icons.people_alt_outlined,
      'parenting' => Icons.family_restroom_outlined,
      'wellness' => Icons.spa_outlined,
      'new_start' => Icons.auto_awesome_outlined,
      'faith' => Icons.volunteer_activism_outlined,
      _ => Icons.groups_2_outlined,
    };
  }

  void _showCategory(_CommunityGroup group, List<VillageCommunity> all) {
    final spaces = <VillageCommunity>[
      for (final id in group.communityIds)
        ...all.where((community) => community.id == id),
    ];
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: cream,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                group.name,
                style: GoogleFonts.playfairDisplay(
                  fontSize: 28,
                  fontWeight: FontWeight.w700,
                  color: ink,
                ),
              ),
              const SizedBox(height: 3),
              const Text(
                'Choose a community that fits what you need today.',
                style: TextStyle(color: Color(0xFF626A63)),
              ),
              const SizedBox(height: 12),
              for (final community in spaces)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(
                    backgroundColor: paleColor(community.category),
                    child: Icon(_spaceIcon(community.id), color: sage),
                  ),
                  title: Text(
                    community.name,
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  subtitle: Text(
                    community.description,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded, color: sage),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    _open(community);
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  IconData _spaceIcon(String id) {
    return switch (id) {
      'women' => Icons.groups_2_outlined,
      'men' => Icons.people_alt_outlined,
      'relationships' => Icons.favorite_border_rounded,
      'moms' => Icons.family_restroom_outlined,
      'love' => Icons.account_balance_wallet_outlined,
      'wellness' => Icons.spa_outlined,
      'new_beginnings' => Icons.auto_awesome_outlined,
      'personal_growth' => Icons.trending_up_outlined,
      'faith' => Icons.volunteer_activism_outlined,
      _ => Icons.groups_2_outlined,
    };
  }

  Widget _sectionHeading(String title, String subtitle) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: GoogleFonts.playfairDisplay(fontSize: 22, fontWeight: FontWeight.w700, color: ink)),
          const SizedBox(height: 3),
          Text(subtitle, style: const TextStyle(fontSize: 12, color: Color(0xFF626A63))),
        ],
      );

  Widget _joinFirstCard() => Container(
        padding: const EdgeInsets.all(17),
        decoration: BoxDecoration(color: const Color(0xFFE8EBDD), borderRadius: BorderRadius.circular(20)),
        child: Row(children: [
          Container(width: 43, height: 43, decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)), child: const Icon(Icons.groups_2_outlined, color: sage)),
          const SizedBox(width: 12),
          const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Your spaces will live here.', style: TextStyle(fontWeight: FontWeight.w900)),
            SizedBox(height: 3),
            Text('Join a community below to make this feel like home.', style: TextStyle(fontSize: 12, color: Color(0xFF626A63))),
          ])),
        ]),
      );

  Widget _yourSpaces(List<VillageCommunity> items) => SizedBox(
        height: 170,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: items.length,
          separatorBuilder: (_, __) => const SizedBox(width: 11),
          itemBuilder: (context, index) => _yourSpaceCard(items[index]),
        ),
      );

  Widget _yourSpaceCard(VillageCommunity community) {
    final count = memberCounts[community.id] ?? 0;
    return InkWell(
      onTap: () => _open(community),
      borderRadius: BorderRadius.circular(20),
      child: SizedBox(
        width: 232,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: Stack(fit: StackFit.expand, children: [
            community.imageUrl.isEmpty ? _fallback() : Image.network(community.imageUrl, fit: BoxFit.cover, errorBuilder: (context, error, stack) => _fallback()),
            const DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x12000000), Color(0xE7000000)]))),
            Padding(
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(99)), child: const Text('Your space', style: TextStyle(color: sage, fontSize: 10, fontWeight: FontWeight.w900))),
                const Spacer(),
                Text(community.name, style: GoogleFonts.playfairDisplay(fontSize: 23, fontWeight: FontWeight.w700, color: Colors.white)),
                const SizedBox(height: 2),
                Text(count == 0 ? 'Start the conversation' : count.toString() + ' members', style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w700)),
              ]),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _exploreCard(VillageCommunity community) {
    final joinedAlready = joined.contains(community.id);
    final count = memberCounts[community.id] ?? 0;
    return InkWell(
      onTap: () => _open(community),
      borderRadius: BorderRadius.circular(19),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(19), border: Border.all(color: line)),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            width: 46,
            height: 46,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: paleColor(community.category), borderRadius: BorderRadius.circular(15)),
            child: Text(community.name.substring(0, 1).toUpperCase(), style: GoogleFonts.playfairDisplay(color: sage, fontSize: 22, fontWeight: FontWeight.w700)),
          ),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(community.name, style: GoogleFonts.playfairDisplay(fontSize: 19, fontWeight: FontWeight.w700, color: ink)),
            const SizedBox(height: 2),
            Text(community.description, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, height: 1.35, color: Color(0xFF626A63))),
            const SizedBox(height: 7),
            Text(count == 0 ? 'New community' : count.toString() + ' members', style: const TextStyle(fontSize: 10.5, color: sage, fontWeight: FontWeight.w800)),
          ])),
          const SizedBox(width: 5),
          TextButton(
            onPressed: () => _toggleJoin(community),
            child: Text(joinedAlready ? 'Joined' : 'Join'),
          ),
        ]),
      ),
    );
  }

  Color paleColor(String category) {
    if (category == 'Men') return const Color(0xFFE4EDF1);
    if (category == 'Parenting') return const Color(0xFFFFEBD8);
    if (category == 'Mental Health') return const Color(0xFFE9EEE4);
    if (category == 'Grief') return const Color(0xFFEFE8EE);
    if (category == 'Faith') return const Color(0xFFF0E8D5);
    return const Color(0xFFF5EAD6);
  }

  Widget _upcomingStrip() => InkWell(
        onTap: () => setState(() => selected = 2),
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.all(17),
          decoration: BoxDecoration(color: sage, borderRadius: BorderRadius.circular(20)),
          child: Row(children: [
            const Icon(Icons.calendar_month_outlined, color: Color(0xFFFFE4B4), size: 28),
            const SizedBox(width: 12),
            const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Upcoming in the Village', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900)),
              SizedBox(height: 3),
              Text('See conversations and events happening in your community.', style: TextStyle(color: Color(0xFFE8F0E5), fontSize: 12)),
            ])),
            const Icon(Icons.arrow_forward_rounded, color: Colors.white),
          ]),
        ),
      );

  List<VillageCommunity> _merge(List<ManagedContentItem> managed) {
    final overrides = <String, ManagedContentItem>{};
    final custom = <VillageCommunity>[];
    for (final item in managed) {
      final builtinId = item.text('builtinId');
      if (builtinId.isNotEmpty) {
        overrides[builtinId] = item;
      } else {
        final name = item.text('name', item.text('title', 'Community'));
        custom.add(VillageCommunity('admin_${item.id}', name, item.text('description', 'A place to connect in the Village.'), item.text('category', name), item.text('imageUrl')));
      }
    }
    return [
      ...builtIns.map((base) {
        final override = overrides[base.id];
        if (override == null || base.id == lifeTogetherId) return base;
        return VillageCommunity(base.id, base.id == 'caregivers' ? base.name : override.text('name', base.name), base.id == 'caregivers' ? base.description : override.text('description', base.description), override.text('category', base.category), base.id == 'caregivers' ? base.imageUrl : override.text('imageUrl', base.imageUrl));
      }),
      ...custom,
    ];
  }

  List<VillageCommunity> _filter(List<VillageCommunity> items) {
    final filtered = query.isEmpty
        ? [...items]
        : items.where((c) => '${c.name} ${c.category} ${c.description} ${c.id == 'caregivers' ? 'caregiver caregivers caregiving' : ''}'.toLowerCase().contains(query)).toList();
    return filtered;
  }

  Widget _communityStream() {
    if (!admin.cloudReady) {
      return _twoRows(_filter(orderCommunityDirectory([...builtIns, ...memberCommunities])));
    }
    return StreamBuilder<List<ManagedContentItem>>(
      stream: admin.watchPublished('communities'),
      builder: (context, snapshot) => _twoRows(_filter(orderCommunityDirectory([
        ..._merge(snapshot.data ?? const <ManagedContentItem>[]),
        ...memberCommunities,
      ]))),
    );
  }

  Widget _twoRows(List<VillageCommunity> items) {
    if (items.isEmpty) return Container(padding: const EdgeInsets.all(18), child: const Text('No communities found. Try another search.'));
    return SizedBox(
      height: 304,
      child: GridView.builder(
        scrollDirection: Axis.horizontal,
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, mainAxisSpacing: 10, crossAxisSpacing: 10, childAspectRatio: .9),
        itemCount: items.length,
        itemBuilder: (context, index) => _communityCard(items[index]),
      ),
    );
  }

  Widget _communityCard(VillageCommunity community) {
    final count = memberCounts[community.id] ?? 0;
    final isJoined = joined.contains(community.id);
    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: Stack(
        fit: StackFit.expand,
        children: [
          community.imageUrl.isEmpty ? _fallback() : Image.network(community.imageUrl, fit: BoxFit.cover, errorBuilder: (context, error, stack) => _fallback()),
          const DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x16000000), Color(0xD8000000)]))),
          Padding(
            padding: const EdgeInsets.all(9),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Align(alignment: Alignment.topRight, child: InkWell(onTap: () => _toggleJoin(community), child: Container(padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)), child: Text(isJoined ? 'Joined' : 'Join', style: const TextStyle(color: sage, fontSize: 9, fontWeight: FontWeight.w800))))),
              const Spacer(),
              Text(community.name, maxLines: community.id == 'caregivers' ? 2 : 1, overflow: TextOverflow.ellipsis, style: GoogleFonts.playfairDisplay(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w700)),
              const SizedBox(height: 2),
              Text(community.description, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 9, height: 1.15)),
              const SizedBox(height: 4),
              Text('$count ${count == 1 ? 'member' : 'members'}', style: const TextStyle(color: Colors.white, fontSize: 8.5, fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              InkWell(onTap: () => _open(community), child: const Text('Enter community →', style: TextStyle(color: Colors.white, fontSize: 9.5, fontWeight: FontWeight.w800))),
            ]),
          ),
        ],
      ),
    );
  }

  Future<void> _toggleJoin(VillageCommunity community) async {
    if (!membershipReady || membershipUpdates.contains(community.id)) return;
    final joining = !joined.contains(community.id);
    setState(() => membershipUpdates.add(community.id));
    try {
      await hub.setCommunityMembership(community.id, joining);
      if (!mounted) return;
      membershipGeneration++;
      setState(() {
        if (joining) { joined.add(community.id); } else { joined.remove(community.id); }
        memberCounts[community.id] = ((memberCounts[community.id] ?? 0) + (joining ? 1 : -1)).clamp(0, 999999).toInt();
      });
    } on Object {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Could not update your membership. Please try again.'),
      ));
    } finally {
      if (mounted) setState(() => membershipUpdates.remove(community.id));
    }
  }

  Future<void> _open(VillageCommunity community) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) =>
      community.id == lifeTogetherId ? const JourneyPartnersScreen() :
      CommunityDetailScreen(id: community.id, name: community.name, description: community.description, category: community.category, imageUrl: community.imageUrl)));
    if (mounted) await _loadMemberships();
  }

  Widget _shopView() => Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 32),
            children: [
              Text(
                'Village Marketplace',
                style: GoogleFonts.playfairDisplay(
                  fontSize: 27,
                  fontWeight: FontWeight.w700,
                  color: ink,
                ),
              ),
              const SizedBox(height: 5),
              const Text(
                'Practical tools for everyday life.',
                style: TextStyle(color: Color(0xFF626A63), height: 1.4),
              ),
              const SizedBox(height: 20),
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: line),
                ),
                child: Column(
                  children: [
                    const CircleAvatar(
                      radius: 30,
                      backgroundColor: Color(0xFFE9EEE4),
                      child: Icon(Icons.storefront_outlined, color: sage, size: 30),
                    ),
                    const SizedBox(height: 18),
                    const Text(
                      'COMING SOON',
                      style: TextStyle(
                        color: gold,
                        fontSize: 10,
                        letterSpacing: 1.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Tools for your next chapter',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.playfairDisplay(
                        color: sage,
                        fontSize: 23,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      'Explore journals, workbooks, and practical guides here when the marketplace opens.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Color(0xFF626A63), height: 1.5),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );

  Widget _managedList(String type, String title, IconData icon) {
    if (!admin.cloudReady) return Center(child: Text(title));
    return StreamBuilder<List<ManagedContentItem>>(
      stream: admin.watchPublished(type),
      builder: (context, snapshot) {
        final items = snapshot.data ?? const <ManagedContentItem>[];
        return ListView(padding: const EdgeInsets.fromLTRB(20, 14, 20, 32), children: [Text(title, style: GoogleFonts.playfairDisplay(fontSize: 27, fontWeight: FontWeight.w700, color: ink)), const SizedBox(height: 14), if (items.isEmpty) Container(padding: const EdgeInsets.all(18), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)), child: const Text('More Village content is coming soon.')), for (final item in items) Container(margin: const EdgeInsets.only(bottom: 12), padding: const EdgeInsets.all(16), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), border: Border.all(color: line)), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Icon(icon, color: sage), const SizedBox(width: 12), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(item.text('title', item.text('name', 'Village')), style: GoogleFonts.inter(fontSize: 15, fontWeight: FontWeight.w800, color: ink)), const SizedBox(height: 4), Text(item.text('description', item.text('body', '')), maxLines: 5, overflow: TextOverflow.ellipsis, style: GoogleFonts.inter(fontSize: 12.5, height: 1.4))]))]))]);
      },
    );
  }

  Widget _fallback() => Container(color: sage, child: const Center(child: Icon(Icons.groups_2_outlined, color: Colors.white, size: 34)));
}

class _CommunityGroup {
  const _CommunityGroup(this.id, this.name, this.communityIds);
  final String id;
  final String name;
  final List<String> communityIds;
}
