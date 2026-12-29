import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../widgets/village_tab_header.dart';
import '../widgets/village_responsive_layout.dart';
import 'package:google_fonts/google_fonts.dart';

import '../services/village_post_service.dart';
import '../data/village_starters.dart';
import '../data/village_topic_filter.dart';
import '../data/village_conversation_types.dart';
import '../services/community_hub_service.dart';
import 'share_village_screen.dart';
import '../services/profile_service.dart';
import '../services/safety_service.dart';
import '../services/notification_service.dart';
import '../services/private_message_service.dart';
import '../widgets/village_avatar.dart';
import '../widgets/village_board_layout.dart';
import '../widgets/home_overview_layout.dart';
import '../widgets/village_starter_carousel.dart';
import '../widgets/village_conversation_page.dart';
import '../widgets/village_reply_field.dart';
import '../navigation/village_navigation_scope.dart';
import 'ask_village_screen.dart';
import 'anonymous_activity_screen.dart';
import '../services/anonymous_identity_service.dart';
import 'notifications_screen.dart';
import 'private_messages_screen.dart';

class VillageFeedScreen extends StatefulWidget {
  const VillageFeedScreen({
    super.key,
    this.initialFilter = 'All',
    this.initialSearch = '',
    this.embedded = false,
  });

  final String initialFilter;
  final String initialSearch;
  final bool embedded;

  @override
  State<VillageFeedScreen> createState() => _VillageFeedScreenState();
}

class _VillageFeedScreenState extends State<VillageFeedScreen> {
  static const cream = Color(0xFFFFFAF1);
  static const sage = Color(0xFF355C3B);
  static const paleSage = Color(0xFFE8EBDD);
  static const gold = Color(0xFFB78943);
  static const blush = Color(0xFFF3E2DD);
  static const ink = Color(0xFF172019);
  static const line = Color(0xFFE3D8C9);

  final VillagePostService service = VillagePostService();
  final SafetyService safetyService = SafetyService();
  final TextEditingController searchController = TextEditingController();
  List<VillagePost> posts = [];
  bool loading = true;
  bool loadFailed = false;
  int _loadGeneration = 0;
  String currentUsername = 'VillageMember';
  final Map<String, String> usernamesByUid = {};
  late String filter;
  String selectedTopic = 'All Topics';
  String sort = 'For You';
  String? conversationType;
  String? communityFilter;
  Set<String> joinedVillages = {};
  bool showSearch = false;
  bool postingStarter = false;

  static const filters = [
    'All',
    'My Posts',
    'Saved',
    'Needs Support',
    'Needs a Reply',
  ];

  static const browseTopics = [
    ('All Topics', Icons.grid_view_rounded),
    ('Men', Icons.male_rounded),
    ('Women', Icons.female_rounded),
    ('Relationships & Dating', Icons.favorite_border_rounded),
    ('Family & Parenting', Icons.people_outline_rounded),
    ('Mental Wellness', Icons.spa_outlined),
    ('Friendship', Icons.group_outlined),
    ('Work & Money', Icons.work_outline_rounded),
    ('Life Changes & Growth', Icons.eco_outlined),
    ('Health & Self-Care', Icons.self_improvement_rounded),
    ('Faith', Icons.church_outlined),
    ('Other', Icons.more_horiz_rounded),
  ];

  @override
  void initState() {
    super.initState();
    AnonymousIdentityService.legacyLabels().then((labels) {
      if (mounted) setState(() => anonymousLabels = labels);
    }).catchError((Object _) {});
    filter = filters.contains(widget.initialFilter) ? widget.initialFilter : 'All';
    searchController.text = widget.initialSearch;
    searchController.addListener(_refresh);
    currentUsername =
        ProfileService.usernameNotifier.value ?? 'VillageMember';
    ProfileService.usernameNotifier.addListener(_usernameChanged);
    ProfileService.currentUsername();
    showSearch = widget.initialSearch.isNotEmpty;
    _load();
  }

