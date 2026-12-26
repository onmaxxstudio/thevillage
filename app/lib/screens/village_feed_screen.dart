import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../services/village_post_service.dart';
import '../data/village_starters.dart';
import '../services/profile_service.dart';
import '../services/safety_service.dart';
import '../services/notification_service.dart';
import '../services/private_message_service.dart';
import '../widgets/village_avatar.dart';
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
  final Set<String> expandedReplyPosts = {};
  bool loading = true;
  bool loadFailed = false;
  int _loadGeneration = 0;
  String currentUsername = 'VillageMember';
  final Map<String, String> usernamesByUid = {};
  late String filter;
  String selectedTopic = 'All Topics';
  String sort = 'Latest';
  bool showAllStarters = false;
  bool postingStarter = false;

  static const filters = [
    'All',
    'My Posts',
    'Saved',
    'Needs Support',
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
    final categories = _categoriesForTopic(selectedTopic);
    final visible = posts.where((post) {
      final matchesFilter = switch (filter) {
        'My Posts' => post.isMine,
        'Saved' => post.saved,
        'Needs Support' => post.needsSupport,
        _ => true,
      };
      final matchesTopic = categories.contains(post.category.toLowerCase());
      final matchesSearch = query.isEmpty ||
          post.question.toLowerCase().contains(query) ||
          post.category.toLowerCase().contains(query) ||
          _postAuthor(post).toLowerCase().contains(query);
      return matchesFilter && matchesTopic && matchesSearch;
    }).toList();
    visible.sort(switch (sort) {
      'Most Supported' =>
        (a, b) => b.supportCount.compareTo(a.supportCount),
      'Most Replies' =>
        (a, b) => b.replies.length.compareTo(a.replies.length),
      _ => (a, b) => _lastConversationActivity(b).compareTo(_lastConversationActivity(a)),
    });
    return visible;
  }

  Set<String> _categoriesForTopic(String topic) => switch (topic) {
        'Relationships & Dating' => {
          'relationships & dating',
          'relationship & dating',
          'relationships',
        },
        'Men' => {'men'},
        'Women' => {'women'},
        'Family & Parenting' => {'family & parenting', 'parenting'},
        'Mental Wellness' => {
          'mental wellness',
          'mental wellbeing',
          'mental health',
        },
        'Friendship' => {'friendship & social life', 'friendship'},
        'Work & Money' => {'work & money', 'work & school'},
        'Faith' => {'faith'},
        'Life Changes & Growth' => {
          'life changes & growth',
          'life changes',
          'life & growth',
        },
        'Health & Self-Care' => {'health & self-care'},
        'Other' => {'something else', 'other'},
        _ => posts.map((post) => post.category.toLowerCase()).toSet(),
      };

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

  void _toggleReplies(VillagePost post) {
    setState(() {
      if (!expandedReplyPosts.add(post.id)) {
        expandedReplyPosts.remove(post.id);
      }
    });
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

  void _openAnonymousActivity(String name) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => AnonymousActivityScreen(name: anonymousLabels[name] ?? name)));
  }

  Future<void> _openReplies(VillagePost post) async {
    final controller = TextEditingController();
    String? anonymousName;
    try {
      anonymousName = await AnonymousIdentityService.currentName();
    } catch (_) {
      // Named replies remain available if anonymous identity cannot be loaded.
    }
    if (!mounted) return;
    var anonymous = false;
    final reply = await showModalBottomSheet<VillageReply>(
      context: context,
      isScrollControlled: true,
      backgroundColor: cream,
      showDragHandle: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) {
          final activePost = posts.firstWhere(
            (item) => item.id == post.id,
            orElse: () => post,
          );
          return Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              2,
              20,
              MediaQuery.viewInsetsOf(sheetContext).bottom + 22,
            ),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Replies to this post',
                    style: GoogleFonts.playfairDisplay(
                      color: sage,
                      fontSize: 29,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(activePost.question, style: const TextStyle(color: ink, height: 1.4)),
                  const SizedBox(height: 12),
                  if (activePost.replies.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 14),
                      child: Text('Be the first person to respond with care.'),
                    )
                  else
                    for (final existing in activePost.replies) ...[
                      _replyTile(
                        activePost.id,
                        existing,
                        onChanged: () => setSheetState(() {}),
                      ),
                      const SizedBox(height: 8),
                    ],
                  const SizedBox(height: 8),
                  TextField(
                    controller: controller,
                    minLines: 2,
                    maxLines: 5,
                    maxLength: 500,
                    decoration: InputDecoration(
                      hintText: 'Reply with kindness…',
                      filled: true,
                      fillColor: Colors.white.withValues(alpha: .62),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                  ),
                  Container(
                    decoration: BoxDecoration(
                      color: anonymous ? blush : paleSage,
                      border: Border.all(color: line),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: SwitchListTile.adaptive(
                      key: const ValueKey('anonymous-reply-toggle'),
                      value: anonymous,
                      onChanged: (value) =>
                          setSheetState(() => anonymous = value),
                      activeColor: sage,
                      secondary: Icon(
                        anonymous
                            ? Icons.visibility_off_outlined
                            : Icons.person_outline_rounded,
                        color: sage,
                      ),
                      title: const Text(
                        'Reply anonymously',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
                      subtitle: Text(
                        anonymous
                            ? 'Your name and profile stay hidden on this reply.'
                            : 'Your reply will appear as $currentHandle.',
                        style: const TextStyle(fontSize: 11.5, height: 1.3),
                      ),
                    ),
                  ),
                  const SizedBox(height: 15),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: () {
                        if (anonymous && anonymousName == null) {
                          ScaffoldMessenger.of(sheetContext).showSnackBar(const SnackBar(content: Text('Could not load your anonymous name. Please try again.')));
                          return;
                        }
                        final text = controller.text.trim();
                        if (text.isEmpty) {
                          ScaffoldMessenger.of(sheetContext).showSnackBar(
                            const SnackBar(
                              content: Text('Write a reply first.'),
                            ),
                          );
                          return;
                        }
                        final now = DateTime.now();
                        Navigator.pop(
                          sheetContext,
                          VillageReply(
                            id: now.microsecondsSinceEpoch.toString(),
                            text: text,
                            author:
                                anonymous ? anonymousName! : currentHandle,
                            authorUid: anonymous
                                ? null
                                : FirebaseAuth.instance.currentUser?.uid,
                            createdAt: now,
                          ),
                        );
                      },
                      style: FilledButton.styleFrom(
                        backgroundColor: sage,
                        padding: const EdgeInsets.all(15),
                      ),
                      icon: const Icon(Icons.chat_bubble_outline_rounded),
                      label: Text(
                        anonymous
                            ? 'Post Anonymous Reply'
                            : 'Post as $currentHandle',
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
    controller.dispose();
    if (reply == null || !mounted) return;

    try {
      await service.guardReply();
    } on PostValidationException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(error.message)),
        );
      }
      return;
    }

    final index = posts.indexWhere((item) => item.id == post.id);
    if (index < 0) return;
    setState(() {
      final current = posts[index];
      posts[index] = current.copyWith(replies: [...current.replies, reply]);
      expandedReplyPosts.add(post.id);
    });
    await _persistMine();
    await service.recordReply();
    try {
      await service.notifyPostOwner(
        post: posts[index],
        type: 'post_reply',
      );
    } on Object {
      // The reply remains posted if a notification cannot send.
    }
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
                  items: const [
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
                  ].map((value) => DropdownMenuItem(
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
                  items: const [
                    'Advice', 'Just listen', 'Encouragement', 'Prayer',
                    'Practical help',
                  ].map((value) => DropdownMenuItem(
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

  Future<void> _reportReply(VillageReply reply) async {
    final reason = await showModalBottomSheet<String>(
      context: context,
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

  Future<void> _messageReplyAuthor(String postId, VillageReply reply) async {
    final recipientUid = reply.authorUid;
    final currentUid = FirebaseAuth.instance.currentUser?.uid;
    if (recipientUid == null || recipientUid.isEmpty || recipientUid == currentUid) return;
    final postIndex = posts.indexWhere((item) => item.id == postId);
    if (postIndex < 0) return;
    final post = posts[postIndex];
    try {
      final conversationId = await PrivateMessageService().openOrCreate(
        otherUid: recipientUid,
        sourceType: post.communityId == null ? 'village' : 'community',
        communityId: post.communityId ?? '',
        communityName: post.communityName ?? '',
        sourcePostId: post.id,
        sourcePostExcerpt: post.question,
        commentExcerpt: reply.text,
      );
      if (!mounted) return;
      await Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => PrivateChatScreen(
          conversationId: conversationId,
          otherUid: recipientUid,
          contextExcerpt: reply.text,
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
    VillageNavigationScope.of(context).onSelect(2);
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
    if (selectedTopic == 'All Topics') return 'All Conversations';
    return '$selectedTopic Conversations';
  }

  Widget _topicChip(String label, IconData icon) {
    final selected = selectedTopic == label;
    return ChoiceChip(
      avatar: Icon(icon, size: 17, color: selected ? Colors.white : sage),
      label: Text(label),
      selected: selected,
      onSelected: (_) => setState(() => selectedTopic = label),
      selectedColor: sage,
      backgroundColor: Colors.white.withValues(alpha: .56),
      labelStyle: TextStyle(
        color: selected ? Colors.white : ink,
        fontWeight: FontWeight.w700,
      ),
      side: const BorderSide(color: line),
      showCheckmark: false,
      visualDensity: VisualDensity.compact,
    );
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
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final shown = visiblePosts;
    return Scaffold(
      backgroundColor: cream,
      appBar: widget.embedded ? null : AppBar(
        backgroundColor: cream,
        toolbarHeight: 92,
        leadingWidth: 60,
        leading: const SizedBox(width: 60),
        title: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Image.asset('assets/images/welcome_branch.png', height: 18),
              const SizedBox(height: 3),
              Text(
                'The Village',
                style: GoogleFonts.playfairDisplay(
                  color: sage,
                  fontSize: 42,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
        centerTitle: true,
        actions: [
          IconButton(
            tooltip: filter == 'Saved'
                ? 'Show all conversations'
                : 'Saved conversations',
            onPressed: () => setState(
              () => filter = filter == 'Saved' ? 'All' : 'Saved',
            ),
            icon: Icon(
              filter == 'Saved'
                  ? Icons.bookmark_rounded
                  : Icons.bookmark_border_rounded,
              color: ink,
            ),
          ),
          ValueListenableBuilder<int>(
            valueListenable: NotificationService.unreadCount,
            builder: (context, unreadCount, _) => Stack(
              clipBehavior: Clip.none,
              children: [
                IconButton(
                  tooltip: 'Notifications',
                  onPressed: _openNotifications,
                  icon: const Icon(Icons.notifications_none_rounded, color: ink),
                ),
                if (unreadCount > 0)
                  const Positioned(
                    right: 7,
                    top: 7,
                    child: CircleAvatar(radius: 4, backgroundColor: gold),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 620),
            child: RefreshIndicator(
                    onRefresh: _load,
                    child: ListView.builder(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(18, 8, 18, 30),
                      itemCount: 1 + (loading || loadFailed || shown.isEmpty
                          ? 1 : shown.length),
                      itemBuilder: (context, index) {
                        if (index > 0) {
                          if (loading) {
                            return const Padding(
                              padding: EdgeInsets.all(32),
                              child: Center(child: CircularProgressIndicator()),
                            );
                          }
                          if (loadFailed) {
                            return Column(children: [
                              const Text('Unable to load conversations. Please try again.'),
                              TextButton(onPressed: _load, child: const Text('Retry')),
                            ]);
                          }
                          if (shown.isEmpty) return _emptyState();
                          final post = shown[index - 1];
                          return Padding(
                            key: ValueKey(post.id),
                            padding: const EdgeInsets.only(bottom: 12),
                            child: _postCard(post),
                          );
                        }
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                        TextField(
                          controller: searchController,
                          decoration: InputDecoration(
                            hintText: 'Search conversations',
                            prefixIcon: const Icon(Icons.search_rounded),
                            filled: true,
                            fillColor: Colors.white.withValues(alpha: .58),
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(24),
                              borderSide: const BorderSide(color: line),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(24),
                              borderSide: const BorderSide(color: line),
                            ),
                          ),
                        ),
                        const SizedBox(height: 15),
                        const Text(
                          'BROWSE BY TOPIC',
                          style: TextStyle(
                            color: Color(0xFF566057),
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1.5,
                          ),
                        ),
                        const SizedBox(height: 7),
                        SizedBox(
                          height: 40,
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            itemCount: browseTopics.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(width: 6),
                            itemBuilder: (_, index) {
                              final topic = browseTopics[index];
                              return _topicChip(topic.$1, topic.$2);
                            },
                          ),
                        ),
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: .52),
                            border: Border.all(color: line),
                            borderRadius: BorderRadius.circular(28),
                          ),
                          child: Row(
                            children: [
                              _personalFilter('All'),
                              _personalFilter('My Posts'),
                              _personalFilter('Needs Support'),
                            ],
                          ),
                        ),
                        if (filter == 'My Posts') ...[
                          const SizedBox(height: 10),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: OutlinedButton.icon(
                              onPressed: openingAnonymousActivity ? null : _openMyAnonymousActivity,
                              icon: openingAnonymousActivity
                                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                                  : const Icon(Icons.visibility_off_outlined, size: 18),
                              label: const Text('My Anonymous Activity'),
                              style: OutlinedButton.styleFrom(foregroundColor: sage),
                            ),
                          ),
                        ],
                        const SizedBox(height: 13),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                _feedTitle,
                                style: GoogleFonts.playfairDisplay(
                                  color: ink,
                                  fontSize: 24,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            PopupMenuButton<String>(
                              tooltip: 'Sort conversations',
                              initialValue: sort,
                              onSelected: (value) => setState(() => sort = value),
                              itemBuilder: (_) => const [
                                PopupMenuItem(value: 'Latest', child: Text('Latest')),
                                PopupMenuItem(value: 'Most Supported', child: Text('Most Supported')),
                                PopupMenuItem(value: 'Most Replies', child: Text('Most Replies')),
                              ],
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                  vertical: 8,
                                ),
                                child: Row(
                                  children: [
                                    Text(
                                      sort,
                                      style: const TextStyle(
                                        color: ink,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    const SizedBox(width: 2),
                                    const Icon(Icons.keyboard_arrow_down_rounded),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        if (!loading && !loadFailed && filter == 'All' &&
                            searchController.text.trim().isEmpty) ...[
                          _starterSection(),
                          const SizedBox(height: 16),
                        ],
                          ],
                        );
                      },
                    ),
                  ),
          ),
        ),
      ),
    );
  }

  VillagePost? _starterConversation(VillageStarter starter) {
    for (final post in posts) {
      if (post.question.startsWith('${starter.question}\n\n')) return post;
    }
    return null;
  }

  Widget _starterSection() {
    final matching = villageStarters.where((s) =>
      selectedTopic == 'All Topics' || s.category == selectedTopic).toList();
    if (matching.isEmpty) return const SizedBox.shrink();
    // Rotate a small selection each day without changing the underlying prompts.
    final day = DateTime.now().toUtc().millisecondsSinceEpoch ~/
        Duration.millisecondsPerDay;
    final offset = day % matching.length;
    final ordered = [...matching.skip(offset), ...matching.take(offset)];
    final visible = showAllStarters ? ordered : ordered.take(3);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Village starter questions', style: GoogleFonts.playfairDisplay(
        color: sage, fontSize: 25, fontWeight: FontWeight.w600)),
      const SizedBox(height: 4),
      const Text('Prompts from the Village to get conversations going. Share a perspective to start a post.',
        style: TextStyle(color: ink, height: 1.35)),
      const SizedBox(height: 12),
      for (final starter in visible) ...[
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: const Color(0xFFF1F1E7),
            border: Border.all(color: line), borderRadius: BorderRadius.circular(18)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(starter.category, style: const TextStyle(color: sage,
              fontSize: 13, fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            Text(starter.question, style: GoogleFonts.playfairDisplay(
              color: ink, fontSize: 20, fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            TextButton(
              onPressed: postingStarter ? null : () {
                final conversation = _starterConversation(starter);
                if (conversation != null) {
                  _openReplies(conversation);
                } else {
                  _respondToStarter(starter);
                }
              },
              child: Text(_starterConversation(starter) == null
                ? 'Share a perspective' : 'Join conversation'),
            ),
          ]),
        ),
        const SizedBox(height: 9),
      ],
      if (ordered.length > 3)
        TextButton(onPressed: () => setState(() => showAllStarters = !showAllStarters),
          child: Text(showAllStarters ? 'Show fewer questions' : 'Browse all starter questions')),
    ]);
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
                TextField(controller: controller, maxLength: 1200, minLines: 3, maxLines: 6,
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

  Widget _emptyState() {
    return Container(
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: .55),
        border: Border.all(color: line),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        children: [
          const Icon(Icons.forum_outlined, color: sage, size: 38),
          const SizedBox(height: 10),
          Text(
            filter == 'My Posts'
                ? 'Your questions will appear here after you publish them.'
                : 'No posts match this view yet.',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 14),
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
                  onTap: AnonymousIdentityService.isAlias(reply.author) ? () => _openAnonymousActivity(reply.author) : null,
                  child: Text(
                  _replyAuthor(reply),
                  style: const TextStyle(
                    color: sage,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                ),
                const SizedBox(height: 2),
                Text(reply.text),
                const SizedBox(height: 3),
                Text(
                  _timeLabel(reply.createdAt),
                  style: const TextStyle(fontSize: 10, color: Color(0xFF687067)),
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
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
              if (reply.authorUid != FirebaseAuth.instance.currentUser?.uid)
                PopupMenuButton<String>(
                  tooltip: 'Reply options',
                  padding: EdgeInsets.zero,
                  onSelected: (value) {
                    if (value == 'message') {
                      _messageReplyAuthor(postId, reply);
                    } else if (value == 'block') {
                      _blockReplyAuthor(reply);
                    } else {
                      _reportReply(reply);
                    }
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

  Widget _postCard(VillagePost post) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: .62),
        border: Border.all(color: line),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (post.communityName?.trim().isNotEmpty ?? false) ...[
            _communityOrigin(post),
            const SizedBox(height: 7),
          ],
          Row(
            children: [
              VillageAvatar(
                uid: post.authorUid,
                radius: 19,
                anonymous: (post.author == 'Anonymous Neighbor' || AnonymousIdentityService.isAlias(post.author)),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: InkWell(
                  onTap: AnonymousIdentityService.isAlias(post.author) ? () => _openAnonymousActivity(post.author) : null,
                  child: Text(
                  '${_postAuthor(post)}  •  ${_timeLabel(post.createdAt)}',
                  style: const TextStyle(
                    color: ink,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                ),
              ),
              if (post.isMine)
                const Chip(
                  label: Text('My Post'),
                  visualDensity: VisualDensity.compact,
                ),
              PopupMenuButton<String>(
                tooltip: 'Post options',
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
          const SizedBox(height: 6),
          Wrap(
            spacing: 7,
            runSpacing: 6,
            children: [
              _label(post.category, blush),
              if (post.needsSupport) _label('Needs support', blush),
              if (post.followUpStatus != 'Open')
                _label(post.followUpStatus, const Color(0xFFDDE9DA)),
            ],
          ),
          const SizedBox(height: 7),
          Text(
            post.question,
            style: GoogleFonts.playfairDisplay(
              color: ink,
              fontSize: 19,
              height: 1.28,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 9),
          const Divider(height: 1),
          const SizedBox(height: 2),
          Row(
            children: [
              TextButton.icon(
                onPressed: post.supportedByMe || _supportPending.contains(post.id)
                    ? null : () => _toggleSupport(post),
                icon: Icon(
                  post.supportedByMe
                      ? Icons.favorite_rounded
                      : Icons.favorite_border_rounded,
                  size: 18,
                ),
                label: Text('Support ${post.supportCount}'),
              ),
              TextButton.icon(
                onPressed: () {
                  if (post.replies.isEmpty) {
                    _openReplies(post);
                  } else {
                    _toggleReplies(post);
                  }
                },
                icon: Icon(_canRevive(post)
                    ? Icons.eco_outlined
                    : Icons.chat_bubble_outline_rounded, size: 18),
                label: Text(expandedReplyPosts.contains(post.id)
                    ? 'Hide replies'
                    : _canRevive(post)
                    ? 'Revive'
                    : post.replies.isEmpty
                        ? 'Reply'
                        : 'Reply (${post.replies.length})',
                  maxLines: 1, softWrap: false,
                  overflow: TextOverflow.ellipsis),
              ),
              const Spacer(),
              IconButton(
                tooltip: post.saved ? 'Remove saved post' : 'Save post',
                onPressed: () => _toggleSaved(post),
                icon: Icon(
                  post.saved
                      ? Icons.bookmark_rounded
                      : Icons.bookmark_border_rounded,
                  color: sage,
                ),
              ),
            ],
          ),
          if (post.replies.isNotEmpty) ...[
            if (expandedReplyPosts.contains(post.id)) ...[
              const SizedBox(height: 4),
              for (final reply in post.replies) ...[
                _replyTile(post.id, reply),
                const SizedBox(height: 8),
              ],
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(
                  onPressed: () => _openReplies(post),
                  icon: const Icon(Icons.add_comment_outlined, size: 18),
                  label: const Text('Add your reply'),
                ),
              ),
            ],
          ],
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
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const Text(
                  'Community conversation',
                  style: TextStyle(fontSize: 10.5, color: Color(0xFF647166)),
                ),
              ],
            ),
          ),
          const Icon(Icons.groups_2_outlined, color: sage, size: 20),
        ],
      ),
    );
  }

  Widget _label(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        text,
        style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700),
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
