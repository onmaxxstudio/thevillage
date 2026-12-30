import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../services/community_hub_service.dart';
import '../services/admin_content_service.dart';
import '../services/personalization_service.dart';
import '../services/village_community_catalog.dart';
import '../services/village_post_service.dart';

class PersonalizationScreen extends StatefulWidget {
  const PersonalizationScreen({super.key, this.onComplete, this.onboarding = false});
  final ValueChanged<OnboardingDestination>? onComplete;
  final bool onboarding;

  @override
  State<PersonalizationScreen> createState() => _PersonalizationScreenState();
}

class OnboardingDestination {
  const OnboardingDestination({this.community});
  const OnboardingDestination.explore() : community = null;
  final VillageCommunity? community;
}

class _PersonalizationScreenState extends State<PersonalizationScreen> {
  static const cream = Color(0xFFFAF5ED);
  static const sage = Color(0xFF35573B);
  static const paleSage = Color(0xFFE2E8D3);
  static const ink = Color(0xFF172019);
  static const line = Color(0xFFA7B197);

  final service = PersonalizationService();
  final hub = CommunityHubService();
  final postService = VillagePostService();
  final post = TextEditingController();
  final identityText = TextEditingController();
  static const identities = ['Woman', 'Man', 'Nonbinary', 'Self-describe', 'Prefer not to say'];
  static const goals = ['Support', 'Advice', 'Friendship', 'Growth', 'Sharing', 'Explore'];
  String identity = '';
  List<String> savedInterests = const [];
  final Set<String> selectedGoals = {};
  List<VillageCommunity> communities = villageCommunities;
  VillageCommunity? selected;
  bool all = false;
  bool loading = true;
  bool saving = false;
  bool periodTracking = false;
  bool posted = false;
  int step = 0;
  String? error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    post.dispose();
    identityText.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final saved = await service.load();
      if (!mounted) return;
      setState(() {
        identity = saved.identity;
        savedInterests = saved.interests;
        selectedGoals.addAll(saved.goals);
        periodTracking = saved.periodTracking;
        if (identity.startsWith('self:')) identityText.text = identity.substring(5);
        loading = false;
      });
    } on Object {
      if (mounted) setState(() => loading = false);
    }
    try {
      final managed = await AdminContentService().loadPublished('communities');
      final rows = await hub.memberCommunities();
      if (!mounted) return;
      final overrides = <String, ManagedContentItem>{};
      final custom = <VillageCommunity>[];
      for (final item in managed) {
        final builtinId = item.text('builtinId');
        if (builtinId.isNotEmpty) {
          overrides[builtinId] = item;
        } else {
          final name = item.text('name', item.text('title', 'Community'));
          custom.add(VillageCommunity('admin_${item.id}', name,
              item.text('description', 'A place to connect in the Village.'),
              item.text('category', name), item.text('imageUrl')));
        }
      }
      final catalog = [
        ...villageCommunities.map((base) {
          final item = overrides[base.id];
          if (item == null || base.id == lifeTogetherId) return base;
          return VillageCommunity(base.id, item.text('name', base.name),
              item.text('description', base.description),
              item.text('category', base.category), item.text('imageUrl', base.imageUrl));
        }),
        ...custom,
      ];
      final existing = catalog.map((c) => c.id).toSet();
      final extra = <VillageCommunity>[];
      for (final row in rows) {
        final id = (row['id'] ?? '').toString();
        final name = (row['name'] ?? '').toString();
        if (id.isNotEmpty && name.isNotEmpty && existing.add(id)) {
          extra.add(VillageCommunity(id, name, (row['description'] ?? '').toString(), name, ''));
        }
      }
      setState(() => communities = [...catalog, ...extra]);
    } on Object {
      // Built-in communities remain available if the directory cannot load.
    }
  }

  List<VillageCommunity> get ranked {
    final terms = <String>{
      if (identity == 'man') 'men',
      if (identity == 'woman') 'women',
      if (selectedGoals.contains('Friendship')) ...['friendship', lifeTogetherId],
      if (selectedGoals.contains('Support')) 'wellness',
      if (selectedGoals.contains('Advice')) 'relationships',
      if (selectedGoals.contains('Growth')) 'new_beginnings',
      if (selectedGoals.contains('Sharing')) 'caregivers',
    };
    int score(VillageCommunity c) => terms.contains(c.id) ? 1 : 0;
    final indexed = communities.asMap().entries.toList()
      ..sort((a, b) {
        final byScore = score(b.value).compareTo(score(a.value));
        return byScore != 0 ? byScore : a.key.compareTo(b.key);
      });
    return indexed.map((e) => e.value).toList();
  }

  Future<void> _finish({bool join = false, bool publish = false}) async {
    if (saving) return;
    final community = join ? selected : null;
    if (join && community == null) {
      setState(() => error = 'Choose a community first.');
      return;
    }
    final text = post.text.trim();
    if (publish && (text.length < 10 || text.length > 1500)) {
      setState(() => error = 'Write between 10 and 1,500 characters.');
      return;
    }
    setState(() { saving = true; error = null; });
    try {
      final storedIdentity = identity == 'Self-describe'
          ? (identityText.text.trim().isEmpty ? '' : 'self:${identityText.text.trim()}')
          : identity == 'Prefer not to say' ? '' : identity;
      if (community != null) {
        await hub.joinCommunity(community.id);
        if (publish && !posted && community.id != lifeTogetherId) {
          await postService.publish(
            question: text,
            category: community.category,
            audience: 'The Village',
            anonymous: false,
            needsSupport: selectedGoals.contains('Support'),
            supportIntent: selectedGoals.contains('Advice') ? 'Advice' : 'Conversation',
            welcomesPrayer: false,
            communityId: community.id,
            communityName: community.name,
          );
          posted = true;
        }
      }
      await service.save(VillagePersonalization(
        identity: storedIdentity,
        interests: savedInterests,
        goals: selectedGoals.toList(),
        periodTracking: periodTracking,
        completed: true,
      ));
      if (!mounted) return;
      if (widget.onComplete != null) {
        widget.onComplete!(OnboardingDestination(community: community));
      } else {
        Navigator.of(context).pop(true);
      }
    } on Object {
      if (!mounted) return;
      setState(() {
        saving = false;
        error = 'Could not finish. Please check your connection and try again.';
      });
    }
  }

  void _next() {
    if (!widget.onboarding) {
      _finish();
      return;
    }
    setState(() { step = 1; error = null; });
  }

  Widget _chip(String label, bool chosen, VoidCallback onTap) => ChoiceChip(
    label: Text(label),
    selected: chosen,
    onSelected: saving ? null : (_) => onTap(),
    selectedColor: paleSage,
    backgroundColor: cream,
    shape: StadiumBorder(side: BorderSide(color: chosen ? sage : line, width: 1.2)),
    showCheckmark: false,
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
    side: BorderSide(color: chosen ? sage : line, width: 1.2),
    labelStyle: TextStyle(color: chosen ? sage : ink, fontWeight: FontWeight.w600),
  );

  Widget _title(String title, String subtitle) => Padding(
    padding: const EdgeInsets.only(bottom: 20),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(title, style: GoogleFonts.playfairDisplay(color: sage, fontSize: 29, fontWeight: FontWeight.w600)),
      const SizedBox(height: 5),
      Text(subtitle, style: const TextStyle(color: ink, fontSize: 15)),
    ]),
  );

  Widget _button(String label, VoidCallback? action) => SizedBox(
    width: double.infinity, height: 50,
    child: FilledButton(
      style: FilledButton.styleFrom(backgroundColor: sage, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
      onPressed: saving ? null : action,
      child: saving ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)) : Text(label, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: cream,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 550),
            child: loading
                ? const Center(child: CircularProgressIndicator(color: sage))
                : ListView(
                    key: ValueKey(step),
                    padding: const EdgeInsets.fromLTRB(18, 12, 18, 20),
                    children: [
                      _brand(),
                      const SizedBox(height: 12),
                      if (widget.onboarding && step == 0) ...[
                        const Center(child: Text('Personalize · Step 2 of 2',
                          style: TextStyle(color: sage, fontSize: 14, fontWeight: FontWeight.w600))),
                        const SizedBox(height: 10),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: const LinearProgressIndicator(value: 0.92, minHeight: 5,
                            color: sage, backgroundColor: paleSage),
                        ),
                        const SizedBox(height: 19),
                      ],
                      if (step == 0) ..._preferences() else ..._matches(),
                      if (error != null) Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Text(error!, style: const TextStyle(color: Colors.red)),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }

  Widget _brand() => Column(children: [
    SvgPicture.asset('assets/images/village_olive_sprig.svg', width: 58, height: 31,
      fit: BoxFit.contain),
    const SizedBox(height: 1),
    Row(children: [
      const Expanded(child: Divider(color: line, endIndent: 12)),
      Flexible(child: Text('Ask the Village', textAlign: TextAlign.center,
        style: GoogleFonts.playfairDisplay(color: sage, fontSize: 25, fontWeight: FontWeight.w600))),
      const Expanded(child: Divider(color: line, indent: 12)),
    ]),
  ]);

  IconData _goalIcon(String goal) {
    switch (goal) {
      case 'Support': return Icons.volunteer_activism_outlined;
      case 'Advice': return Icons.chat_bubble_outline_rounded;
      case 'Friendship': return Icons.groups_outlined;
      case 'Growth': return Icons.eco_outlined;
      case 'Sharing': return Icons.share_outlined;
      default: return Icons.explore_outlined;
    }
  }

  Widget _goalCard(String goal, double width) {
    final chosen = selectedGoals.contains(goal);
    return Semantics(
      button: true,
      selected: chosen,
      child: InkWell(
        borderRadius: BorderRadius.circular(15),
        onTap: saving ? null : () => setState(() {
          if (!selectedGoals.remove(goal)) selectedGoals.add(goal);
        }),
        child: Container(
          width: width,
          constraints: const BoxConstraints(minHeight: 56),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: chosen ? paleSage : cream,
            borderRadius: BorderRadius.circular(15),
            border: Border.all(color: chosen ? sage : line, width: chosen ? 1.6 : 1.2),
          ),
          child: Row(children: [
            Icon(_goalIcon(goal), size: 25, color: sage),
            const SizedBox(width: 7),
            Expanded(child: Text(goal, style: const TextStyle(
              color: ink, fontSize: 15, fontWeight: FontWeight.w600))),
            if (chosen) const Icon(Icons.check_circle, color: sage, size: 17),
          ]),
        ),
      ),
    );
  }

  List<Widget> _preferences() => [
    Text('Find your Village', style: GoogleFonts.playfairDisplay(
      color: sage, fontSize: 37, fontWeight: FontWeight.w600, height: 1.12)),
    const SizedBox(height: 6),
    const Text('Tell us what you need. We’ll help you find your people.',
      style: TextStyle(color: Color(0xFF585648), fontSize: 15, height: 1.35)),
    const SizedBox(height: 23),
    Text('What brings you here?', style: GoogleFonts.playfairDisplay(
      color: ink, fontSize: 24, fontWeight: FontWeight.w600)),
    const SizedBox(height: 3),
    const Text('Choose as many as you like.',
      style: TextStyle(color: Color(0xFF585648), fontSize: 15)),
    const SizedBox(height: 12),
    LayoutBuilder(builder: (context, constraints) {
      const gap = 9.0;
      final scale = MediaQuery.textScalerOf(context).scale(15) / 15;
      final columns = constraints.maxWidth < 310 * scale ? 1 : 2;
      final width = (constraints.maxWidth - gap * (columns - 1)) / columns;
      return Wrap(spacing: gap, runSpacing: gap, children: [
        for (final goal in goals) _goalCard(goal, width),
      ]);
    }),
    const SizedBox(height: 21),
    Text.rich(TextSpan(
      text: 'How do you identify?',
      style: GoogleFonts.playfairDisplay(color: ink, fontSize: 21, fontWeight: FontWeight.w600),
      children: [TextSpan(text: ' (Optional)', style: GoogleFonts.inter(
        color: const Color(0xFF585648), fontSize: 15, fontWeight: FontWeight.w400))],
    )),
    const SizedBox(height: 9),
    Wrap(spacing: 8, runSpacing: 7, children: [
      for (final item in identities)
        _chip(item, identity == item.toLowerCase() || (item == 'Self-describe' && identity.startsWith('self:')), () {
          setState(() => identity = item == 'Self-describe' ? 'self:' : item.toLowerCase());
        }),
    ]),
    if (identity.startsWith('self:')) ...[
      const SizedBox(height: 8),
      TextField(controller: identityText, maxLength: 60,
        decoration: const InputDecoration(labelText: 'Describe yourself (optional)')),
    ],
    const SizedBox(height: 22),
    if (widget.onboarding)
      SizedBox(
        width: double.infinity,
        height: 54,
        child: FilledButton(
          style: FilledButton.styleFrom(backgroundColor: sage,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
          onPressed: saving ? null : _next,
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Flexible(child: Text('Find my communities', textAlign: TextAlign.center,
              style: GoogleFonts.playfairDisplay(color: Colors.white, fontSize: 20,
                fontWeight: FontWeight.w600))),
            const SizedBox(width: 9),
            const Icon(Icons.arrow_forward_rounded, size: 21),
          ]),
        ),
      )
    else
      _button('Save preferences', _next),
    if (widget.onboarding)
      Center(child: TextButton(onPressed: saving ? null : () => _finish(),
        child: const Text('Skip personalization', style: TextStyle(color: sage)))),
  ];

  List<Widget> _matches() {
    final matches = ranked;
    return [
      Align(alignment: Alignment.centerLeft, child: IconButton(
        tooltip: 'Back', onPressed: saving ? null : () => setState(() { step = 0; error = null; }),
        icon: const Icon(Icons.arrow_back, color: sage),
      )),
      _title('Your community matches', 'Choose a space to join.'),
      for (final community in (all ? matches : matches.take(3)))
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: saving ? null : () => setState(() { selected = community; error = null; }),
            child: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: selected?.id == community.id ? paleSage : Colors.white,
                border: Border.all(color: selected?.id == community.id ? sage : line),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(9),
                  child: SizedBox(width: 64, height: 52, child: community.imageUrl.isEmpty
                      ? const ColoredBox(color: paleSage, child: Icon(Icons.groups_outlined, color: sage))
                      : Image.network(community.imageUrl, fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => const ColoredBox(color: paleSage, child: Icon(Icons.groups_outlined, color: sage)))),
                ),
                const SizedBox(width: 12),
                Expanded(child: Text(community.name, style: const TextStyle(color: ink, fontWeight: FontWeight.w700))),
                Icon(selected?.id == community.id ? Icons.check_circle : Icons.circle_outlined, color: sage),
              ]),
            ),
          ),
        ),
      TextButton(onPressed: saving ? null : () => setState(() => all = !all),
        child: Text(all ? 'Show fewer' : 'View all communities')),
      const SizedBox(height: 12),
      if (selected?.id == lifeTogetherId) ...[
        const Text('Create your anonymous journey request after joining Life Together.'),
        const SizedBox(height: 12),
        _button('Join Life Together', () => _finish(join: true)),
      ] else ...[
      const Text('What do you need today? (Optional)', style: TextStyle(color: ink, fontWeight: FontWeight.w700)),
      const SizedBox(height: 8),
      TextField(controller: post, maxLength: 1500, minLines: 2, maxLines: 4,
        decoration: const InputDecoration(
          hintText: 'I’m looking for advice on…',
          border: OutlineInputBorder(),
        )),
      const Text('Posts can be seen by signed-in Village members.', style: TextStyle(color: ink, fontSize: 12)),
      const SizedBox(height: 14),
      _button('Join & Post', () => _finish(join: true, publish: true)),
      TextButton(onPressed: saving ? null : () => _finish(join: true), child: const Text('Join without posting')),
      ],
      TextButton(onPressed: saving ? null : () => _finish(), child: const Text('Skip for now')),
    ];
  }
}