  int? _lastSelectedTab;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final selected = VillageNavigationScope.maybeOf(context)?.selectedIndex;
    final previous = _lastSelectedTab;
    _lastSelectedTab = selected;
    if (selected == 3 && previous != null && previous != 3) {
      _load();
    }
  }

  Map<String, String> anonymousLabels = {};

  String get currentHandle => '@$currentUsername';

  void _usernameChanged() {
    final username = ProfileService.usernameNotifier.value?.trim();
    if (!mounted || username == null || username.isEmpty) return;
    setState(() => currentUsername = username);
  }

  String _postAuthor(VillagePost post) {
    if ((post.author == 'Anonymous Neighbor' || AnonymousIdentityService.isAlias(post.author))) return anonymousLabels[post.author] ?? post.author;
    if (post.isMine) return currentHandle;
    final latestUsername = usernamesByUid[post.authorUid];
    return latestUsername == null ? post.author : '@$latestUsername';
  }

  String _replyAuthor(VillageReply reply) {
    if ((reply.author == 'Anonymous Neighbor' || AnonymousIdentityService.isAlias(reply.author))) return anonymousLabels[reply.author] ?? reply.author;
    final currentUid = FirebaseAuth.instance.currentUser?.uid;
    final isMyReply = reply.authorUid == currentUid;
    if (isMyReply) return currentHandle;
    final latestUsername = usernamesByUid[reply.authorUid];
    return latestUsername == null ? reply.author : '@$latestUsername';
  }

  Future<void> _loadPublicUsernames(
      Iterable<VillagePost> values, int generation) async {
    final ids = <String>{};
    final currentUid = FirebaseAuth.instance.currentUser?.uid;
    for (final post in values) {
      if (post.authorUid != null) ids.add(post.authorUid!);
      for (final reply in post.replies) {
        if (reply.authorUid != null) ids.add(reply.authorUid!);
      }
    }
    ids.remove(currentUid);
    ids.remove('');
    final pending = ids.toList();
    // Resolve optional display names in small batches after the feed is visible.
    for (var offset = 0; offset < pending.length; offset += 12) {
      if (!mounted || generation != _loadGeneration) return;
      final resolved = await Future.wait(
        pending.skip(offset).take(12).map((uid) async {
          try {
            return MapEntry(uid, await ProfileService.publicUsername(uid));
          } on Object {
            return MapEntry<String, String?>(uid, null);
          }
        }),
      );
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        for (final entry in resolved) {
          final username = entry.value;
          if (username == null) {
            usernamesByUid.remove(entry.key);
          } else {
            usernamesByUid[entry.key] = username;
          }
        }
      });
    }
  }

  void _refresh() => setState(() {});

  Future<void> _load() async {
    final generation = ++_loadGeneration;
    CommunityHubService().joinedCommunities().then((values) {
      if (mounted && generation == _loadGeneration) {
        setState(() => joinedVillages = values);
      }
    }).catchError((Object _) {});
    if (loadFailed && mounted) {
      setState(() {
        loading = true;
        loadFailed = false;
      });
    }
    try {
      final visibleSaved = await loadVisibleVillagePosts(
        readPosts: service.load,
        readBlockedIds: safetyService.blockedUserIds,
      );
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        posts = visibleSaved;
        posts.sort((a, b) => b.createdAt.compareTo(a.createdAt));
        loading = false;
        loadFailed = false;
      });
      // Names must not delay feed rendering or pull-to-refresh completion.
      _loadPublicUsernames(visibleSaved, generation);
    } on Object {
      if (!mounted || generation != _loadGeneration) return;
      // Never display unfiltered posts if the block list could not be loaded.
      setState(() {
        posts = [];
        loading = false;
        loadFailed = true;
      });
    }
  }

  // A reply revives a conversation without altering its original date or history.
  DateTime _lastConversationActivity(VillagePost post) {
    var latest = post.createdAt;
    for (final reply in post.replies) {
      if (reply.createdAt.isAfter(latest)) latest = reply.createdAt;
    }
    return latest;
  }

  bool _canRevive(VillagePost post) =>
      DateTime.now().difference(_lastConversationActivity(post)).inDays >= 60;

  List<VillagePost> get visiblePosts {
    final query = searchController.text.trim().toLowerCase();
    final visible = posts.where((post) {
      final matchesFilter = switch (filter) {
        'My Posts' => post.isMine,
        'Saved' => post.saved,
        'Needs Support' => post.needsSupport,
        'Needs a Reply' => post.replies.isEmpty,
        _ => true,
      };
      final matchesTopic = matchesVillageTopic(
        selectedTopic,
        category: post.category,
        communityId: post.communityId,
        communityName: post.communityName,
      );
      final matchesSearch = query.isEmpty ||
          post.question.toLowerCase().contains(query) ||
          post.category.toLowerCase().contains(query) ||
          (post.communityName?.toLowerCase().contains(query) ?? false) ||
          _postAuthor(post).toLowerCase().contains(query);
      return matchesFilter && matchesTopic && matchesSearch &&
          (conversationType == null || post.category == conversationType) &&
          (communityFilter == null || post.communityId == communityFilter ||
              post.communityName == villagePublicDestinations[communityFilter]) &&
          (sort != 'My Villages' || joinedVillages.contains(post.communityId));
    }).toList();
    visible.sort(switch (sort) {
      'Trending' => (a, b) {
        final scoreA = a.supportCount + a.replies.length * 2;
        final scoreB = b.supportCount + b.replies.length * 2;
        final score = scoreB.compareTo(scoreA);
        return score == 0 ? _lastConversationActivity(b).compareTo(_lastConversationActivity(a)) : score;
      },
      'For You' => (a, b) {
        final aJoined = joinedVillages.contains(a.communityId) ? 1 : 0;
        final bJoined = joinedVillages.contains(b.communityId) ? 1 : 0;
        final relevance = bJoined.compareTo(aJoined);
        return relevance == 0 ? _lastConversationActivity(b).compareTo(_lastConversationActivity(a)) : relevance;
      },
      'Most Supported' =>
        (a, b) => b.supportCount.compareTo(a.supportCount),
      'Most Replies' =>
        (a, b) => b.replies.length.compareTo(a.replies.length),
      _ => (a, b) => _lastConversationActivity(b).compareTo(_lastConversationActivity(a)),
    });
    return visible;
  }

  String _normalizedCategory(String value) => switch (value) {
        'Relationship & dating' || 'Relationships' =>
          'Relationships & Dating',
        'Family & parenting' || 'Parenting' => 'Family & Parenting',
        'Mental wellbeing' || 'Mental Health' => 'Mental Wellness',
        'Friendship & social life' => 'Friendship',
        'Work & money' || 'Work & School' => 'Work & Money',
        'Life changes' || 'Life & Growth' => 'Life Changes & Growth',
        'Health & self-care' => 'Health & Self-Care',
        'Something else' => 'Other',
        _ => value,
      };

  Future<void> _persistMine() {
    return service.save(posts);
  }

  final Set<String> _supportPending = {};

  Future<void> _toggleSupport(VillagePost post) async {
    if (post.supportedByMe || _supportPending.contains(post.id)) return;
    setState(() => _supportPending.add(post.id));
    try {
      final updated = await service.support(post);
      if (!mounted) return;
      final index = posts.indexWhere((item) => item.id == post.id);
      if (index >= 0) {
        setState(() => posts[index] = posts[index].copyWith(
          supportCount: updated.supportCount, supportedByMe: true));
      }
      try {
        await service.notifyPostOwner(post: updated, type: 'post_support');
      } on Object {
        // The support is already saved even if a notification cannot send.
      }
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(error is PostValidationException ? error.message
            : 'Could not save your support. Please try again.'),
      ));
    } finally {
      if (mounted) setState(() => _supportPending.remove(post.id));
    }
  }

  Future<void> _toggleSaved(VillagePost post) async {
    final index = posts.indexWhere((item) => item.id == post.id);
    if (index < 0) return;
    setState(() => posts[index] = post.copyWith(saved: !post.saved));
    await _persistMine();
  }

  bool openingAnonymousActivity = false;

  Future<void> _openMyAnonymousActivity() async {
    if (openingAnonymousActivity) return;
    setState(() => openingAnonymousActivity = true);
    try {
      final name = await AnonymousIdentityService.currentName();
      if (!mounted) return;
      await Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => AnonymousActivityScreen(name: name, isOwner: true)));
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not load your anonymous activity. Please try again.')));
    } finally {
      if (mounted) setState(() => openingAnonymousActivity = false);
    }
  }

  void _openAnonymousActivity(String name, {BuildContext? from}) {
    Navigator.of(from ?? context).push(MaterialPageRoute<void>(builder: (_) => AnonymousActivityScreen(name: anonymousLabels[name] ?? name)));
  }

  Future<void> _openReplies(VillagePost post) async {
    await Navigator.of(context, rootNavigator: true).push(MaterialPageRoute<void>(
      builder: (_) => VillageConversationPage(
        currentHandle: currentHandle,
        discussionBuilder: (pageContext, refresh) {
          final index = posts.indexWhere((item) => item.id == post.id);
          if (index < 0) {
            return const Text('This conversation is no longer available.');
          }
          final activePost = posts[index];
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (activePost.communityName?.trim().isNotEmpty ?? false) ...[
                _communityOrigin(activePost),
                const SizedBox(height: 14),
              ],
              Row(
                children: [
                  VillageAvatar(
                    uid: activePost.authorUid,
                    radius: 20,
                    anonymous: activePost.author == 'Anonymous Neighbor' ||
                        AnonymousIdentityService.isAlias(activePost.author),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      '${_postAuthor(activePost)}  •  ${_timeLabel(activePost.createdAt)}',
                      style: const TextStyle(color: sage, fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerLeft,
                child: _label(activePost.category, blush),
              ),
              if (activePost.supportIntent != 'Open conversation')
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text('Looking for: ${activePost.supportIntent}',
                    style: const TextStyle(color: sage, fontWeight: FontWeight.w600)),
                ),
              const SizedBox(height: 12),
              SelectableText(
                activePost.question,
                style: GoogleFonts.playfairDisplay(
                  color: ink,
                  fontSize: 25,
                  height: 1.35,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 20),
              const Divider(),
              const SizedBox(height: 8),
              Text(
                'Replies (${activePost.replies.length})',
                style: GoogleFonts.playfairDisplay(
                  fontSize: 22,
                  color: sage,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 12),
              if (activePost.replies.isEmpty)
                const Text('Be the first person to respond with care.')
              else
                for (final existing in activePost.replies) ...[
                  _replyTile(
                    activePost.id,
                    existing,
                    onChanged: refresh,
                    from: pageContext,
                  ),
                  const SizedBox(height: 8),
                ],
            ],
          );
        },
        onSubmit: (text, anonymous) => _submitConversationReply(
          post.id, text, anonymous,
        ),
      ),
    ));
  }

  Future<String?> _submitConversationReply(
    String postId, String text, bool anonymous,
  ) async {
    try {
      await service.guardReply();
    } on PostValidationException catch (error) {
      return error.message;
    }
    String author = currentHandle;
    if (anonymous) {
      try {
        author = await AnonymousIdentityService.currentName();
      } on Object {
        return 'Could not load your anonymous name. Please try again.';
      }
    }
    if (!mounted) return 'This conversation is no longer available.';
    final index = posts.indexWhere((item) => item.id == postId);
    if (index < 0) return 'This conversation is no longer available.';
    final now = DateTime.now();
    final reply = VillageReply(
      id: now.microsecondsSinceEpoch.toString(),
      text: text,
      author: author,
      authorUid: anonymous ? null : FirebaseAuth.instance.currentUser?.uid,
      createdAt: now,
    );
    final updated = posts[index].copyWith(replies: [...posts[index].replies, reply]);
    setState(() => posts[index] = updated);
    try {
      await _persistMine();
    } on Object {
      if (mounted) {
        final latest = posts.indexWhere((item) => item.id == postId);
        if (latest >= 0) {
          setState(() => posts[latest] = posts[latest].copyWith(
            replies: posts[latest].replies.where((item) => item.id != reply.id).toList(),
          ));
        }
      }
      return 'Could not post your reply. Please try again.';
    }
    try {
      await service.recordReply();
      await service.notifyPostOwner(post: updated, type: 'post_reply');
    } on Object {
      // The reply is already saved even if notification or rate-limit bookkeeping fails.
    }
    return null;
  }

  Future<void> _toggleReplySupport(String postId, String replyId) async {
    final postIndex = posts.indexWhere((item) => item.id == postId);
    if (postIndex < 0) return;
    final currentPost = posts[postIndex];
    final replyIndex =
        currentPost.replies.indexWhere((item) => item.id == replyId);
    if (replyIndex < 0) return;
    final currentReply = currentPost.replies[replyIndex];
    final key = '$postId/$replyId';
    if (currentReply.supportedByMe || _supportPending.contains(key)) return;
    setState(() => _supportPending.add(key));
    try {
      final updated = await service.supportReply(postId, replyId);
      if (!mounted) return;
      final latestIndex = posts.indexWhere((post) => post.id == postId);
      if (latestIndex < 0) return;
      final latest = posts[latestIndex];
      setState(() {
        posts[latestIndex] = latest.copyWith(replies: [
          for (final reply in latest.replies) reply.id == replyId ? updated : reply,
        ]);
      });
    } on Object {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not save support. Please try again.')));
    } finally {
      if (mounted) setState(() => _supportPending.remove(key));
    }
  }


  Future<void> _deletePost(VillagePost post) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: cream,
        title: const Text('Delete this post?'),
        content: const Text(
          'This permanently removes it from the Village and My Posts.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Keep It'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await service.delete(post);
    } on Object {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('This post could not be deleted. Please try again.'),
        ),
      );
      return;
    }
    if (!mounted) return;
    setState(() => posts.removeWhere((item) => item.id == post.id));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Post deleted.')),
    );
  }

  Future<void> _editPost(VillagePost post) async {
    final controller = TextEditingController(text: post.question);
    var category = _normalizedCategory(post.category);
    var intent = post.supportIntent;
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          backgroundColor: cream,
          title: const Text('Edit your post'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: controller,
                  minLines: 4,
                  maxLines: 8,
                  maxLength: 1500,
                  decoration: const InputDecoration(
                    labelText: 'Your question',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: category,
                  decoration: const InputDecoration(labelText: 'Category'),
                  isExpanded: true,
                  items: <String>{
                    category,
                    for (final type in villageConversationTypes) type.$1,
                    'Relationships & Dating',
                    'Men',
                    'Women',
                    'Family & Parenting',
                    'Mental Wellness',
                    'Friendship',
                    'Work & Money',
                    'Life Changes & Growth',
                    'Health & Self-Care',
                    'Faith',
                    'Other',
                  }.map((value) => DropdownMenuItem(
                    value: value,
                    child: Text(value),
                  )).toList(),
                  onChanged: (value) {
                    if (value != null) setDialogState(() => category = value);
                  },
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: intent,
                  decoration: const InputDecoration(labelText: 'Support wanted'),
                  isExpanded: true,
                  items: <String>{
                    intent,
                    for (final response in villageResponsePreferences) response.$2,
                    'Advice', 'Just listen', 'Encouragement', 'Prayer',
                    'Practical help', 'Open conversation',
                  }.map((value) => DropdownMenuItem(
                    value: value,
                    child: Text(value),
                  )).toList(),
                  onChanged: (value) {
                    if (value != null) setDialogState(() => intent = value);
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Save Changes'),
            ),
          ],
        ),
      ),
    );
    if (saved != true) {
      controller.dispose();
      return;
    }
    try {
      final updated = await service.edit(
        post,
        question: controller.text,
        category: category,
        supportIntent: intent,
      );
      final index = posts.indexWhere((item) => item.id == post.id);
      if (mounted && index >= 0) {
        setState(() => posts[index] = updated);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Your post was updated.')),
        );
      }
    } on PostValidationException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(error.message)),
        );
      }
    } on Object {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not update this post. Try again.')),
        );
      }
    } finally {
      controller.dispose();
    }
  }

  Future<void> _report(VillagePost post) async {
    var reason = 'Harassment';
    final detailsController = TextEditingController();
    final submitted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          backgroundColor: cream,
          title: const Text('Report this post'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: reason,
                decoration: const InputDecoration(labelText: 'Reason'),
                items: const [
                  'Harassment',
                  'Hate or discrimination',
                  'Dangerous advice',
                  'Spam or scam',
                  'Privacy concern',
                  'Other',
                ]
                    .map((value) => DropdownMenuItem(
                          value: value,
                          child: Text(value),
                        ))
                    .toList(),
                onChanged: (value) {
                  if (value != null) {
                    setDialogState(() => reason = value);
                  }
                },
              ),
              const SizedBox(height: 12),
              TextField(
                controller: detailsController,
                maxLength: 500,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Additional details (optional)',
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              style: FilledButton.styleFrom(backgroundColor: sage),
              child: const Text('Submit Report'),
            ),
          ],
        ),
      ),
    );
    if (submitted != true) {
      detailsController.dispose();
      return;
    }
    try {
      await safetyService.report(
        targetType: 'post',
        targetId: post.id,
        reason: reason,
        reportedUid: post.authorUid,
        details: detailsController.text,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Thank you. This post was sent for safety review.'),
        ),
      );
    } on Object {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not send the report. Try again.')),
      );
    } finally {
      detailsController.dispose();
    }
  }

  Future<void> _blockAuthor(VillagePost post) async {
    final uid = post.authorUid;
    if (uid == null) return;
    await safetyService.blockUser(uid: uid, username: post.author);
    if (!mounted) return;
    setState(() => posts.removeWhere((item) => item.authorUid == uid));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('${post.author} was blocked.')),
    );
  }

  Future<void> _reportReply(VillageReply reply, {BuildContext? from}) async {
    final reason = await showModalBottomSheet<String>(
      context: from ?? context,
      backgroundColor: cream,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 2, 18, 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Why are you reporting this reply?',
                style: GoogleFonts.playfairDisplay(
                  color: sage,
                  fontSize: 24,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              for (final option in const [
                'Harassment',
                'Hate or discrimination',
                'Dangerous advice',
                'Spam or scam',
                'Privacy concern',
                'Other',
              ])
                ListTile(
                  title: Text(option),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => Navigator.pop(sheetContext, option),
                ),
            ],
          ),
        ),
      ),
    );
    if (reason == null || !mounted) return;
    try {
      await safetyService.report(
        targetType: 'reply',
        targetId: reply.id,
        reason: reason,
        reportedUid: reply.authorUid,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Thank you. This reply was sent for safety review.')),
      );
    } on Object {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not send the report. Try again.')),
      );
    }
  }

  Future<void> _blockReplyAuthor(VillageReply reply) async {
    final uid = reply.authorUid;
    if (uid == null) return;
    await safetyService.blockUser(uid: uid, username: reply.author);
    if (!mounted) return;
    await _load();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('${reply.author} was blocked.')),
    );
  }

  Future<void> _messageReplyAuthor(String postId, VillageReply reply, {BuildContext? from}) async {
    final recipientUid = reply.authorUid;
    final currentUid = FirebaseAuth.instance.currentUser?.uid;
    if (recipientUid == null || recipientUid.isEmpty || recipientUid == currentUid) return;
    final postIndex = posts.indexWhere((item) => item.id == postId);
    if (postIndex < 0) return;
    final post = posts[postIndex];
    final excerpt = String.fromCharCodes(reply.text.trim().runes.take(500));
    try {
      final conversationId = await PrivateMessageService().openOrCreate(
        otherUid: recipientUid,
        sourceType: post.communityId == null ? 'village' : 'community',
        communityId: post.communityId ?? '',
        communityName: post.communityName ?? '',
        sourcePostId: post.id,
        sourcePostExcerpt: post.question,
        commentExcerpt: excerpt,
      );
      if (!mounted || (from != null && !from.mounted)) return;
      await Navigator.of(from ?? context).push(MaterialPageRoute<void>(
        builder: (_) => PrivateChatScreen(
          conversationId: conversationId,
          otherUid: recipientUid,
          contextExcerpt: excerpt,
          sourceLabel: post.communityName?.isNotEmpty == true
              ? post.communityName!
              : 'Village feed',
        ),
      ));
    } on Object {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open this private chat. Please try again.')),
        );
      }
    }
  }

  Future<void> _openFollowUp(VillagePost post) async {
    final status = await showModalBottomSheet<String>(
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
                'How are you feeling now?',
                style: GoogleFonts.playfairDisplay(
                  color: sage,
                  fontSize: 27,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 5),
              const Text(
                'Update the Village so people know whether you still need support.',
              ),
              const SizedBox(height: 14),
              for (final option in const [
                ('Feeling better', Icons.sentiment_satisfied_outlined),
                ('Still need support', Icons.volunteer_activism_outlined),
                ('Resolved', Icons.check_circle_outline_rounded),
              ])
                ListTile(
                  leading: Icon(option.$2, color: sage),
                  title: Text(option.$1),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => Navigator.pop(sheetContext, option.$1),
                ),
            ],
          ),
        ),
      ),
    );
    if (status == null || !mounted) return;
    try {
      await service.updateFollowUp(post, status: status);
      final index = posts.indexWhere((item) => item.id == post.id);
      if (!mounted || index < 0) return;
      setState(() {
        posts[index] = post.copyWith(
          followUpStatus: status,
          needsSupport: status == 'Resolved' ? false : post.needsSupport,
          resolvedAt: status == 'Resolved' ? DateTime.now() : post.resolvedAt,
        );
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Your follow-up is now “$status.”')),
      );
    } on Object {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not save your follow-up. Try again.')),
      );
    }
  }

  @override
  void dispose() {
    ProfileService.usernameNotifier.removeListener(_usernameChanged);
    searchController
      ..removeListener(_refresh)
      ..dispose();
    super.dispose();
  }

  Future<void> _createVillagePost() async {
    final shared = await Navigator.of(context, rootNavigator: true).push<bool>(
      MaterialPageRoute<bool>(builder: (_) => ShareVillageScreen(
        initialType: conversationType,
        initialCommunityId: communityFilter,
      )),
    );
    if (shared == true && mounted) {
      setState(() {
        filter = 'All';
        sort = 'Latest';
        conversationType = null;
        communityFilter = null;
        selectedTopic = 'All Topics';
        searchController.clear();
      });
      await _load();
    }
  }

  void _openNotifications() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const NotificationsScreen()),
    );
  }

  String get _feedTitle {
    if (filter == 'Saved') return 'Saved Conversations';
    if (filter == 'My Posts') return 'My Conversations';
    if (filter == 'Needs Support') return 'Needs Support';
    if (filter == 'Needs a Reply') return 'Needs a Reply';
    if (selectedTopic == 'All Topics') return 'All Conversations';
    return '$selectedTopic Conversations';
  }

  Widget _personalFilter(String label) {
    final selected = filter == label;
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: () => setState(() => filter = label),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: selected ? sage : Colors.transparent,
            borderRadius: BorderRadius.circular(24),
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: selected ? Colors.white : ink,
              fontSize: VillageFeedTypography.control,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ),
    );
  }

  Widget _conversationTypes(bool compact) => VillageConversationTypeBar(
    types: villageConversationTypes,
    selectedType: conversationType,
    compact: compact,
    onSelected: (type) => setState(() {
      conversationType = conversationType == type ? null : type;
    }),
  );

  Widget _sortTabs(bool compact) => Row(
    children: [
      for (final tab in ['For You', 'Latest', 'Trending', 'My Villages'])
        Expanded(
          child: InkWell(
            onTap: () => setState(() { sort = tab; filter = 'All'; }),
            child: Column(
              children: [
                Padding(
                  padding: EdgeInsets.symmetric(vertical: compact ? 5 : 8, horizontal: 2),
                  child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    if (tab == 'Trending' && compact) ...[
                      const Icon(Icons.local_fire_department_rounded, color: Color(0xFFE87529), size: 16),
                      const SizedBox(width: 2),
                    ],
                    Flexible(child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(tab, textAlign: TextAlign.center, maxLines: 1, softWrap: false,
                        style: TextStyle(fontSize: VillageFeedTypography.control, fontWeight: tab == sort ? FontWeight.w800 : FontWeight.w500, color: ink)),
                    )),
                  ]),
                ),
                Container(height: compact ? 2.5 : 3, decoration: BoxDecoration(color: tab == sort ? const Color(0xFF124723) : line.withValues(alpha: .55), borderRadius: BorderRadius.circular(3))),
              ],
            ),
          ),
        ),
    ],
  );

  void _chooseCommunity(String? id) => setState(() {
    communityFilter = id;
    filter = 'All';
    selectedTopic = 'All Topics';
  });

  Widget _communityChip(String? id, String label, bool compact) {
    final selected = communityFilter == id && filter == 'All' && selectedTopic == 'All Topics';
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        key: ValueKey('village-community-filter-${id ?? 'all'}'),
        color: selected ? const Color(0xFF124723) : const Color(0xFFF2E9D8),
        shape: StadiumBorder(side: BorderSide(color: selected ? const Color(0xFF124723) : line)),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: () => _chooseCommunity(id),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: compact ? 4 : 14, vertical: compact ? 7 : 9),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(label, softWrap: false, textAlign: TextAlign.center,
                style: TextStyle(color: selected ? Colors.white : ink, fontSize: compact ? VillageFeedTypography.metadata : VillageFeedTypography.control,
                  height: 1.15, fontWeight: FontWeight.w600)),
            ),
          ),
        ),
      ),
    );
  }

  Widget _moreFilters(bool compact) => PopupMenuButton<String>(
    tooltip: 'More feed filters',
    onSelected: (value) {
      if (value.startsWith('community:')) {
        _chooseCommunity(value.substring(10));
        return;
      }
      setState(() {
        if (value.startsWith('type:')) {
          final type = value.substring(5);
          conversationType = type == 'All' ? null : type;
        } else if (value.startsWith('topic:')) {
          selectedTopic = value.substring(6);
          communityFilter = null;
          filter = 'All';
        } else {
          filter = value;
          communityFilter = null;
          selectedTopic = 'All Topics';
        }
      });
    },
    itemBuilder: (_) => [
      for (final label in filters)
        PopupMenuItem(value: label, child: Text(label)),
      const PopupMenuDivider(),
      for (final community in villagePublicDestinations.entries)
        PopupMenuItem(value: 'community:${community.key}', child: Text(community.value)),
      const PopupMenuDivider(),
      const PopupMenuItem(value: 'type:All', child: Text('All conversation types')),
      for (final type in villageConversationTypes)
        PopupMenuItem(value: 'type:${type.$1}', child: Text(type.$1)),
      const PopupMenuDivider(),
      for (final topic in browseTopics)
        PopupMenuItem(value: 'topic:${topic.$1}', child: Text(topic.$1)),
    ],
    child: Container(
      decoration: BoxDecoration(color: const Color(0xFFF2E9D8), borderRadius: BorderRadius.circular(20), border: Border.all(color: line)),
      padding: EdgeInsets.symmetric(horizontal: compact ? 4 : 10, vertical: compact ? 4 : 7),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Text('Filters', style: TextStyle(fontSize: compact ? VillageFeedTypography.metadata : VillageFeedTypography.control, fontWeight: FontWeight.w600)),
          Icon(Icons.keyboard_arrow_down, size: compact ? 15 : 20),
        ]),
      ),
    ),
  );

  Widget _communityFilters(bool compact) {
    final primary = villagePublicDestinations.entries.take(4).toList();
    final extra = communityFilter != null && !primary.any((item) => item.key == communityFilter);
    if (compact) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          VillageFeedFilterRow(
            children: [
              _communityChip(null, 'All', true),
              for (final community in primary)
                _communityChip(community.key, community.value, true),
              _moreFilters(true),
            ],
          ),
          if (extra && villagePublicDestinations.containsKey(communityFilter))
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Align(
                alignment: Alignment.centerLeft,
                child: _communityChip(communityFilter, villagePublicDestinations[communityFilter]!, true),
              ),
            ),
        ],
      );
    }
    return Wrap(
      spacing: 6,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        _communityChip(null, 'All', false),
        for (final community in villagePublicDestinations.entries)
          _communityChip(community.key, community.value, false),
        _moreFilters(false),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final shown = visiblePosts;
    final sharedHeader = VillageRootTabLayout.hasHeader(context) && !widget.embedded;
    final desktop = VillageResponsiveLayout.isDesktop(context) && !widget.embedded;
    final wide = VillageResponsiveLayout.isWide(context);
    final compact = MediaQuery.sizeOf(context).width < 600 &&
        MediaQuery.textScalerOf(context).scale(1) <= 1.3;
    return Scaffold(
      backgroundColor: cream,
      appBar: widget.embedded || sharedHeader ? null : AppBar(
        backgroundColor: cream,
        toolbarHeight: compact ? 49 : 58,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        leadingWidth: compact ? 52 : 60,
        leading: const VillageFeedLeading(color: ink),
        centerTitle: true,
        title: const VillageAskTitle(),
        actions: [
          ValueListenableBuilder<int>(
            valueListenable: NotificationService.unreadCount,
            builder: (context, count, _) => Stack(children: [
              IconButton(tooltip: 'Notifications', onPressed: _openNotifications, icon: Icon(Icons.notifications_none_rounded, color: const Color(0xFF124723), size: compact ? 23 : 24)),
              if (count > 0) const Positioned(right: 7, top: 7, child: CircleAvatar(radius: 4, backgroundColor: gold)),
            ]),
          ),
          IconButton(tooltip: 'Search conversations', icon: Icon(Icons.search, color: const Color(0xFF124723), size: compact ? 23 : 24),
            onPressed: () => setState(() {showSearch = !showSearch; if (!showSearch) searchController.clear();})),
        ],
      ),
      body: HomeTabTypography(tabIndex: 3, child: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: desktop ? 1120 : wide ? 820 : 620),
            child: VillageBoardLayout(
              onRefresh: _load,
              compact: compact,
              header: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                if (!sharedHeader) ...[
                if (compact)
                  const VillageFeedMasthead()
                else ...[
                  Text('The Village', textAlign: TextAlign.center,
                    style: GoogleFonts.playfairDisplay(color: const Color(0xFF124723), fontSize: 35, fontWeight: FontWeight.w700)),
                  const Text('Real people. Real life. Real conversations.', textAlign: TextAlign.center,
                    style: TextStyle(fontSize: VillageFeedTypography.author, color: ink)),
                ],
                SizedBox(height: compact ? 8 : 12),
                ],
                FilledButton(
                  onPressed: _createVillagePost,
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF124723),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(compact ? 17 : 16)),
                    minimumSize: Size(0, compact ? 53 : 48),
                    tapTargetSize: compact ? MaterialTapTargetSize.shrinkWrap : null,
                    padding: EdgeInsets.symmetric(horizontal: 7, vertical: compact ? 7 : 12),
                  ),
                  child: Column(children: [
                    Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Icon(Icons.edit_note_rounded, size: compact ? 24 : 22), const SizedBox(width: 7),
                      Flexible(child: Text('Share with the Village', textAlign: TextAlign.center,
                        style: TextStyle(fontWeight: FontWeight.w800, fontSize: VillageFeedTypography.headline))),
                    ]),
                    const SizedBox(height: 2),
                    Text('Ask, vent, share or get advice — anonymously or with your name.', textAlign: TextAlign.center,
                      style: TextStyle(fontSize: VillageFeedTypography.metadata, height: 1.2)),
                  ]),
                ),
                SizedBox(height: compact ? 7 : 9),
                _conversationTypes(compact),
                SizedBox(height: compact ? 2 : 5),
                if (sharedHeader)
                  Row(children: [
                    Expanded(child: _sortTabs(compact)),
                    IconButton(
                      tooltip: 'Search conversations',
                      icon: Icon(showSearch ? Icons.close : Icons.search, color: sage, size: 20),
                      onPressed: () => setState(() {
                        showSearch = !showSearch;
                        if (!showSearch) searchController.clear();
                      }),
                    ),
                  ])
                else
                  _sortTabs(compact),
                const SizedBox(height: 5),
                _communityFilters(compact),
                const SizedBox(height: 4),
                if (showSearch || widget.embedded)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: TextField(controller: searchController,
                      decoration: InputDecoration(hintText: 'Search conversations', prefixIcon: const Icon(Icons.search),
                        isDense: true, border: OutlineInputBorder(borderRadius: BorderRadius.circular(24)))),
                  ),
                if (filter != 'All' || selectedTopic != 'All Topics')
                  Padding(
                    padding: const EdgeInsets.only(bottom: 5),
                    child: Text(_feedTitle, style: const TextStyle(fontWeight: FontWeight.w700, color: sage)),
                  ),
              ]),
              itemCount: (filter == 'My Posts' ? 1 : 0) + (loading || loadFailed || shown.isEmpty ? 1 : shown.length),
              itemBuilder: (context, index) {
                if (filter == 'My Posts') {
                  if (index == 0) {
                    return OutlinedButton.icon(
                      onPressed: openingAnonymousActivity ? null : _openMyAnonymousActivity,
                      icon: const Icon(Icons.visibility_off_outlined),
                      label: const Text('My Anonymous Activity'),
                    );
                  }
                  index--;
                }
                if (loading) return const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator()));
                if (loadFailed) return Column(children: [
                  const Text('Unable to load conversations. Please try again.'),
                  TextButton(onPressed: _load, child: const Text('Retry')),
                ]);
                if (shown.isEmpty) return _emptyState(compact: compact);
                final post = shown[index];
                return Padding(key: ValueKey(post.id), padding: const EdgeInsets.only(bottom: 8), child: _postCard(post, compact: compact));
              },
            ),
          ),
        ),
      )),
    );
  }

  VillagePost? _starterConversation(VillageStarter starter) {
    for (final post in posts) {
      if (post.question.startsWith('${starter.question}\n\n')) return post;
    }
    return null;
  }

  Widget _starterSection() {
    final starters = villageStartersForTopic(selectedTopic, DateTime.now());
    if (starters.isEmpty) return const SizedBox.shrink();
    final selectedTab = VillageNavigationScope.maybeOf(context)?.selectedIndex;
    return VillageStarterCarousel(
      key: ValueKey('starter-carousel-$selectedTopic'),
      starters: starters,
      enabled: !postingStarter,
      active: !widget.embedded || selectedTab == null || selectedTab == 3,
      questionStyle: GoogleFonts.playfairDisplay(
        color: ink, fontSize: 17.5, height: 1.25, fontWeight: FontWeight.w600,
      ),
      actionLabel: (starter) => _starterConversation(starter) == null
          ? 'Share a perspective' : 'Join conversation',
      onOpen: (starter) async {
        final conversation = _starterConversation(starter);
        if (conversation != null) {
          await _openReplies(conversation);
        } else {
          await _respondToStarter(starter);
        }
      },
    );
  }

  Future<void> _respondToStarter(VillageStarter starter) async {
    final controller = TextEditingController();
    String? response;
    try {
      response = await showDialog<String>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(builder: (context, refresh) =>
          AlertDialog(
            title: Text(starter.question, style: GoogleFonts.playfairDisplay(
              color: sage, fontSize: 22, fontWeight: FontWeight.w600)),
            content: SingleChildScrollView(child: Column(
              mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Your response will be published to the Village under your username.'),
                const SizedBox(height: 12),
                VillageReplyField(controller: controller, maxLength: 1200, minLines: 3, maxLines: 6,
                  onChanged: (_) => refresh(() {}),
                  decoration: const InputDecoration(hintText: 'Share your perspective…',
                    border: OutlineInputBorder())),
              ],
            )),
            actions: [
              TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancel')),
              FilledButton(onPressed: controller.text.trim().length < 10 ? null
                  : () => Navigator.pop(dialogContext, controller.text.trim()),
                style: FilledButton.styleFrom(backgroundColor: sage),
                child: const Text('Publish')),
            ],
          )),
      );
    } finally {
      controller.dispose();
    }
    if (!mounted || response == null || postingStarter) return;
    setState(() => postingStarter = true);
    try {
      await service.publish(
        question: '${starter.question}\n\n$response',
        category: starter.category, audience: 'The Village',
        anonymous: false, needsSupport: false, supportIntent: 'Conversation',
        welcomesPrayer: false,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Your perspective was shared with the Village.')));
      await _load();
    } on Object catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(
        error is PostValidationException ? error.message : 'Could not share your perspective. Please try again.')));
    } finally {
      if (mounted) setState(() => postingStarter = false);
    }
  }

  Widget _emptyState({bool compact = false}) {
    return Container(
      padding: EdgeInsets.all(compact ? 16 : 28),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: .55),
        border: Border.all(color: line),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        children: [
          Icon(Icons.forum_outlined, color: sage, size: compact ? 27 : 38),
          SizedBox(height: compact ? 5 : 10),
          Text(
            sort == 'My Villages' && joinedVillages.isEmpty
                ? 'Join a community to see its conversations here.'
                : filter == 'My Posts'
                ? 'Your posts will appear here after you publish them.'
                : 'No posts match this view yet.',
            textAlign: TextAlign.center,
          ),
          SizedBox(height: compact ? 8 : 14),
          FilledButton.icon(
            onPressed: _createVillagePost,
            style: FilledButton.styleFrom(backgroundColor: sage),
            icon: const Icon(Icons.add_rounded),
            label: const Text('Create a Post'),
          ),
        ],
      ),
    );
  }

  Widget _replyTile(
    String postId,
    VillageReply reply, {
    VoidCallback? onChanged,
    BuildContext? from,
  }) {
    final anonymous = (reply.author == 'Anonymous Neighbor' || AnonymousIdentityService.isAlias(reply.author));
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: paleSage.withValues(alpha: .58),
        border: Border.all(color: line.withValues(alpha: .7)),
        borderRadius: BorderRadius.circular(15),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          VillageAvatar(uid: reply.authorUid, radius: 16, anonymous: anonymous),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                InkWell(
                  onTap: AnonymousIdentityService.isAlias(reply.author) ? () => _openAnonymousActivity(reply.author, from: from) : null,
                  child: Text(
                  _replyAuthor(reply),
                  style: const TextStyle(
                    color: sage,
                    fontSize: VillageFeedTypography.author,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                ),
                const SizedBox(height: 2),
                VillageReplyText(
                  key: ValueKey('$postId:${reply.id}'),
                  text: reply.text,
                ),
                const SizedBox(height: 3),
                Text(
                  _timeLabel(reply.createdAt),
                  style: const TextStyle(fontSize: VillageFeedTypography.metadata, color: Color(0xFF687067)),
                ),
              ],
            ),
          ),
          const SizedBox(width: 5),
          Column(
            children: [
              IconButton(
                tooltip: reply.supportedByMe
                    ? 'You supported this reply'
                    : 'Support this reply',
                onPressed: () async {
                  await _toggleReplySupport(postId, reply.id);
                  onChanged?.call();
                },
                visualDensity: VisualDensity.compact,
                icon: Icon(
                  reply.supportedByMe
                      ? Icons.favorite_rounded
                      : Icons.favorite_border_rounded,
                  color: reply.supportedByMe ? const Color(0xFFB8656E) : sage,
                  size: 19,
                ),
              ),
              Text(
                '${reply.supportCount}',
                style: const TextStyle(
                  color: sage,
                  fontSize: VillageFeedTypography.metadata,
                  fontWeight: FontWeight.w800,
                ),
              ),
              if (reply.authorUid != FirebaseAuth.instance.currentUser?.uid)
                PopupMenuButton<String>(
                  tooltip: 'Reply options',
                  padding: EdgeInsets.zero,
                  onSelected: (value) async {
                    if (value == 'message') {
                      await _messageReplyAuthor(postId, reply, from: from);
                    } else if (value == 'block') {
                      await _blockReplyAuthor(reply);
                    } else {
                      await _reportReply(reply, from: from);
                    }
                    onChanged?.call();
                  },
                  itemBuilder: (_) => [
                    if (reply.authorUid != null && !anonymous)
                      const PopupMenuItem(
                        value: 'message',
                        child: Text('Message privately'),
                      ),
                    const PopupMenuItem(
                      value: 'report',
                      child: Text('Report reply'),
                    ),
                    if (reply.authorUid != null)
                      const PopupMenuItem(
                        value: 'block',
                        child: Text('Block account'),
                      ),
                  ],
                  icon: const Icon(Icons.more_horiz_rounded, size: 18),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _postCard(VillagePost post, {required bool compact}) {
    final anonymous = post.author == 'Anonymous Neighbor' || AnonymousIdentityService.isAlias(post.author);
    final categoryColor = switch (post.category) {
      'Everyday Life' || 'Celebrate with Me' => const Color(0xFFE8EBDD),
      'Dear Diary' || 'Just Venting' => const Color(0xFFF2E9D8),
      _ => blush,
    };
    final actionStyle = TextButton.styleFrom(
      foregroundColor: ink,
      minimumSize: const Size(40, 38),
      padding: const EdgeInsets.symmetric(horizontal: 7),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      textStyle: const TextStyle(fontSize: VillageFeedTypography.control, fontWeight: FontWeight.w500),
    );
    return Container(
      padding: EdgeInsets.fromLTRB(compact ? 10 : 13, 8, compact ? 8 : 13, 3),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFBF4),
        border: Border.all(color: line),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (anonymous)
                VillageAnonymousMark(size: compact ? 35 : 38)
              else
                VillageAvatar(uid: post.authorUid, radius: compact ? 17.5 : 19, anonymous: false),
              const SizedBox(width: 7),
              Expanded(
                child: InkWell(
                  onTap: AnonymousIdentityService.isAlias(post.author) ? () => _openAnonymousActivity(post.author) : null,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(_postAuthor(post), maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: ink, fontSize: VillageFeedTypography.author, height: 1.2, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 2),
                    Text('${post.communityName ?? 'The Village'} • ${_timeLabel(post.createdAt)}',
                      maxLines: 2, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Color(0xFF4C564D), fontSize: VillageFeedTypography.metadata, height: 1.2)),
                  ]),
                ),
              ),
              const SizedBox(width: 5),
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: compact ? 100 : 148),
                child: _label(post.category, categoryColor, compact: compact),
              ),
              PopupMenuButton<String>(
                tooltip: 'Post options',
                icon: const Icon(Icons.more_horiz_rounded, size: 20, color: ink),
                padding: EdgeInsets.zero,
                onSelected: (value) {
                  if (value == 'delete') {
                    _deletePost(post);
                  } else if (value == 'edit') {
                    _editPost(post);
                  } else if (value == 'followUp') {
                    _openFollowUp(post);
                  } else if (value == 'block') {
                    _blockAuthor(post);
                  } else {
                    _report(post);
                  }
                },
                itemBuilder: (_) => [
                  if (post.isMine) ...[
                    PopupMenuItem(
                      value: 'followUp',
                      child: Text(post.followUpStatus == 'Open'
                          ? 'Share a follow-up' : 'Update follow-up'),
                    ),
                    const PopupMenuItem(
                      value: 'edit',
                      child: Row(
                        children: [
                          Icon(Icons.edit_outlined),
                          SizedBox(width: 8),
                          Text('Edit my post'),
                        ],
                      ),
                    ),
                    const PopupMenuItem(
                      value: 'delete',
                      child: Row(
                        children: [
                          Icon(Icons.delete_outline_rounded),
                          SizedBox(width: 8),
                          Text('Delete my post'),
                        ],
                      ),
                    ),
                  ]
                  else ...[
                    const PopupMenuItem(
                      value: 'report',
                      child: Text('Report for safety review'),
                    ),
                    if (post.authorUid != null)
                      PopupMenuItem(
                        value: 'block',
                        child: Text('Block ${post.author}'),
                      ),
                  ],
                ],
              ),
            ],
          ),
          if (post.isMine || post.needsSupport || post.followUpStatus != 'Open')
            Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Wrap(spacing: 4, runSpacing: 3, children: [
                if (post.isMine) _label('My Post', paleSage, compact: true),
                if (post.needsSupport) _label('Needs support', blush, compact: true),
                if (post.followUpStatus != 'Open') _label(post.followUpStatus, const Color(0xFFDDE9DA), compact: true),
              ]),
            ),
          const SizedBox(height: 4),
          InkWell(
            key: ValueKey('open-conversation-${post.id}'),
            onTap: () => _openReplies(post),
            borderRadius: BorderRadius.circular(8),
            child: SizedBox(
              width: double.infinity,
              child: VillagePostPreviewText(text: post.question),
            ),
          ),
          const SizedBox(height: 2),
          Row(
            children: [
              TextButton.icon(
                style: actionStyle,
                onPressed: post.supportedByMe || _supportPending.contains(post.id)
                    ? null : () => _toggleSupport(post),
                icon: Icon(post.supportedByMe ? Icons.favorite_rounded : Icons.favorite_border_rounded, size: 19),
                label: Text('${post.supportCount}'),
              ),
              TextButton.icon(
                style: actionStyle,
                onPressed: () => _openReplies(post),
                icon: Icon(_canRevive(post) ? Icons.eco_outlined : Icons.chat_bubble_outline_rounded, size: 18),
                label: Text(_canRevive(post) ? 'Revive' : post.replies.isEmpty ? 'Reply' : '${post.replies.length}',
                  maxLines: 1, softWrap: false, overflow: TextOverflow.ellipsis),
              ),
              const Spacer(),
              IconButton(
                tooltip: post.saved ? 'Remove saved post' : 'Save post',
                onPressed: () => _toggleSaved(post),
                visualDensity: VisualDensity.compact,
                icon: Icon(post.saved ? Icons.bookmark_rounded : Icons.bookmark_border_rounded, color: sage, size: 20),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _communityOrigin(VillagePost post) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFF1F3E9),
        border: Border.all(color: const Color(0xFFC9D8C4)),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          const CircleAvatar(
            radius: 17,
            backgroundColor: sage,
            child: Icon(
              Icons.forum_outlined,
              color: Colors.white,
              size: 18,
            ),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  post.communityName! + ' Community',
                  style: const TextStyle(
                    color: sage,
                    fontSize: VillageFeedTypography.author,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const Text(
                  'Community conversation',
                  style: TextStyle(fontSize: VillageFeedTypography.metadata, color: Color(0xFF647166)),
                ),
              ],
            ),
          ),
          const Icon(Icons.groups_2_outlined, color: sage, size: 20),
        ],
      ),
    );
  }

  Widget _label(String text, Color color, {bool compact = false}) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: compact ? 7 : 9, vertical: compact ? 4 : 5),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: VillageFeedTypography.metadata, height: 1.15, fontWeight: FontWeight.w700),
      ),
    );
  }

  String _timeLabel(DateTime date) {
    final difference = DateTime.now().difference(date);
    if (difference.inMinutes < 1) return 'Just now';
    if (difference.inMinutes < 60) return '${difference.inMinutes} min ago';
    if (difference.inHours < 24) return '${difference.inHours} hr ago';
    if (difference.inDays < 7) return '${difference.inDays} days ago';
    return '${date.month}/${date.day}/${date.year}';
  }
}


