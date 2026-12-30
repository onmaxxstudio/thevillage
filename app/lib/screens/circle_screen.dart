import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import '../widgets/village_tab_header.dart';
import '../widgets/home_typography.dart';
import '../widgets/village_reply_field.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/profile_service.dart';
import '../services/circle_service.dart';
import '../navigation/village_navigation_scope.dart';
import '../widgets/village_avatar.dart';
import '../widgets/browser_layout_width.dart';
import 'avatar_builder_screen.dart';
import 'private_messages_screen.dart';
import 'daily_village_question_screen.dart';
import 'journey_partners_screen.dart';
import '../services/daily_village_question_service.dart';

class CircleScreen extends StatefulWidget {
  const CircleScreen({super.key});

  @override
  State<CircleScreen> createState() => _CircleScreenState();
}

class _CircleScreenState extends State<CircleScreen> with SingleTickerProviderStateMixin {
  static const cream = Color(0xFFFFFAF1);
  static const sage = Color(0xFF355C3B);
  static const paleSage = Color(0xFFE8EBDD);
  static const gold = Color(0xFFB78943);
  static const blush = Color(0xFFF3E2DD);
  static const ink = Color(0xFF172019);
  static const line = Color(0xFFE3D8C9);

  static const supportChoices = [
    (
      Icons.hearing_rounded,
      'Someone to listen',
      'I need a safe place to share.',
    ),
    (
      Icons.lightbulb_outline_rounded,
      'A little advice',
      'I’d appreciate ideas or perspective.',
    ),
    (
      Icons.favorite_outline_rounded,
      'Encouragement',
      'A few kind words would help today.',
    ),
    (
      Icons.volunteer_activism_outlined,
      'Check on me',
      'Please reach back out when you can.',
    ),
    (Icons.handyman_outlined, 'Practical help', 'I could use help with something.'),
    (Icons.people_outline_rounded, 'Company', 'I would like some company.'),
  ];

  static const statuses = [
    'Available to listen',
    'Quiet today',
    'I need support',
  ];

  static const _statusKey = 'ask_the_village_circle_status';
  static const _statusNoteKey = 'ask_the_village_circle_status_note';
  static const _reachOutsKey = 'ask_the_village_circle_reach_outs';
  static const _circleMessagesKey = 'ask_the_village_circle_messages';
  static const _circleMomentsKey = 'ask_the_village_circle_moments';
  static const _dismissedRemindersKey =
      'ask_the_village_dismissed_reminders';
  static const _dismissedActivityKey = 'ask_the_village_dismissed_activity';

  final SharedPreferencesAsync _preferences = SharedPreferencesAsync();
  final CircleService circleService = CircleService();
  final TextEditingController statusNoteController = TextEditingController();
  final TextEditingController circleStatusController = TextEditingController();
  StreamSubscription<List<CircleRequest>>? requestSubscription;
  StreamSubscription<List<CirclePerson>>? memberSubscription;
  final Map<String, CircleRequest> requestByUid = {};
  String status = 'Available to listen';
  String sharedStatusNote = '';
  String myUsername = '';
  String? selectedNeed;
  String supportStyle = 'Listen first';
  String availability = 'Here to listen';
  bool muteRequests = false;
  String writtenStatus = '';
  String? publishedNeed;
  bool statusJustToday = true;
  DateTime? statusPostedAt;
  DateTime? statusExpiresAt;
  Timer? _statusClock;
  final Map<String, StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>> _checkInSubscriptions = {};
  final ValueNotifier<Map<String, Map<String, dynamic>>> _checkIns =
      ValueNotifier({});
  bool _membersLoaded = false;
  bool _membersFailed = false;
  final Map<String, StreamSubscription<int>> _unreadSubscriptions = {};
  final Map<String, int> _unreadByMember = {};
  int get _circleUnread => _unreadByMember.values.fold(0, (sum, n) => sum + n);
  final Set<int> completedReminders = {};
  final Set<int> dismissedReminders = {};
  final Set<int> dismissedActivity = {};
  final Set<String> sentRequests = {};
  final Set<String> _respondingToRequests = {};
  bool _requestLoadFailed = false;
  final Set<String> heartedMoments = {};
  List<_ReachOut> myReachOuts = [];
  List<_CircleMessage> circleMessages = [];
  List<_CircleMoment> circleMoments = [];
  List<_CircleCandidate> incomingRequests = [];
  List<_CircleMember> circleMembers = [];
  late final AnimationController _orbitController;

  String _key(String base) {
    final uid = FirebaseAuth.instance.currentUser?.uid ?? 'signed_out';
    // Legacy keys used a literal '$uid' and were shared across accounts. Leave
    // those records untouched; never attribute another account's cache to this user.
    return '${base}_$uid';
  }

  bool get _isTestCircle => Uri.base.queryParameters['testCircle'] == '1';

  List<_CircleMember> get _visibleCircleMembers {
    if (!_isTestCircle) return circleMembers.where((member) => !member.deleted).toList();
    return const [
      _CircleMember('@MayaTest', 'M', Color(0xFFF0D9CF), 'Available to listen', true, 'test_maya', 'https://images.unsplash.com/photo-1531123897727-8f129e1688ce?auto=format&fit=crop&w=240&q=85'),
      _CircleMember('@JordanTest', 'J', Color(0xFFDCE8D9), 'Quiet today', true, 'test_jordan', 'https://images.unsplash.com/photo-1500648767791-00dcc994a43e?auto=format&fit=crop&w=240&q=85'),
      _CircleMember('@ReneeTest', 'R', Color(0xFFE6DDF1), 'Available to listen', true, 'test_renee', 'https://images.unsplash.com/photo-1534528741775-53994a69daeb?auto=format&fit=crop&w=240&q=85'),
      _CircleMember('@MarcusTest', 'M', Color(0xFFF5E6C8), 'I need support', true, 'test_marcus', 'https://images.unsplash.com/photo-1507003211169-0a1dd7228f2d?auto=format&fit=crop&w=240&q=85'),
      _CircleMember('@PriyaTest', 'P', Color(0xFFDDE9EB), 'Available to listen', true, 'test_priya', 'https://images.unsplash.com/photo-1535713875002-d1d0cf377fde?auto=format&fit=crop&w=240&q=85'),
    ];
  }

  List<_CircleMoment> get _visibleCircleMoments {
    if (!_isTestCircle) return circleMoments;
    return [
      ...circleMoments,
      _CircleMoment(
        text: 'I started my new job today!',
        author: '@ReneeTest',
        createdAt: DateTime.now().subtract(const Duration(hours: 2)),
      ),
      _CircleMoment(
        text: 'I finally finished my certification.',
        author: '@JordanTest',
        createdAt: DateTime.now().subtract(const Duration(days: 1)),
      ),
      _CircleMoment(
        text: 'My daughter had the best first soccer game.',
        author: '@MayaTest',
        createdAt: DateTime.now().subtract(const Duration(days: 2)),
      ),
    ];
  }

  bool _isTestMember(_CircleMember member) =>
      member.uid?.startsWith('test_') ?? false;

  @override
  void initState() {
    super.initState();
    _statusClock = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) {
        setState(() {});
        // Expired status updates must disappear from both the preview and history.
        _checkIns.value = Map.of(_checkIns.value);
      }
    });
    _orbitController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 48),
    )..repeat();
    _loadStatus();
    _connectCircleData();
    _watchCircleCheckIns();
    _loadMyProfile();
    _loadSupportProfile();
  }

  Future<void> _loadSupportProfile() async {
    try {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid == null) return;
      final profile = await circleService.fetchSupportProfile(uid);
      if (!mounted || !profile.exists) return;
      setState(() {
        supportStyle = profile.data()?['supportStyle'] as String? ?? supportStyle;
        availability = profile.data()?['availability'] as String? ?? availability;
        muteRequests = profile.data()?['muteRequests'] as bool? ?? false;
        final status = CircleService.readWrittenStatus(
          profile.data()?['statusText'] as String? ?? '');
        writtenStatus = status.text;
        publishedNeed = status.need;
        selectedNeed = publishedNeed;
        final expiry = profile.data()?['statusExpiresAt'] as Timestamp?;
        statusJustToday = expiry != null;
        statusExpiresAt = expiry?.toDate();
        statusPostedAt = (profile.data()?['statusUpdatedAt'] as Timestamp?)?.toDate();
        if (expiry != null && !expiry.toDate().isAfter(DateTime.now())) writtenStatus = '';
        circleStatusController.text = writtenStatus;
      });
    } on Object {
      // Keep defaults until the member's profile can load.
    }
  }

  Future<void> _loadMyProfile() async {
    final username = await ProfileService.currentUsername();
    if (!mounted) return;
    setState(() {
      myUsername = username?.trim() ?? '';
    });
  }

  Future<void> _openAvatarBuilder() async {
    try {
      final profile = await ProfileService().loadProfile();
      if (!mounted) return;
      await Navigator.of(context).push<bool>(
        MaterialPageRoute(builder: (_) => AvatarBuilderScreen(profile: profile)),
      );
      VillageAvatar.invalidate(profile.uid);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not open your avatar builder: $error')),
      );
    }
  }

  void _connectCircleData() {
    requestSubscription = circleService.incomingRequests().listen(
      (requests) {
        if (!mounted) return;
        requestByUid
          ..clear()
          ..addEntries(
            requests.map((request) =>
                MapEntry(request.sender.uid, request)),
          );
        setState(() {
          _requestLoadFailed = false;
          incomingRequests = requests.map((request) {
            final username = request.sender.username;
            return _CircleCandidate(
              username,
              '@$username',
              username.isEmpty ? '?' : username[0].toUpperCase(),
              paleSage,
              request.sender.uid,
            );
          }).toList();
        });
      },
      onError: (_) {
        if (mounted) setState(() => _requestLoadFailed = true);
      },
    );

    memberSubscription = circleService.members().listen(
      (people) {
        if (!mounted) return;
        setState(() {
          _membersLoaded = true;
          _membersFailed = false;
          circleMembers = people.map((person) {
            final username = person.username;
            return _CircleMember(
              person.displayName,
              username.isEmpty ? '?' : username[0].toUpperCase(),
              paleSage,
              person.status.isEmpty ? 'Connected' : person.status,
              !person.deleted,
              person.uid,
              person.photoUrl,
              person.deleted,
            );
          }).toList();
        });
        _watchCircleUnread();
        _watchCircleCheckIns();
      },
      onError: (_) {
        if (mounted) {
          setState(() => _membersFailed = true);
          _watchCircleCheckIns();
        }
      },
    );
  }

  void _watchCircleUnread() {
    final active = _visibleCircleMembers
        .where((member) => !_isTestMember(member))
        .map((member) => member.uid).whereType<String>().toSet();
    for (final uid in _unreadSubscriptions.keys.toList()) {
      if (!active.contains(uid)) {
        _unreadSubscriptions.remove(uid)?.cancel();
        _unreadByMember.remove(uid);
      }
    }
    for (final uid in active) {
      _unreadSubscriptions.putIfAbsent(uid, () =>
        circleService.unreadMessageCount(uid).listen((count) {
          if (mounted && _unreadSubscriptions.containsKey(uid)) {
            setState(() => _unreadByMember[uid] = count);
          }
        }, onError: (_) {
          if (mounted) setState(() => _unreadByMember.remove(uid));
        }));
    }
  }

  void _watchCircleCheckIns() {
    final self = FirebaseAuth.instance.currentUser?.uid;
    if (self == null) return;
    final active = <String>{
      self,
      if (!_membersFailed)
        ..._visibleCircleMembers.where((member) => !_isTestMember(member))
            .map((member) => member.uid).whereType<String>(),
    };
    final retained = Map<String, Map<String, dynamic>>.of(_checkIns.value);
    for (final uid in _checkInSubscriptions.keys.toList()) {
      if (!active.contains(uid)) {
        _checkInSubscriptions.remove(uid)?.cancel();
        retained.remove(uid);
      }
    }
    _checkIns.value = retained;
    for (final uid in active) {
      _checkInSubscriptions.putIfAbsent(uid, () =>
        circleService.supportProfile(uid).listen((snapshot) {
          if (!mounted || !_checkInSubscriptions.containsKey(uid)) return;
          final updated = Map<String, Map<String, dynamic>>.of(_checkIns.value);
          final data = snapshot.data();
          if (data == null || (uid != self && snapshot.metadata.isFromCache)) {
            updated.remove(uid);
          } else {
            updated[uid] = data;
          }
          _checkIns.value = updated;
        }, onError: (_) {
          if (!mounted || !_checkInSubscriptions.containsKey(uid)) return;
          _checkIns.value = Map.of(_checkIns.value)..remove(uid);
        }));
    }
  }

  Future<void> _loadStatus() async {
    final savedStatus = await _preferences.getString(_key(_statusKey));
    final savedNote = await _preferences.getString(_key(_statusNoteKey));
    final savedReachOuts =
        await _preferences.getStringList(_key(_reachOutsKey)) ?? const [];
    final savedDismissedReminders =
        await _preferences.getStringList(_key(_dismissedRemindersKey)) ??
            const [];
    final savedDismissedActivity =
        await _preferences.getStringList(_key(_dismissedActivityKey)) ??
            const [];
    final savedCircleMessages =
        await _preferences.getStringList(_key(_circleMessagesKey)) ?? const [];
    final savedCircleMoments =
        await _preferences.getStringList(_key(_circleMomentsKey)) ?? const [];
    final loadedCircleMessages = <_CircleMessage>[];
    for (final item in savedCircleMessages) {
      try {
        loadedCircleMessages.add(
          _CircleMessage.fromJson(jsonDecode(item) as Map<String, dynamic>),
        );
      } on Object {
        // Keep the rest if one locally saved message is damaged.
      }
    }
    loadedCircleMessages.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final loadedCircleMoments = <_CircleMoment>[];
    for (final item in savedCircleMoments) {
      try {
        loadedCircleMoments.add(
          _CircleMoment.fromJson(jsonDecode(item) as Map<String, dynamic>),
        );
      } on Object {
        // Keep the rest if one locally saved moment is damaged.
      }
    }
    loadedCircleMoments.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final loadedReachOuts = <_ReachOut>[];
    for (final item in savedReachOuts) {
      try {
        loadedReachOuts.add(
          _ReachOut.fromJson(jsonDecode(item) as Map<String, dynamic>),
        );
      } on Object {
        // Keep the rest if one locally saved request is damaged.
      }
    }
    loadedReachOuts.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    if (!mounted) return;
    setState(() {
      if (savedStatus != null && statuses.contains(savedStatus)) {
        status = savedStatus;
      }
      sharedStatusNote = savedNote ?? '';
      statusNoteController.text = sharedStatusNote;
      myReachOuts = loadedReachOuts;
      circleMessages = loadedCircleMessages;
      circleMoments = loadedCircleMoments;
      dismissedReminders
        ..clear()
        ..addAll(
          savedDismissedReminders
              .map(int.tryParse)
              .whereType<int>(),
        );
      dismissedActivity
        ..clear()
        ..addAll(
          savedDismissedActivity
              .map(int.tryParse)
              .whereType<int>(),
        );
    });
  }

  Future<void> _chooseStatus(String option) async {
    setState(() {
      status = option;
      sharedStatusNote = '';
      statusNoteController.clear();
    });
    await _preferences.setString(_key(_statusKey), option);
    await _preferences.setString(_key(_statusNoteKey), '');
    try {
      await circleService.updateStatus(option);
    } on Object {
      // The status remains saved locally while offline.
    }
  }

  Future<void> _shareStatus() async {
    final note = statusNoteController.text.trim();
    if (note.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Write a short status first.')),
      );
      return;
    }
    setState(() {
      sharedStatusNote = note;
      statusNoteController.clear();
    });
    await _preferences.setString(_key(_statusKey), status);
    await _preferences.setString(_key(_statusNoteKey), note);
    try {
      await circleService.updateStatus(note);
    } on Object {
      // The status remains saved locally while offline.
    }
    if (!mounted) return;
    FocusScope.of(context).unfocus();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Shared with your Circle.')),
    );
  }

  @override
  void dispose() {
    requestSubscription?.cancel();
    memberSubscription?.cancel();
    _statusClock?.cancel();
    for (final subscription in _checkInSubscriptions.values) {
      subscription.cancel();
    }
    _checkInSubscriptions.clear();
    _checkIns.dispose();
    for (final subscription in _unreadSubscriptions.values) {
      subscription.cancel();
    }
    statusNoteController.dispose();
    circleStatusController.dispose();
    _orbitController.dispose();
    super.dispose();
  }

  Future<void> _saveDismissedItems() async {
    await _preferences.setStringList(
      _key(_dismissedRemindersKey),
      dismissedReminders.map((index) => index.toString()).toList(),
    );
    await _preferences.setStringList(
      _key(_dismissedActivityKey),
      dismissedActivity.map((index) => index.toString()).toList(),
    );
  }

  Future<void> _dismissReminder(int index) async {
    setState(() => dismissedReminders.add(index));
    await _saveDismissedItems();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text('Care reminder removed.'),
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () {
            setState(() => dismissedReminders.remove(index));
            _saveDismissedItems();
          },
        ),
      ),
    );
  }

  Future<void> _dismissActivity(int index) async {
    setState(() => dismissedActivity.add(index));
    await _saveDismissedItems();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text('Circle activity removed.'),
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () {
            setState(() => dismissedActivity.remove(index));
            _saveDismissedItems();
          },
        ),
      ),
    );
  }

  Future<void> _saveReachOuts() {
    return _preferences.setStringList(
      _key(_reachOutsKey),
      myReachOuts.map((item) => jsonEncode(item.toJson())).toList(),
    );
  }

  Future<void> _toggleReachOut(int index) async {
    setState(() {
      myReachOuts[index] = myReachOuts[index].copyWith(
        completed: !myReachOuts[index].completed,
      );
    });
    await _saveReachOuts();
  }

  Future<void> _deleteReachOut(int index) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: cream,
        title: const Text('Delete this reach-out?'),
        content: const Text(
          'This permanently removes it from My Reach-Outs.',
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
    if (confirmed != true || !mounted || index >= myReachOuts.length) return;
    setState(() => myReachOuts.removeAt(index));
    await _saveReachOuts();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Reach-out deleted.')),
    );
  }

  Future<void> _openReachOut({required String audience}) async {
    final need = selectedNeed;
    if (need == null) return;
    final controller = TextEditingController();
    final sent = await _openCirclePage<_ReachOut>(
      context: context, backgroundColor: cream,
      builder: (sheetContext) => Padding(
        padding: EdgeInsets.fromLTRB(22, 4, 22, MediaQuery.viewInsetsOf(sheetContext).bottom + 24),
        child: SingleChildScrollView(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Reach Out', style: GoogleFonts.playfairDisplay(color: sage, fontSize: 31, fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            Text(need, style: const TextStyle(color: gold, fontWeight: FontWeight.w800)),
            const SizedBox(height: 18),
            Container(
              padding: const EdgeInsets.all(13),
              decoration: BoxDecoration(color: paleSage, borderRadius: BorderRadius.circular(16)),
              child: Row(children: [
                const Icon(Icons.lock_outline_rounded, color: sage, size: 19),
                const SizedBox(width: 9),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('Sending privately to', style: TextStyle(fontSize: 11)),
                  Text(audience, style: const TextStyle(fontWeight: FontWeight.w800)),
                ])),
              ]),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: controller, autofocus: true, minLines: 3, maxLines: 6, maxLength: 500,
              decoration: InputDecoration(
                hintText: 'Add what would feel helpful (optional)…',
                filled: true, fillColor: Colors.white.withValues(alpha: .62),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
              ),
            ),
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: () => Navigator.pop(sheetContext, _ReachOut(type: need, message: controller.text.trim(), audience: audience, createdAt: DateTime.now())),
                style: FilledButton.styleFrom(backgroundColor: sage, padding: const EdgeInsets.all(16)),
                icon: const Icon(Icons.favorite_outline_rounded),
                label: const Text('Send private reach-out'),
              ),
            ),
          ]),
        ),
      ),
    );
    controller.dispose();
    if (sent != null && mounted) {
      final recipients = _visibleCircleMembers.where((member) =>
          sent.audience == 'My whole Circle' || member.name == sent.audience).toList();
      if (recipients.isEmpty) return;
      try {
        var delivered = 0;
        for (final member in recipients) {
          if (member.uid == null || _isTestMember(member)) continue;
          final preferences = await circleService.fetchSupportProfile(member.uid!);
          if (preferences.data()?['muteRequests'] == true ||
              preferences.data()?['availability'] == 'Away today') continue;
          await circleService.sendMessage(
            recipient: CirclePerson(uid: member.uid!,
              username: member.name.replaceFirst('@', '')),
            text: '${sent.type}${sent.message.isEmpty ? '' : ': ${sent.message}'}',
          );
          delivered++;
        }
        if (delivered == 0 && !_isTestCircle) {
          if (mounted) ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Your chosen people are away or have muted requests.')));
          return;
        }
      } on Object {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not send to everyone. Some messages may have sent; check your chats before retrying.')),
        );
        return;
      }
      if (!mounted) return;
      setState(() { selectedNeed = null; myReachOuts.insert(0, sent); });
      await _saveReachOuts();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Your reach-out was shared with ${sent.audience}.')),
      );
    }
  }

  Future<void> _saveCircleMessages() {
    return _preferences.setStringList(
      _key(_circleMessagesKey),
      circleMessages.map((item) => jsonEncode(item.toJson())).toList(),
    );
  }

  Future<void> _messageMember(_CircleMember member) async {
    if (member.deleted) return;
    final controller = TextEditingController();
    var submitted = false;
    final sentMessage = await _openCirclePage<String>(
      context: context,
      backgroundColor: cream,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setComposerState) => Padding(
        padding: EdgeInsets.fromLTRB(
          22,
          4,
          22,
          MediaQuery.viewInsetsOf(sheetContext).bottom + 24,
        ),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Message ${member.name}',
                style: GoogleFonts.playfairDisplay(
                  color: sage,
                  fontSize: 30,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              const Text('Send a calm, private message to someone you trust.'),
              const SizedBox(height: 16),
              TextField(
                controller: controller,
                autofocus: true,
                minLines: 3,
                maxLines: 6,
                maxLength: 500,
                decoration: InputDecoration(
                  hintText: 'Write your message…',
                  filled: true,
                  fillColor: Colors.white.withValues(alpha: .65),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
              ),
              const Row(
                children: [
                  Icon(Icons.lock_outline_rounded, color: sage, size: 17),
                  SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Only you and this Circle member can see this message.',
                      style: TextStyle(fontSize: 12),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: submitted ? null : () async {
                    if (submitted) return;
                    final message = controller.text.trim();
                    if (message.isEmpty) {
                      ScaffoldMessenger.of(sheetContext).showSnackBar(
                        const SnackBar(content: Text('Write a message first.')),
                      );
                      return;
                    }
                    setComposerState(() => submitted = true);
                    try {
                      if (member.uid != null && !_isTestMember(member)) {
                        await circleService.sendMessage(
                          recipient: CirclePerson(uid: member.uid!,
                            username: member.name.replaceFirst('@', '')),
                          text: message,
                        );
                      }
                      if (sheetContext.mounted) Navigator.pop(sheetContext, message);
                    } on Object {
                      if (!sheetContext.mounted) return;
                      setComposerState(() => submitted = false);
                      ScaffoldMessenger.of(sheetContext).showSnackBar(const SnackBar(
                        content: Text('Message was not sent. Check your connection and sign-in, then try again.')));
                    }
                  },
                  style: FilledButton.styleFrom(
                    backgroundColor: sage,
                    padding: const EdgeInsets.all(15),
                  ),
                  icon: const Icon(Icons.send_rounded),
                  label: Text(submitted ? 'Sending…' : 'Send Private Message'),
                ),
              ),
            ],
          ),
        ),
      ),
      ),
    );
    controller.dispose();

    if (sentMessage != null && mounted) {
      setState(() {
        circleMessages.insert(
          0,
          _CircleMessage(
            memberName: member.name,
            text: sentMessage,
            createdAt: DateTime.now(),
          ),
        );
      });
      await _saveCircleMessages();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Private message sent to ${member.name}.')),
      );
    }
  }

  Future<void> _quickCheckIn(_CircleMember member) async {
    if (member.deleted) return;
    var submitted = false;
    final checkIn = await _openCirclePage<String>(
      context: context, scrollBody: true,
      backgroundColor: cream,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 2, 18, 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Quick Check-In',
                style: GoogleFonts.playfairDisplay(
                  color: sage,
                  fontSize: 30,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text('Send ${member.name} a gentle one-tap message.'),
              const SizedBox(height: 12),
              for (final option in const [
                ('Thinking of you', Icons.favorite_outline_rounded),
                ('How are you doing?', Icons.waving_hand_outlined),
                ('Do you need anything?', Icons.volunteer_activism_outlined),
              ])
                Card(
                  color: Colors.white.withValues(alpha: .62),
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    side: const BorderSide(color: line),
                    borderRadius: BorderRadius.circular(15),
                  ),
                  child: ListTile(
                    leading: Icon(option.$2, color: sage),
                    title: Text(
                      option.$1,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    trailing: const Icon(Icons.send_rounded, size: 18),
                    onTap: () {
                      if (submitted) return;
                      submitted = true;
                      Navigator.pop(sheetContext, option.$1);
                    },
                  ),
                ),
              const SizedBox(height: 6),
              const Row(
                children: [
                  Icon(Icons.lock_outline_rounded, color: sage, size: 16),
                  SizedBox(width: 6),
                  Expanded(child: Text('Private to this Circle member.')),
                ],
              ),
            ],
          ),
        ),
      ),
    );

    if (checkIn != null && mounted) {
      if (member.uid != null && !_isTestMember(member)) {
        try {
          await circleService.sendMessage(
            recipient: CirclePerson(
              uid: member.uid!,
              username: member.name.replaceFirst('@', ''),
            ),
            text: checkIn,
          );
        } on Object {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Check-in was not sent. Check your connection and try again.'),
            ),
          );
          return;
        }
      }
      if (!mounted) return;
      setState(() {
        circleMessages.insert(
          0,
          _CircleMessage(
            memberName: member.name,
            text: checkIn,
            createdAt: DateTime.now(),
            isQuickCheckIn: true,
          ),
        );
      });
      await _saveCircleMessages();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('“$checkIn” sent privately to ${member.name}.'),
        ),
      );
    }
  }

  String _shortMessageDate(DateTime date) {
    final now = DateTime.now();
    if (now.year == date.year &&
        now.month == date.month &&
        now.day == date.day) {
      final hour = date.hour == 0
          ? 12
          : date.hour > 12
              ? date.hour - 12
              : date.hour;
      final minute = date.minute.toString().padLeft(2, '0');
      final period = date.hour >= 12 ? 'PM' : 'AM';
      return 'Today · $hour:$minute $period';
    }
    return '${date.month}/${date.day}/${date.year}';
  }

  Future<void> _openMemberProfile(_CircleMember member) async {
    final cachedMessages = circleMessages
        .where((item) => item.memberName == member.name).toList();
    final messageStream = member.uid != null && !_isTestMember(member)
        ? circleService.messages(member.uid!) : null;
    const posts = <String>[];
    var readErrorShown = false;
    final acknowledgedIds = <String>{};

    await _openCirclePage<void>(
      context: context,
      backgroundColor: cream,
      builder: (sheetContext) => StreamBuilder<List<CircleMessage>>(
        stream: messageStream,
        builder: (streamContext, snapshot) {
          final messages = snapshot.hasData
              ? snapshot.data!.map((message) => _CircleMessage(
                  memberName: member.name, text: message.text,
                  createdAt: message.createdAt,
                  isMine: message.senderUid == FirebaseAuth.instance.currentUser?.uid,
                )).toList()
              : cachedMessages;
          if (snapshot.hasData && member.uid != null &&
              ModalRoute.of(sheetContext)?.isCurrent == true) {
            final uid = FirebaseAuth.instance.currentUser?.uid;
            final unread = snapshot.data!.where((message) =>
              message.recipientUid == uid && message.readAt == null &&
              !acknowledgedIds.contains(message.id)).toList();
            if (unread.isNotEmpty) {
              acknowledgedIds.addAll(unread.map((message) => message.id));
              unawaited(circleService.markDisplayedMessagesRead(member.uid!, unread).catchError((Object error) {
                acknowledgedIds.removeAll(unread.map((message) => message.id));
                if (!readErrorShown && sheetContext.mounted) {
                  readErrorShown = true;
                  ScaffoldMessenger.of(sheetContext).showSnackBar(const SnackBar(
                    content: Text('Messages loaded, but unread status could not update. Reopen the chat to retry.')));
                }
              }));
            }
          }
          return ListView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
          children: [
            Row(
              children: [
                if (member.deleted)
                  const CircleAvatar(radius: 31, child: Icon(Icons.person_off_outlined))
                else VillageAvatar(uid: member.uid, radius: 31),
                const SizedBox(width: 13),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        member.name,
                        style: GoogleFonts.playfairDisplay(
                          color: sage,
                          fontSize: 29,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(member.status),
                    ],
                  ),
                ),
                const Icon(Icons.lock_outline_rounded, color: sage, size: 19),
              ],
            ),
            const SizedBox(height: 15),
            if (!member.deleted && member.uid != null && !_isTestMember(member))
              StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
                stream: circleService.supportProfile(member.uid!),
                builder: (context, snapshot) {
                  final profile = snapshot.data?.data();
                  if (profile == null || snapshot.data!.metadata.isFromCache ||
                      _membersFailed || !_visibleCircleMembers.any((person) => person.uid == member.uid)) {
                    return const SizedBox.shrink();
                  }
                  final status = _todaySharedStatus(profile, DateTime.now());
                  if (status == null && profile['supportStyle'] is! String &&
                      profile['availability'] is! String) return const SizedBox.shrink();
                  return Card(color: paleSage, child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (status != null) ...[
                          Text('Shared today', style: _homeType.title.copyWith(color: sage)),
                          if (status.text.isNotEmpty) Text(status.text),
                          if (status.need != null) Text('Needs: ${status.need}'),
                          const SizedBox(height: 8),
                        ],
                        if (profile['supportStyle'] is String)
                          Text('How to support ${member.name}: ${profile['supportStyle']}'),
                        if (profile['availability'] is String)
                          Text('Availability: ${profile['availability']}'),
                      ]),
                  ));
                }),
            if (member.deleted)
              const Text('This account was deleted. You can read your conversation history, but cannot send new messages.')
            else Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () {
                      Navigator.pop(sheetContext);
                      _messageMember(member);
                    },
                    style: FilledButton.styleFrom(backgroundColor: sage),
                    icon: const Icon(Icons.chat_bubble_outline_rounded),
                    label: const Text('Message'),
                  ),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () {
                      Navigator.pop(sheetContext);
                      _quickCheckIn(member);
                    },
                    style: OutlinedButton.styleFrom(
                      foregroundColor: sage,
                      side: const BorderSide(color: sage),
                    ),
                    icon: const Icon(Icons.favorite_outline_rounded),
                    label: const Text('Send Love'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 25),
            if (!member.deleted) TextButton.icon(onPressed: () async {
              Navigator.pop(sheetContext);
              final remove = await showDialog<bool>(context: context,
                builder: (dialogContext) => AlertDialog(
                  title: Text('Remove ${member.name} from your Circle?'),
                  content: const Text('They will no longer receive new Circle updates.'),
                  actions: [TextButton(onPressed: () => Navigator.pop(dialogContext, false),
                    child: const Text('Cancel')),
                    FilledButton(onPressed: () => Navigator.pop(dialogContext, true),
                      child: const Text('Remove'))]));
              if (remove == true && member.uid != null) {
                try { await circleService.removeMember(member.uid!); }
                on Object { if (mounted) ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Could not remove this person.'))); }
              }
            }, icon: const Icon(Icons.person_remove_outlined),
              label: const Text('Remove from Circle')),
            const SizedBox(height: 12),
            Text(
              'Messages between you',
              style: GoogleFonts.playfairDisplay(
                color: ink,
                fontSize: 22,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Private conversation history',
              style: TextStyle(color: Color(0xFF687067), fontSize: 12),
            ),
            const SizedBox(height: 10),
            if (snapshot.hasError)
              const Text('Could not load messages. Check your connection and reopen this chat.'),
            if (messageStream != null && !snapshot.hasData && !snapshot.hasError)
              const Center(child: CircularProgressIndicator()),
            if (messages.isEmpty)
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: .55),
                  border: Border.all(color: line),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Text(member.deleted ? 'No messages in this conversation.' :
                  'No messages yet. Send a message or a gentle check-in.'),
              )
            else
              for (final message in messages)
                Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(13),
                  decoration: BoxDecoration(
                    color: message.isQuickCheckIn
                        ? const Color(0xFFFFF3E4)
                        : paleSage,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        message.isQuickCheckIn
                            ? Icons.favorite_outline_rounded
                            : Icons.chat_bubble_outline_rounded,
                        color: message.isQuickCheckIn ? gold : sage,
                        size: 18,
                      ),
                      const SizedBox(width: 9),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              message.text,
                              style: const TextStyle(
                                color: ink,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              '${message.isMine ? 'You' : member.name} · '
                              '${_shortMessageDate(message.createdAt)}',
                              style: const TextStyle(fontSize: 10.5),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
            const SizedBox(height: 22),
            Text(
              'Posts shared by ${member.name}',
              style: GoogleFonts.playfairDisplay(
                color: ink,
                fontSize: 22,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Circle-only posts appear here—no likes or popularity counts.',
              style: TextStyle(color: Color(0xFF687067), fontSize: 12),
            ),
            const SizedBox(height: 10),
            if (posts.isEmpty)
              const Text('No Circle posts shared yet.')
            else
              for (final post in posts)
                Container(
                  margin: const EdgeInsets.only(bottom: 9),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: .62),
                    border: Border.all(color: line),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Text(post),
                ),
          ],
      );
        },
      ),
    );
  }


  Future<void> _findPeople() async {
    final searchController = TextEditingController();
    var results = <CirclePerson>[];
    final requested = <String>{};
    String? message;
    var searching = false;
    String? sendingUid;

    await _openCirclePage<void>(
      context: context,
      backgroundColor: cream,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) {
          Future<void> search() async {
            if (searching || sendingUid != null) return;
            final query = searchController.text.trim().replaceFirst(RegExp(r'^@+'), '');
            if (query.length < 2) {
              setSheetState(() {
                results = [];
                message = 'Enter at least 2 characters of their username.';
              });
              return;
            }
            setSheetState(() {
              searching = true;
              results = [];
              message = null;
            });
            try {
              final found = await circleService.searchPeople(query);
              if (!sheetContext.mounted) return;
              setSheetState(() {
                results = found;
                message = found.isEmpty
                    ? 'No matching members yet. Try their public @username.'
                    : null;
              });
            } on ProfileValidationException catch (error) {
              if (!sheetContext.mounted) return;
              setSheetState(() => message = error.message);
            } on Object {
              if (!sheetContext.mounted) return;
              setSheetState(() => message =
                  'Member search could not connect. Please try again.');
            } finally {
              if (sheetContext.mounted) setSheetState(() => searching = false);
            }
          }

          return Padding(
            padding: EdgeInsets.fromLTRB(
              22, 4, 22, MediaQuery.viewInsetsOf(context).bottom + 24,
            ),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Find Your People',
                    style: GoogleFonts.playfairDisplay(
                      color: sage, fontSize: 30, fontWeight: FontWeight.w600,
                    ),
                  ),
                  const Text(
                    'Search the start of their public username, then send a Circle request.',
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: searchController,
                    autofocus: true,
                    textInputAction: TextInputAction.search,
                    autocorrect: false,
                    decoration: InputDecoration(
                      hintText: 'Search @username',
                      prefixIcon: const Icon(Icons.search_rounded),
                      filled: true,
                      fillColor: Colors.white.withValues(alpha: .62),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    onSubmitted: (_) => search(),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: searching || sendingUid != null ? null : search,
                      style: FilledButton.styleFrom(backgroundColor: sage),
                      icon: searching
                          ? const SizedBox(width: 17, height: 17,
                              child: CircularProgressIndicator(
                                strokeWidth: 2, color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.search_rounded),
                      label: Text(searching ? 'Searching…' : 'Search'),
                    ),
                  ),
                  if (message != null) ...[
                    const SizedBox(height: 16),
                    Center(child: Text(message!)),
                  ],
                  for (final person in results)
                    Container(
                      margin: const EdgeInsets.only(top: 12),
                      padding: const EdgeInsets.all(13),
                      decoration: BoxDecoration(
                        color: paleSage,
                        border: Border.all(color: line),
                        borderRadius: BorderRadius.circular(17),
                      ),
                      child: Row(
                        children: [
                          VillageAvatar(uid: person.uid, radius: 20),
                          const SizedBox(width: 11),
                          Expanded(child: Text('@${person.username}',
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          )),
                          FilledButton(
                            onPressed: sendingUid != null || requested.contains(person.uid)
                                ? null
                                : () async {
                                    setSheetState(() => sendingUid = person.uid);
                                    try {
                                      await circleService.sendRequest(person);
                                      if (!sheetContext.mounted) return;
                                      setState(() => sentRequests.add('@${person.username}'));
                                      setSheetState(() {
                                        requested.add(person.uid);
                                        message = 'Circle request sent.';
                                      });
                                    } on CircleException catch (error) {
                                      if (!sheetContext.mounted) return;
                                      setSheetState(() => message = error.message);
                                    } on Object {
                                      if (!sheetContext.mounted) return;
                                      setSheetState(() => message =
                                          'Could not send the request. Try again.');
                                    } finally {
                                      if (sheetContext.mounted) {
                                        setSheetState(() => sendingUid = null);
                                      }
                                    }
                                  },
                            child: Text(requested.contains(person.uid)
                                ? 'Sent'
                                : sendingUid == person.uid ? 'Sending…' : 'Add'),
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 12),
                  const Row(
                    children: [
                      Icon(Icons.shield_outlined, color: sage, size: 17),
                      SizedBox(width: 6),
                      Expanded(child: Text(
                        'They join your Circle only after accepting.',
                        style: TextStyle(fontSize: 12),
                      )),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
    searchController.dispose();
  }

  Future<void> _acceptRequest(_CircleCandidate person) =>
      _respondToRequest(person, accept: true);

  Future<void> _declineRequest(_CircleCandidate person) =>
      _respondToRequest(person, accept: false);

  Future<void> _respondToRequest(_CircleCandidate person,
      {required bool accept}) async {
    final uid = person.uid;
    if (uid == null) return;
    final request = requestByUid[uid];
    if (request == null || _respondingToRequests.contains(uid)) return;
    setState(() => _respondingToRequests.add(uid));
    try {
      if (accept) {
        await circleService.acceptRequest(request);
      } else {
        await circleService.declineRequest(request);
      }
      if (!mounted) return;
      setState(() {
        incomingRequests.removeWhere((item) => item.uid == person.uid);
        requestByUid.remove(person.uid);
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(accept
            ? '${person.username} joined your Circle.'
            : '${person.username} request declined.')),
      );
    } on Object {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(accept
            ? 'Could not accept the request. Try again.'
            : 'Could not decline the request. Try again.')),
      );
    } finally {
      if (mounted) setState(() => _respondingToRequests.remove(person.uid));
    }
  }

  Future<String?> _chooseSupportAudience() {
    final members = _visibleCircleMembers;
    return _openCirclePage<String>(
      context: context, backgroundColor: cream,
      builder: (sheetContext) => SafeArea(
        child: SingleChildScrollView(child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 2, 18, 22),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Who needs to see this?',
              style: GoogleFonts.playfairDisplay(color: sage, fontSize: 29, fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            const Text('Choose your whole Circle or one person you trust.'),
            const SizedBox(height: 12),
            ListTile(
              leading: const CircleAvatar(backgroundColor: paleSage, child: Icon(Icons.groups_2_outlined, color: sage)),
              title: const Text('Share with my whole Circle', style: TextStyle(fontWeight: FontWeight.w800)),
              subtitle: Text(members.isEmpty
                  ? 'Add someone to your Circle to share a request'
                  : 'Everyone in your private Circle'),
              trailing: const Icon(Icons.arrow_forward_rounded, size: 18),
              onTap: members.isEmpty
                  ? null
                  : () => Navigator.pop(sheetContext, 'My whole Circle'),
            ),
            const Divider(color: line),
            if (members.isEmpty)
              ListTile(
                leading: const Icon(Icons.person_add_alt_1_rounded, color: sage),
                title: const Text('Add people'),
                onTap: () => Navigator.pop(sheetContext, ''),
              ),
            for (final member in members)
              ListTile(
                leading: VillageAvatar(uid: member.uid, radius: 20),
                title: Text(member.name),
                subtitle: Text(member.status),
                trailing: const Icon(Icons.arrow_forward_rounded, size: 18),
                onTap: () => Navigator.pop(sheetContext, member.name),
              ),
          ]),
        )),
      ),
    );
  }

  Future<void> _startAskMyCircle() async {
    final need = await _openCirclePage<String>(
      context: context, backgroundColor: cream,
      builder: (sheetContext) => SafeArea(
        child: SingleChildScrollView(child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 2, 18, 22),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('What do you need?',
              style: GoogleFonts.playfairDisplay(color: sage, fontSize: 29, fontWeight: FontWeight.w600)),
            const Text('Choose the support that would feel helpful.'),
            const SizedBox(height: 12),
            for (final choice in supportChoices)
              Card(
                margin: const EdgeInsets.only(bottom: 8), elevation: 0,
                color: Colors.white.withValues(alpha: .62),
                shape: RoundedRectangleBorder(side: const BorderSide(color: line), borderRadius: BorderRadius.circular(16)),
                child: ListTile(
                  leading: Icon(choice.$1, color: gold),
                  title: Text(choice.$2, style: const TextStyle(fontWeight: FontWeight.w800)),
                  subtitle: Text(choice.$3),
                  trailing: const Icon(Icons.arrow_forward_rounded, size: 18),
                  onTap: () => Navigator.pop(sheetContext, choice.$2),
                ),
              ),
          ]),
        )),
      ),
    );
    if (need == null || !mounted) return;
    await _requestSupport(need);
  }

  bool get _compactPhone =>
      (phoneBrowserWidth() ?? MediaQuery.sizeOf(context).width) < 600;

  int _easternUtcOffsetHours(DateTime utc) {
    int sunday(int year, int month, int nth) {
      final first = DateTime.utc(year, month, 1);
      return 1 + (7 - first.weekday) % 7 + (nth - 1) * 7;
    }
    final start = DateTime.utc(utc.year, 3, sunday(utc.year, 3, 2), 7);
    final end = DateTime.utc(utc.year, 11, sunday(utc.year, 11, 1), 6);
    return !utc.isBefore(start) && utc.isBefore(end) ? 4 : 5;
  }

  Widget _questionTab() => Padding(
    padding: const EdgeInsets.only(top: 14, bottom: 8),
    child: Material(
      color: paleSage,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () {
          final utc = DateTime.now().toUtc();
          final eastern = utc.subtract(Duration(hours: _easternUtcOffsetHours(utc)));
          Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => DailyVillageQuestionScreen(
              dateKey: DailyVillageQuestionService.dateKey(eastern))));
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
          child: Row(children: [
            const Icon(Icons.forum_outlined, color: sage),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Daily Village Question', style: GoogleFonts.playfairDisplay(
                  color: sage, fontSize: 19, fontWeight: FontWeight.w600)),
                const SizedBox(height: 3),
                const Text('One question. Many perspectives. One village.',
                  style: TextStyle(color: ink, fontSize: 12)),
              ])),
            const Icon(Icons.chevron_right, color: sage),
          ]),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: cream,
      body: SafeArea(
        top: !VillageRootTabLayout.hasHeader(context),
        child: SingleChildScrollView(
          key: const PageStorageKey('my-circle-overview-scroll'),
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 740),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (!VillageRootTabLayout.hasHeader(context))
                    Padding(
                      padding: const EdgeInsets.only(top: 10, bottom: 4),
                      child: Text('My Circle', textAlign: TextAlign.center,
                        style: HomeOverviewTypography.header(context, native: true, color: sage)),
                    ),
                  _activeCircleLayout(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _newCircleLayout() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _circleOrbit(),
        _questionTab(),
        const SizedBox(height: 8),
        if (incomingRequests.isNotEmpty || _requestLoadFailed) ...[
          _incomingRequestsCard(),
          const SizedBox(height: 12),
        ],
        Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 17),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: .62),
            border: Border.all(color: line),
            borderRadius: BorderRadius.circular(22),
          ),
          child: Column(
            children: [
              Text(
                'Start your Circle',
                style: GoogleFonts.playfairDisplay(
                  color: ink,
                  fontSize: 25,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'Invite the people you trust for private support and real check-ins.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13.5, height: 1.35),
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _findPeople,
                  style: FilledButton.styleFrom(
                    backgroundColor: sage,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  icon: const Icon(Icons.person_add_alt_1_rounded),
                  label: const Text('Invite your first person'),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        _privacyCard(),
      ],
    );
  }

  // The private orbit stays at the center. The approved overview separates
  // everyday support actions from planning and managing Circle connections.
  HomeCardTypography get _homeType => HomeCardTypography.forNativeOverview(context);

  Widget _activeCircleLayout() {
    final typography = _homeType;
    final signedIn = FirebaseAuth.instance.currentUser != null;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('Your people. Your space. Your support.',
        textAlign: TextAlign.center,
        style: typography.subtitle.copyWith(color: sage)),
      const SizedBox(height: 8),
      _circleOrbit(),
      _circleTodaySummary(),
      const SizedBox(height: 12),
      _circleQuickActions(),
      const SizedBox(height: 12),
      _circlePulse(),
      const SizedBox(height: 10),
      _circleManagementActions(),
      if (incomingRequests.isNotEmpty || _requestLoadFailed || _membersFailed)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: TextButton.icon(
            onPressed: _membersFailed ? _openMyPeople : _openCircleRequests,
            icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
            label: Text(_membersFailed ? 'Your people could not load'
              : _requestLoadFailed ? 'Circle requests could not load'
              : 'Circle requests (${incomingRequests.length})'),
          ),
        ),
      if (signedIn) ...[
        const SizedBox(height: 12),
        Row(children: [
          Expanded(child: Text('Circle Activity',
            style: typography.title.copyWith(color: ink))),
          TextButton(onPressed: _openCircleActivity,
            style: TextButton.styleFrom(foregroundColor: sage),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Text('See all', style: typography.subtitle.copyWith(color: sage)), const Icon(Icons.chevron_right_rounded, size: 16),
            ])),
        ]),
        _circleActivityList(preview: true),
      ],
    ]);
  }

  // This overview reads only the existing, permission-checked shared Circle
  // profiles. A badge never comes from the private daily wellness journal.
  ({String text, String? need})? _todaySharedStatus(
      Map<String, dynamic>? data, DateTime now) {
    if (data == null) return null;
    final updated = data['statusUpdatedAt'];
    if (updated is! Timestamp ||
        !DateUtils.isSameDay(updated.toDate().toLocal(), now.toLocal())) {
      return null;
    }
    final expiry = data['statusExpiresAt'];
    if (expiry is Timestamp && !expiry.toDate().isAfter(now)) return null;
    final raw = data['statusText'];
    if (raw is! String) return null;
    final status = CircleService.readWrittenStatus(raw);
    final text = status.text.trim();
    final need = status.need?.trim();
    if (text.isEmpty && (need == null || need.isEmpty)) return null;
    return (text: text, need: need == null || need.isEmpty ? null : need);
  }

  Widget _circleTodaySummary() =>
      ValueListenableBuilder<Map<String, Map<String, dynamic>>>(
        valueListenable: _checkIns,
        builder: (context, checkIns, _) {
          final now = DateTime.now();
          var checkedIn = 0;
          var needsSupport = 0;
          if (_membersLoaded && !_membersFailed) {
            for (final member in _visibleCircleMembers) {
              if (member.uid == null || _isTestMember(member)) continue;
              final status = _todaySharedStatus(checkIns[member.uid], now);
              if (status == null) continue;
              checkedIn++;
              if (status.need != null) needsSupport++;
            }
          }
          return Material(
            key: const ValueKey('circle-today-summary'),
            color: const Color(0xFFEFEDDC),
            borderRadius: BorderRadius.circular(15),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: FirebaseAuth.instance.currentUser == null
                  ? null : () => _openCircleActivity(),
              child: Stack(children: [
                Positioned(right: -8, top: -10,
                  child: IgnorePointer(child: Image.asset(
                    'assets/images/welcome_branch.png', width: 86,
                    color: const Color(0xFF81914B).withValues(alpha: .30),
                  ))),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  child: Row(children: [
                    SizedBox(width: 47, height: 43, child: Stack(
                      alignment: Alignment.center,
                      children: [
                        const Positioned(top: 0, child: Icon(Icons.groups_outlined,
                          color: Color(0xFF104A2C), size: 39)),
                        Positioned(bottom: 0, child: Container(
                          decoration: const BoxDecoration(
                            color: Color(0xFFEFEDDC), shape: BoxShape.circle),
                          child: const Icon(Icons.favorite_border_rounded,
                            color: Color(0xFF104A2C), size: 23),
                        )),
                      ],
                    )),
                    Container(width: 1, height: 42,
                      margin: const EdgeInsets.symmetric(horizontal: 10),
                      color: sage.withValues(alpha: .22)),
                    Expanded(child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Your Circle Today',
                          style: _homeType.title.copyWith(color: ink,
                            fontSize: math.max(15.0, _homeType.title.fontSize!))),
                        const SizedBox(height: 6),
                        if (_membersFailed || (!_membersLoaded &&
                            FirebaseAuth.instance.currentUser != null))
                          Text(_membersFailed ? 'Shared check-ins are unavailable.'
                                : 'Loading shared check-ins…',
                            style: _homeType.subtitle.copyWith(color: sage))
                        else LayoutBuilder(builder: (context, constraints) {
                          final checkIn = _circleTodayDetail(Icons.check_circle_rounded,
                            checkedIn == 0 ? 'No shared check-ins'
                              : checkedIn == 1 ? '1 person checked in'
                              : '$checkedIn people checked in', const Color(0xFF146C2C));
                          final support = _circleTodayDetail(Icons.favorite_border_rounded,
                            needsSupport == 0 ? 'No shared requests'
                              : '$needsSupport could use some love', const Color(0xFFB72D35));
                          // Keep both status indicators visible, even in an
                          // empty circle, without inventing example activity.
                          if (constraints.maxWidth < 190 ||
                              MediaQuery.textScalerOf(context).scale(1) > 1.3) {
                            return Column(crossAxisAlignment: CrossAxisAlignment.start,
                              children: [checkIn, const SizedBox(height: 5), support]);
                          }
                          return Row(children: [
                            Expanded(child: checkIn),
                            Container(width: 1, height: 17,
                              margin: const EdgeInsets.symmetric(horizontal: 6),
                              color: sage.withValues(alpha: .20)),
                            Expanded(child: support),
                          ]);
                        }),
                      ],
                    )),
                  ]),
                ),
              ]),
            ),
          );
        },
      );

  Widget _circleTodayDetail(IconData icon, String label, Color color) =>
      Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, color: color, size: 17),
        const SizedBox(width: 4),
        Flexible(child: Text(label,
          style: _homeType.subtitle.copyWith(color: ink, height: 1.15,
            fontSize: math.max(10.0, _homeType.subtitle.fontSize!)))),
      ]);

  List<QueryDocumentSnapshot<Map<String, dynamic>>> _actionableActivity(
      List<QueryDocumentSnapshot<Map<String, dynamic>>> docs) {
    final currentUid = FirebaseAuth.instance.currentUser?.uid;
    return docs.where((doc) {
      final data = doc.data();
      final author = data['authorUid'];
      return data['kind'] != 'group' && data['text'] is String &&
        (data['deletedAuthor'] == true || author == currentUid ||
          (!_membersFailed && _visibleCircleMembers.any((member) => member.uid == author)));
    }).toList();
  }

  Widget _circlePulse() => Material(
    key: const ValueKey('circle-pulse'),
    color: const Color(0xFF123C25),
    borderRadius: BorderRadius.circular(16),
    clipBehavior: Clip.antiAlias,
    child: Ink(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF31573B), Color(0xFF0C3B23)],
          begin: Alignment.centerLeft, end: Alignment.centerRight),
        borderRadius: BorderRadius.circular(16),
      ),
      child: InkWell(
        onTap: _editWrittenStatus,
        child: Stack(
          children: [
            Positioned(right: 34, top: 0, bottom: 0,
              child: IgnorePointer(child: Image.asset(
                'assets/images/welcome_branch.png',
                width: 110, fit: BoxFit.contain,
                color: Colors.white.withValues(alpha: .08),
              ))),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
              child: LayoutBuilder(builder: (context, constraints) {
                final narrow = constraints.maxWidth < 270 ||
                    MediaQuery.textScalerOf(context).scale(1) > 1.35;
                final callToAction = Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFAF0DF), borderRadius: BorderRadius.circular(30)),
                  child: Text('Check In',
                    style: _homeType.subtitle.copyWith(color: ink, fontWeight: FontWeight.w700)),
                );
                final copy = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Circle Pulse', style: _homeType.title.copyWith(color: Colors.white)),
                  const SizedBox(height: 4),
                  Text('Quickly check in and share how you’re doing with your circle.',
                    style: _homeType.subtitle.copyWith(color: Colors.white)),
                ]);
                return Row(children: [
                  const Icon(Icons.monitor_heart_outlined, color: Colors.white, size: 31),
                  Container(width: 1, height: 42, margin: const EdgeInsets.symmetric(horizontal: 10),
                    color: Colors.white.withValues(alpha: .35)),
                  Expanded(child: narrow
                    ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        copy, const SizedBox(height: 9), callToAction,
                      ])
                    : copy),
                  if (!narrow) ...[const SizedBox(width: 8), callToAction],
                ]);
              }),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _circleQuickActions() => LayoutBuilder(
    key: const ValueKey('circle-quick-actions'),
    builder: (context, constraints) {
      final actions = [
        _circleQuickAction(Icons.favorite_border_rounded, 'Send Love',
          () => _openCircleCheckIn(title: 'Send Love'),
          background: const Color(0xFF12442B), foreground: Colors.white),
        _circleQuickAction(Icons.chat_bubble_outline_rounded, 'Message',
          _openMessages, unread: _circleUnread,
          background: const Color(0xFFF7EDDC), foreground: const Color(0xFF123E27)),
        _circleQuickAction(Icons.volunteer_activism_outlined, 'I Need Support',
          _startAskMyCircle, background: const Color(0xFF65783D), foreground: Colors.white),
      ];
      if (constraints.maxWidth < 265 || MediaQuery.textScalerOf(context).scale(1) > 1.4) {
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (var i = 0; i < actions.length; i++) ...[
            if (i != 0) const SizedBox(height: 8), actions[i],
          ],
        ]);
      }
      return IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < actions.length; i++) ...[
            if (i != 0) const SizedBox(width: 8),
            Expanded(child: actions[i]),
          ],
        ]));
    },
  );

  Widget _circleQuickAction(IconData icon, String label, VoidCallback action,
      {required Color background, required Color foreground, int unread = 0}) =>
    Material(
      color: background, borderRadius: BorderRadius.circular(15),
      elevation: 2, shadowColor: const Color(0x26000000),
      child: InkWell(
        onTap: action, borderRadius: BorderRadius.circular(15),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 9),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Badge(isLabelVisible: unread > 0,
              label: Text(unread > 99 ? '99+' : '$unread'),
              child: Icon(icon, color: foreground, size: 26)),
            const SizedBox(height: 4),
            Text(label, textAlign: TextAlign.center,
              style: _homeType.title.copyWith(color: foreground, height: 1.1,
                fontSize: math.max(13.0, _homeType.title.fontSize!))),
          ]),
        ),
      ),
    );

  Widget _circleManagementActions() => LayoutBuilder(
    key: const ValueKey('circle-management-actions'),
    builder: (context, constraints) {
      final plan = _circleManagementAction(Icons.calendar_today_outlined,
        'Do Life Together', 'Plan, share & support', _openDoLifeTogether);
      final manage = _circleManagementAction(Icons.groups_outlined,
        'Manage Circle', 'Add or remove people', _openMyPeople,
        unread: incomingRequests.length);
      if (constraints.maxWidth < 290 || MediaQuery.textScalerOf(context).scale(1) > 1.4) {
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          plan, const SizedBox(height: 8), manage,
        ]);
      }
      return IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [Expanded(child: plan), const SizedBox(width: 8),
          Expanded(child: manage)]));
    },
  );

  Widget _circleManagementAction(IconData icon, String title, String subtitle,
      VoidCallback action, {int unread = 0}) => Material(
    color: const Color(0xFFFFFBF3),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(15),
      side: const BorderSide(color: line),
    ),
    child: InkWell(
      borderRadius: BorderRadius.circular(15), onTap: action,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 15),
        child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
          Badge(isLabelVisible: unread > 0,
            label: Text(unread > 99 ? '99+' : '$unread'),
            child: Icon(icon, color: const Color(0xFF175133), size: 29)),
          const SizedBox(width: 9),
          Expanded(child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: _homeType.title.copyWith(color: ink)),
              const SizedBox(height: 4),
              Text(subtitle, style: _homeType.subtitle.copyWith(color: sage)),
            ],
          )),
        ]),
      ),
    ),
  );

  Widget _activityEmpty(String message) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(border: Border.all(color: line),
      borderRadius: BorderRadius.circular(17)),
    child: Text(message, textAlign: TextAlign.center,
      style: _homeType.subtitle.copyWith(color: sage)),
  );

  String _activityLabel(Map<String, dynamic> data) {
    if (data['kind'] == 'win') return 'Shared a win';
    switch (data['groupId']) {
      case 'goal': return 'Shared goal';
      case 'plan': return 'Made a plan';
      case 'accountability': return 'Accountability';
      case 'appreciation': return 'Appreciation note';
      default: return data['kind'] == 'support' ? 'Support request' : 'Shared a moment';
    }
  }

  Widget _circleActivityList({required bool preview}) =>
    StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: circleService.activity(),
      builder: (context, snapshot) =>
        ValueListenableBuilder<Map<String, Map<String, dynamic>>>(
          valueListenable: _checkIns,
          builder: (context, checkIns, _) {
            final now = DateTime.now();
            final self = FirebaseAuth.instance.currentUser?.uid;
            final entries = <({DateTime? at, Widget tile})>[];
            for (final doc in _actionableActivity(snapshot.data?.docs ?? [])) {
              final timestamp = doc.data()['createdAt'];
              entries.add((at: timestamp is Timestamp ? timestamp.toDate() : null,
                tile: _circleActivityTile(doc)));
            }
            for (final entry in checkIns.entries) {
              final data = entry.value;
              final peers = _visibleCircleMembers.where((person) => person.uid == entry.key);
              final peer = peers.isEmpty ? null : peers.first;
              // Never display a removed or deleted person's status. Firestore
              // rules independently restrict profile reads to accepted members.
              if (entry.key != self && (peer == null || _membersFailed)) continue;
              final expiry = data['statusExpiresAt'];
              if (expiry is Timestamp && !expiry.toDate().isAfter(now)) continue;
              final timestamp = data['statusUpdatedAt'];
              if (timestamp is! Timestamp) continue;
              final raw = data['statusText'];
              final status = CircleService.readWrittenStatus(raw is String ? raw : '');
              final body = status.text.trim().isNotEmpty
                  ? status.text.trim() : (status.need ?? '').trim();
              if (body.isEmpty) continue;
              entries.add((at: timestamp.toDate(),
                tile: _circleCheckInTile(entry.key, peer, body, timestamp.toDate())));
            }
            entries.sort((a, b) => (b.at?.millisecondsSinceEpoch ?? 0)
                .compareTo(a.at?.millisecondsSinceEpoch ?? 0));
            final visible = preview ? entries.take(2).toList() : entries;
            if (visible.isEmpty) {
              return _activityEmpty(snapshot.hasError
                ? 'Activity is unavailable. Try again shortly.'
                : !snapshot.hasData ? 'Loading your Circle activity…'
                : 'Your shared check-ins, wins and plans will appear here.');
            }
            return Material(
              color: const Color(0xFFFFFCF6),
              clipBehavior: Clip.antiAlias,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15),
                side: const BorderSide(color: line)),
              child: Column(children: [
                for (var i = 0; i < visible.length; i++) ...[
                  if (i != 0) const Divider(height: 1, thickness: 1, indent: 12, endIndent: 12, color: line),
                  visible[i].tile,
                ],
                if (snapshot.hasError)
                  const Padding(padding: EdgeInsets.all(8),
                    child: Text('Some shared activity is unavailable.', style: TextStyle(fontSize: 12))),
              ]),
            );
          },
        ),
    );

  Widget _circleActivityRow({
    required String? uid, required String title, required String body,
    required DateTime? timestamp, required VoidCallback onTap,
  }) => InkWell(
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
      child: Row(children: [
        VillageAvatar(uid: uid, radius: 18),
        const SizedBox(width: 10),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, maxLines: 2, overflow: TextOverflow.ellipsis,
            style: _homeType.subtitle.copyWith(color: ink, fontWeight: FontWeight.w700)),
          const SizedBox(height: 3),
          Text(body, maxLines: 1, overflow: TextOverflow.ellipsis,
            style: _homeType.subtitle.copyWith(color: sage)),
        ])),
        if (timestamp != null && MediaQuery.textScalerOf(context).scale(1) <= 1.5) ...[
          const SizedBox(width: 5),
          Text(_statusAge(timestamp).replaceFirst('Posted ', ''),
            style: _homeType.subtitle.copyWith(color: sage, fontSize: _homeType.subtitle.fontSize! * 10 / 13)),
        ],
        const SizedBox(width: 4),
        const Icon(Icons.chevron_right_rounded, color: sage, size: 17),
      ]),
    ),
  );

  Widget _circleActivityTile(QueryDocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data();
    final author = data['authorUid'];
    final uid = data['deletedAuthor'] == true || author is! String ? null : author;
    final peers = _visibleCircleMembers.where((person) => person.uid == uid);
    final peer = peers.isEmpty ? null : peers.first;
    final isMine = uid != null && uid == FirebaseAuth.instance.currentUser?.uid;
    final timestamp = data['createdAt'];
    final label = _activityLabel(data);
    return _circleActivityRow(
      uid: uid,
      title: data['kind'] == 'win'
          ? '${isMine ? 'You' : _sharedAuthorName(data)} shared a win'
          : '${isMine ? 'You' : _sharedAuthorName(data)} · $label',
      body: data['text'] as String,
      timestamp: timestamp is Timestamp ? timestamp.toDate() : null,
      onTap: () => _openCirclePage<void>(
        context: context, backgroundColor: cream,
        builder: (sheetContext) => SafeArea(child: SingleChildScrollView(
          padding: const EdgeInsets.all(22),
          child: Column(mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(label, style: GoogleFonts.playfairDisplay(
                color: sage, fontSize: 24, fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              Text(data['text'] as String),
              if (timestamp is Timestamp) Text(_statusAge(timestamp.toDate())),
              if (peer != null) ...[
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: () {
                    Navigator.pop(sheetContext);
                    if (_visibleCircleMembers.any((member) => member.uid == peer.uid)) {
                      _openMemberProfile(peer);
                    }
                  },
                  icon: const Icon(Icons.chat_bubble_outline_rounded),
                  label: const Text('Reply privately')),
              ],
            ]),
        )),
      ),
    );
  }

  Widget _circleCheckInTile(String uid, _CircleMember? peer, String body, DateTime timestamp) {
    final isMine = uid == FirebaseAuth.instance.currentUser?.uid;
    return _circleActivityRow(
      uid: uid,
      title: '${isMine ? 'You' : peer?.name ?? 'Circle member'} · Circle check-in',
      body: body, timestamp: timestamp,
      onTap: () async {
        if (isMine) { await _editWrittenStatus(); return; }
        if (peer == null || !_visibleCircleMembers.any((person) => person.uid == uid)) return;
        await _openCirclePage<void>(
          context: context, backgroundColor: cream,
          builder: (sheetContext) => SafeArea(child: SingleChildScrollView(
            padding: const EdgeInsets.all(22),
            child: Column(mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text('${peer.name} · Circle check-in',
                  style: GoogleFonts.playfairDisplay(color: sage, fontSize: 22, fontWeight: FontWeight.w700)),
                const SizedBox(height: 10),
                Text(body),
                Text(_statusAge(timestamp), style: const TextStyle(color: sage, fontSize: 12)),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: () {
                    Navigator.pop(sheetContext);
                    if (_visibleCircleMembers.any((member) => member.uid == uid)) {
                      _openMemberProfile(peer);
                    }
                  },
                  icon: const Icon(Icons.chat_bubble_outline_rounded),
                  label: const Text('Reply privately')),
              ]),
          )),
        );
      },
    );
  }

  Future<void> _openCircleActivity() => Navigator.of(context).push<void>(
    MaterialPageRoute<void>(builder: (_) => Scaffold(
      backgroundColor: cream,
      appBar: AppBar(backgroundColor: cream, title: const Text('Circle Activity')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(18),
        child: Center(child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 740),
          child: _circleActivityList(preview: false),
        )),
      ),
    )),
  );

  Future<T?> _openCirclePage<T>({
    required BuildContext context,
    required WidgetBuilder builder,
    Color? backgroundColor,
    bool useRootNavigator = false,
    bool scrollBody = false,
  }) => Navigator.of(context, rootNavigator: useRootNavigator).push<T>(
    MaterialPageRoute<T>(builder: (pageContext) => Scaffold(
      backgroundColor: backgroundColor ?? cream,
      appBar: AppBar(
        backgroundColor: backgroundColor ?? cream,
        foregroundColor: sage,
        title: const Text('My Circle'),
        elevation: 0,
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 740),
            child: SizedBox(
              width: double.infinity,
              child: MediaQuery.removeViewInsets(
                context: pageContext, removeBottom: true,
                child: Builder(builder: (contentContext) {
                  final content = builder(contentContext);
                  return scrollBody ? SingleChildScrollView(child: content) : content;
                }),
              ),
            ),
          ),
        ),
      ),
    )),
  );

  Future<void> _circleHubPage(String title, List<(IconData, String, String, VoidCallback)> options) =>
    Navigator.of(context).push<void>(MaterialPageRoute<void>(builder: (_) => Scaffold(
      backgroundColor: cream,
      appBar: AppBar(backgroundColor: cream, foregroundColor: sage, title: Text(title)),
      body: Center(child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 740),
        child: ListView(padding: const EdgeInsets.all(16), children: [
          for (final option in options)
            Card(
              color: const Color(0xFFFFFCF6),
              elevation: 0,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14),
                side: const BorderSide(color: line)),
              child: ListTile(
                leading: Icon(option.$1, color: sage, size: 26),
                title: Text(option.$2, style: GoogleFonts.playfairDisplay(
                  color: ink, fontSize: 17, fontWeight: FontWeight.w700)),
                subtitle: Text(option.$3),
                trailing: const Icon(Icons.chevron_right_rounded, color: sage),
                onTap: option.$4,
              ),
            ),
        ]),
      )),
    )));

  Future<void> _openMyPeople() => _circleHubPage('Manage Circle', [
      (Icons.people_outline_rounded, 'My connections', 'See your trusted people', _showAllPeople),
      (Icons.person_add_alt_1_rounded, 'Find and invite people', 'Invite someone to your private Circle', _findPeople),
      (Icons.inbox_outlined, 'Circle requests (${incomingRequests.length})', 'Review pending invitations', _openCircleRequests),
      (Icons.tune_rounded, 'Support preferences', 'How you like to receive support', _editSupportProfile),
      (Icons.edit_outlined, 'My status', 'Update your private check-in', _editWrittenStatus),
      (Icons.favorite_outline_rounded, 'Check on someone', 'Reach out to a trusted person', _openCircleCheckIn),
    ]);

  Future<void> _openCircleRequests() async {
    await _openCirclePage<void>(
      context: context, backgroundColor: cream,
      builder: (_) => StatefulBuilder(builder: (context, refresh) =>
        SafeArea(child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('Circle requests', style: GoogleFonts.playfairDisplay(fontSize: 25)),
            if (_requestLoadFailed) const Text('Could not load requests. Reopen the app to retry.')
            else if (incomingRequests.isEmpty) const Text('No pending requests.')
            else for (final person in incomingRequests.toList())
              ListTile(
                leading: VillageAvatar(uid: person.uid, radius: 20),
                title: Text(person.username),
                subtitle: Wrap(spacing: 8, children: [
                  TextButton(onPressed: _respondingToRequests.contains(person.uid) ? null : () async {
                    final operation = _acceptRequest(person);
                    refresh(() {});
                    await operation;
                    if (context.mounted) refresh(() {});
                  }, child: const Text('Accept')),
                  TextButton(onPressed: _respondingToRequests.contains(person.uid) ? null : () async {
                    final operation = _declineRequest(person);
                    refresh(() {});
                    await operation;
                    if (context.mounted) refresh(() {});
                  }, child: const Text('Decline')),
                ]),
              ),
          ]),
        )),
      ),
    );
  }

  Future<String?> _circleMenu(String title, List<(IconData, String, String)> options) =>
    _openCirclePage<String>(
      context: context, backgroundColor: cream,
      builder: (sheetContext) => SafeArea(child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 4, 18, 20),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(title, style: GoogleFonts.playfairDisplay(color: sage, fontSize: 25)),
          const SizedBox(height: 12),
          for (final option in options)
            ListTile(
              leading: Icon(option.$1, color: sage),
              title: Text(option.$2),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => Navigator.pop(sheetContext, option.$3),
            ),
        ]),
      )),
    );

  Future<void> _openMessages() => _circleHubPage('Messages', [
      (Icons.groups_outlined, 'Circle chats', 'Private conversations with your circle', _showCircleChats),
      (Icons.chat_bubble_outline_rounded, 'Village chats', 'Your conversations across the Village', () =>
        Navigator.of(context).push<void>(MaterialPageRoute<void>(builder: (_) => const PrivateMessagesScreen()))),
      (Icons.diversity_1_outlined, 'Journey partners', 'Your anonymous connections', _openJourneyPartners),
    ]);

  Future<void> _openJourneyPartners() => Navigator.of(context).push<void>(
    MaterialPageRoute<void>(builder: (_) => const JourneyPartnersScreen()));

  Future<void> _openCircleCheckIn({String title = 'Check on someone'}) async {
    final people = _visibleCircleMembers;
    if (people.isEmpty) { await _findPeople(); return; }
    final choice = await _circleMenu(title, [
      for (final member in people)
        if (member.uid != null)
          (Icons.favorite_outline_rounded, member.name, member.uid!),
    ]);
    if (!mounted || choice == null) return;
    final matches = _visibleCircleMembers.where((member) => member.uid == choice);
    if (matches.isNotEmpty) await _quickCheckIn(matches.first);
  }

  Future<void> _openDoLifeTogether() => _circleHubPage('Do Life Together', [
      (Icons.diversity_1_outlined, 'Find a Journey Partner', 'Find someone anonymously across the whole Village', _openJourneyPartners),
      (Icons.flag_outlined, 'Start a shared goal', 'Work toward a goal with your Circle', () => _startCirclePlan('goal')),
      (Icons.calendar_today_outlined, 'Make a plan', 'Make time for each other', () => _startCirclePlan('plan')),
      (Icons.check_circle_outline, 'Find accountability', 'Stay consistent together', () => _startCirclePlan('accountability')),
      (Icons.favorite_outline_rounded, 'Send appreciation', 'Let your people know they matter', () => _startCirclePlan('appreciation')),
      (Icons.emoji_events_outlined, 'Celebrate a win', 'Share your progress', _shareSomethingGood),
      (Icons.volunteer_activism_outlined, 'Check on someone', 'Reach out privately', _openCircleCheckIn),
      (Icons.history_rounded, 'View shared activity', 'Read your Circle updates', _openCircleActivity),
    ]);

  Future<void> _startCirclePlan(String choice) async {
    if (_visibleCircleMembers.isEmpty) { await _findPeople(); return; }
    final (title, hint) = switch (choice) {
      'goal' => ('Start a shared goal', 'What would you like to work toward together?'),
      'plan' => ('Make a plan', 'What would you like to do, and when?'),
      'accountability' => ('Find accountability', 'What would you like help staying consistent with?'),
      _ => ('Send appreciation', 'What would you like your people to know?'),
    };
    final note = await _writeCircleText(title, hint);
    if (note != null && mounted) {
      await _shareWithCircle('moment', note, groupId: choice);
    }
  }

  Future<void> _shareUpdate() async {
    final choice = await _openCirclePage<String>(
      context: context, scrollBody: true,
      backgroundColor: cream,
      builder: (sheetContext) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: const Icon(Icons.event_available_outlined, color: sage),
            title: const Text('Share a moment'),
            subtitle: const Text('Something happening in your life'),
            onTap: () => Navigator.pop(sheetContext, 'moment'),
          ),
          ListTile(
            leading: const Icon(Icons.auto_awesome_rounded, color: sage),
            title: const Text('Share a small win'),
            subtitle: const Text('Celebrate progress, big or small'),
            onTap: () => Navigator.pop(sheetContext, 'win'),
          ),
          ListTile(
            leading: const Icon(Icons.favorite_outline, color: sage),
            title: const Text('How I am feeling'),
            subtitle: const Text('Update your Circle status'),
            onTap: () => Navigator.pop(sheetContext, 'feeling'),
          ),
        ]),
      ),
    );
    if (!mounted || choice == null) return;
    switch (choice) {
      case 'moment':
        await _shareMilestone();
        break;
      case 'win':
        await _shareSomethingGood();
        break;
      case 'feeling':
        await _editWrittenStatus();
        break;
    }
  }

  String _statusAge(DateTime? date) {
    if (date == null) return 'Recently posted';
    final elapsed = DateTime.now().difference(date);
    if (elapsed.inMinutes < 1) return 'Posted just now';
    if (elapsed.inMinutes < 60) return 'Posted ${elapsed.inMinutes}m ago';
    if (elapsed.inHours < 24) return 'Posted ${elapsed.inHours}h ago';
    return 'Posted ${elapsed.inDays}d ago';
  }

  String _statusExpiry(DateTime? expiry) {
    if (expiry == null) return 'Visible until you change it';
    final remaining = expiry.difference(DateTime.now());
    if (remaining <= Duration.zero) return 'Expired';
    if (remaining.inHours > 0) return 'Expires in ${remaining.inHours}h ${remaining.inMinutes.remainder(60)}m';
    return 'Expires in ${remaining.inMinutes + 1}m';
  }

  Widget _compactStatusLauncher() => Material(
    color: paleSage,
    borderRadius: BorderRadius.circular(28),
    child: InkWell(
      borderRadius: BorderRadius.circular(28),
      onTap: () => _openCirclePage<void>(
        context: context,
        useRootNavigator: true,
        backgroundColor: cream,
        builder: (sheetContext) => StatefulBuilder(
          builder: (context, updateSheet) => Padding(
            padding: EdgeInsets.fromLTRB(12, 0, 12,
              MediaQuery.viewInsetsOf(context).bottom + 16),
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                _combinedCheckInCard(onChanged: () => updateSheet(() {})),
                TextButton(onPressed: () => Navigator.pop(sheetContext),
                  child: const Text('Done')),
              ]),
            ),
          ),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 18),
        child: Row(children: [
          const Icon(Icons.edit_note_rounded, color: sage, size: 46),
          const SizedBox(width: 16),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Post a status', style: GoogleFonts.playfairDisplay(
                fontSize: 16.5, height: 1.05, fontWeight: FontWeight.w700, color: ink)),
              const SizedBox(height: 6),
              Text(writtenStatus.isEmpty ? 'Share how you feel or what you need'
                  : writtenStatus,
                maxLines: 1, overflow: TextOverflow.ellipsis,
                style: GoogleFonts.inter(fontSize: 11.5, height: 1.18, color: ink)),
            ],
          )),
          const Icon(Icons.chevron_right_rounded, color: sage, size: 30),
        ]),
      ),
    ),
  );

  Widget _combinedCheckInCard({VoidCallback? onChanged}) => Container(
    width: double.infinity,
    padding: EdgeInsets.all(_compactPhone ? 9 : 12),
    decoration: BoxDecoration(color: paleSage, borderRadius: BorderRadius.circular(20)),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(child: Text('What do you need today?', style: GoogleFonts.playfairDisplay(
          color: ink, fontSize: _compactPhone ? 18 : 21, fontWeight: FontWeight.w700))),
        const Icon(Icons.lock_outline_rounded, size: 15, color: sage),
        const SizedBox(width: 4),
        const Text('Only my circle', style: TextStyle(fontSize: 11, color: sage)),
      ]),
      SizedBox(height: _compactPhone ? 6 : 10),
      if (!_compactPhone) ...[
        const Text('Your status', style: TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 5),
      ],
      TextField(controller: circleStatusController, maxLength: selectedNeed == null ? 280 : 240, maxLines: 2,
        minLines: 1, onChanged: (_) { setState(() {}); onChanged?.call(); },
        decoration: InputDecoration(hintText: 'Write how you are feeling…',
          filled: true, fillColor: cream, counterText: '', isDense: true,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)))),
      if ((writtenStatus.isNotEmpty || publishedNeed != null) &&
          (statusExpiresAt == null || statusExpiresAt!.isAfter(DateTime.now())))
        Padding(padding: const EdgeInsets.only(top: 4),
          child: Text('${_statusAge(statusPostedAt)} · ${_statusExpiry(statusExpiresAt)}',
            style: const TextStyle(fontSize: 11, color: sage))),
      SizedBox(height: _compactPhone ? 6 : 10),
      if (!_compactPhone) ...[
        const Text('What you need', style: TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 5),
      ],
      DropdownButtonFormField<String>(
        key: ValueKey(selectedNeed), initialValue: selectedNeed ?? '', isExpanded: true,
        decoration: InputDecoration(filled: true, fillColor: cream,
          isDense: true, border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14))),
        items: [
          const DropdownMenuItem(value: '', child: Text('No specific need')),
          for (final choice in supportChoices)
            DropdownMenuItem(value: choice.$2, child: Text(choice.$2,
              overflow: TextOverflow.ellipsis)),
        ],
        onChanged: (value) {
          setState(() => selectedNeed = value == '' ? null : value);
          onChanged?.call();
        },
      ),
      SizedBox(height: _compactPhone ? 6 : 10),
      SizedBox(width: double.infinity, child: FilledButton.icon(
        onPressed: circleStatusController.text.trim().isEmpty && selectedNeed == null
          ? null : () => _saveStatusWithFeedback(
              circleStatusController.text.trim(), statusJustToday, need: selectedNeed),
        style: FilledButton.styleFrom(backgroundColor: sage),
        icon: const Icon(Icons.send_rounded),
        label: const Text('Post to Circle'),
      )),
    ]),
  );

  Widget _writtenStatusCard({bool embedded = false}) => Container(
    width: double.infinity, padding: embedded ? EdgeInsets.zero : const EdgeInsets.all(12),
    decoration: embedded ? null : BoxDecoration(color: paleSage, borderRadius: BorderRadius.circular(20)),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(child: Text('Your status', style: GoogleFonts.playfairDisplay(
          color: ink, fontSize: 19, fontWeight: FontWeight.w700))),
        const Icon(Icons.lock_outline_rounded, size: 15, color: sage),
        const SizedBox(width: 4),
        const Text('Only my circle', style: TextStyle(fontSize: 11, color: sage)),
      ]),
      const SizedBox(height: 6),
      InkWell(onTap: _editWrittenStatus, child: Container(
        width: double.infinity, padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
        decoration: BoxDecoration(color: cream, borderRadius: BorderRadius.circular(14)),
        child: Row(children: [
          Expanded(child: Text(writtenStatus.isEmpty || (statusExpiresAt != null && !statusExpiresAt!.isAfter(DateTime.now()))
              ? 'Share how you are feeling…' : writtenStatus,
            style: const TextStyle(fontSize: 13, height: 1.35))),
          const SizedBox(width: 8),
          const Icon(Icons.edit_outlined, color: sage, size: 18),
        ]),
      )),
      if (writtenStatus.isNotEmpty && (statusExpiresAt == null || statusExpiresAt!.isAfter(DateTime.now())))
        Padding(padding: const EdgeInsets.only(top: 7),
          child: Text('${_statusAge(statusPostedAt)} · ${_statusExpiry(statusExpiresAt)}',
            style: const TextStyle(fontSize: 11, color: sage))),
    ]),
  );

  Future<void> _editWrittenStatus() async {
    final controller = TextEditingController(text: writtenStatus);
    var today = statusJustToday;
    final result = await _openCirclePage<(String, bool)>(context: context, scrollBody: true, backgroundColor: cream,
      builder: (sheetContext) => StatefulBuilder(builder: (context, update) =>
        Padding(padding: EdgeInsets.fromLTRB(20, 8, 20,
          MediaQuery.viewInsetsOf(sheetContext).bottom + 24),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('How are you feeling?', style: GoogleFonts.playfairDisplay(fontSize: 26)),
              const SizedBox(height: 12),
              TextField(controller: controller, maxLength: 280, minLines: 2, maxLines: 4,
                decoration: const InputDecoration(hintText: 'Write a status in your own words…',
                  border: OutlineInputBorder())),
              const Text('Only people in your Circle can see this.'),
              SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Just today'),
                subtitle: const Text('Otherwise it stays until you change it.'),
                value: today, onChanged: (value) => update(() => today = value)),
              SizedBox(width: double.infinity, child: FilledButton(
                onPressed: () => Navigator.pop(sheetContext, (controller.text.trim(), today)),
                child: const Text('Save status'))),
            ]))),
    );
    controller.dispose();
    if (result == null || !mounted) return;
    await _saveStatusWithFeedback(result.$1, result.$2);
  }

  Future<void> _saveStatusWithFeedback(String text, bool today, {String? need}) async {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Saving status…')));
    try {
      await circleService.saveWrittenStatus(text, today, need: need);
      if (mounted) {
        setState(() {
          writtenStatus = text;
          publishedNeed = need;
          statusJustToday = today;
          statusPostedAt = DateTime.now();
          statusExpiresAt = today ? DateTime.now().add(const Duration(days: 1)) : null;
        });
        await _loadSupportProfile();
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text.isEmpty
          ? 'Status cleared successfully' : 'Status posted successfully')));
      }
    } on Object catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          duration: const Duration(seconds: 12),
          content: Text(error is FirebaseException
            ? 'Could not save status (${error.code}): ${error.message ?? "Please try again."}'
            : 'Could not save status: ${error.toString().split("\\n").first.split(" CONTEXT:").first}'),
          action: SnackBarAction(label: 'Retry', onPressed: () => _saveStatusWithFeedback(text, today, need: need)),
        ));
      }
    }
  }

  void _showPeopleUpdates() {
    Navigator.of(context).push<void>(MaterialPageRoute<void>(
      builder: (_) => Scaffold(
        backgroundColor: cream,
        appBar: AppBar(backgroundColor: cream, title: const Text('From your people')),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [_peopleStatusFeed(showAll: true)],
        ),
      ),
    ));
  }

  Widget _peopleStatusFeed({bool showAll = false}) {
    if (_visibleCircleMembers.isEmpty) return _circleFeedMessage(
      'Your circle’s updates will appear here.');
    return Column(children: [
      for (final member in _visibleCircleMembers)
        if (member.uid != null && !_isTestMember(member))
          StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
            stream: circleService.supportProfile(member.uid!),
            builder: (context, snapshot) {
              final data = snapshot.data?.data();
              final expiry = data?['statusExpiresAt'] as Timestamp?;
              final valid = expiry == null || expiry.toDate().isAfter(DateTime.now());
              final status = CircleService.readWrittenStatus(
                valid ? (data?['statusText'] as String? ?? '') : '');
              final text = status.text;
              final need = status.need;
              if (text.isEmpty && (need == null || need.isEmpty)) return const SizedBox.shrink();
              final postedAt = (data?['statusUpdatedAt'] as Timestamp?)?.toDate();
              if (postedAt == null) return const SizedBox.shrink();
              return _peopleUpdateCard(
                uid: member.uid, name: member.name,
                time: _statusAge(postedAt),
                label: need == null || need.isEmpty ? null
                  : need == 'Encouragement' ? 'Needs encouragement' : 'In need of $need',
                text: text, postId: circleService.statusPostId(member.uid!, postedAt));
            }),
      _sharedActivityPreview(showAll: showAll),
    ]);
  }

  Widget _peopleUpdateCard({required String? uid, required String name,
    required String time, required String? label, required String text,
    required String postId}) =>
    Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 18),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: .72),
        border: Border.all(color: line),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        VillageAvatar(uid: uid, radius: 21),
        const SizedBox(width: 16),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Column(crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(name, style: const TextStyle(color: ink, fontWeight: FontWeight.w700, fontSize: 12.5)),
              const SizedBox(height: 4),
              Text(time, style: const TextStyle(color: sage, fontSize: 9.5)),
            ]),
          if (label != null) ...[
            const SizedBox(height: 8),
            Container(padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
              decoration: BoxDecoration(color: paleSage, borderRadius: BorderRadius.circular(12)),
              child: Text(label, style: const TextStyle(color: sage,
                fontWeight: FontWeight.w600, fontSize: 9.5))),
          ],
          if (text.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(text, maxLines: 3, overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: ink, fontSize: 12, height: 1.4)),
          ],
        ])),
        const SizedBox(width: 5),
        if (uid != null) Row(mainAxisSize: MainAxisSize.min, children: [
          StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
            stream: circleService.myHeart(uid, postId),
            builder: (context, snapshot) => IconButton(
              tooltip: snapshot.data?.exists == true ? 'Remove heart' : 'Heart post',
              icon: Icon(snapshot.data?.exists == true
                ? Icons.favorite_rounded : Icons.favorite_border_rounded, color: sage),
              onPressed: () async {
                try { await circleService.toggleHeart(uid, postId); }
                on Object { if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Could not update your heart.'))); }
              },
            ),
          ),
          IconButton(tooltip: 'Comment on post',
            icon: const Icon(Icons.chat_bubble_outline_rounded, color: sage),
            onPressed: () => _showPostComments(uid, postId)),
        ]),
      ]),
    );

  String _sharedAuthorName(Map<String, dynamic> data) =>
      data['deletedAuthor'] == true
          ? 'Deleted Member'
          : '@${(data['authorName'] as String? ?? 'Circle member').replaceFirst(RegExp(r'^@'), '')}';

  Future<void> _showPostComments(String authorUid, String postId) async {
    final controller = TextEditingController();
    final commentsStream = circleService.postComments(authorUid, postId);
    bool posting = false;
    bool sheetOpen = true;
    await _openCirclePage<void>(context: context,
      backgroundColor: cream,
      builder: (sheetContext) => StatefulBuilder(builder: (sheetContext, update) => Padding(
        padding: EdgeInsets.fromLTRB(18, 0, 18,
          MediaQuery.viewInsetsOf(sheetContext).bottom + 18),
        child: SafeArea(child: SizedBox(height: (MediaQuery.sizeOf(sheetContext).height * .48).clamp(140.0, 420.0).toDouble(), child: Column(children: [
          Text('Comments', style: GoogleFonts.playfairDisplay(fontSize: 24, color: ink)),
          Expanded(child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: commentsStream,
            builder: (context, snapshot) {
              if (snapshot.hasError) return const Center(child: Text('Could not load comments.'));
              final comments = snapshot.data?.docs ?? [];
              if (comments.isEmpty) return const Center(child: Text('Be the first to comment.'));
              return ListView(children: [for (final comment in comments)
                ListTile(title: Text(_sharedAuthorName(comment.data())),
                  subtitle: Text(comment.data()['text'] as String? ?? ''))]);
            })),
          Row(children: [
            Expanded(child: VillageReplyField(controller: controller, maxLength: 500,
              minLines: 1, maxLines: 2, enabled: !posting,
              decoration: const InputDecoration(hintText: 'Write a comment…'))),
            IconButton(icon: const Icon(Icons.send_rounded, color: sage),
              tooltip: 'Post comment', onPressed: posting ? null : () async {
                if (controller.text.trim().isEmpty) return;
                update(() => posting = true);
                try {
                  await circleService.commentOnPost(authorUid, postId, controller.text);
                  if (sheetOpen && sheetContext.mounted) controller.clear();
                } on Object {
                  if (sheetContext.mounted) ScaffoldMessenger.of(sheetContext).showSnackBar(
                    const SnackBar(content: Text('Could not post your comment.')));
                } finally {
                  if (sheetOpen && sheetContext.mounted) update(() => posting = false);
                }
              }),
          ]),
        ]))))),
    );
    sheetOpen = false;
    controller.dispose();
  }

  Widget _actionRow(IconData icon, String title, String subtitle,
      VoidCallback action, Color background) => Material(
    color: background, borderRadius: BorderRadius.circular(17),
    child: InkWell(onTap: action, borderRadius: BorderRadius.circular(17),
      child: Padding(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10), child: Row(children: [
        Icon(icon, color: sage, size: 21), const SizedBox(width: 10),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: GoogleFonts.playfairDisplay(fontSize: 16,
            fontWeight: FontWeight.w700)),
          Text(subtitle, maxLines: 2, overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 10.5)),
        ])),
        const Icon(Icons.chevron_right_rounded, color: sage),
      ]))));

  Widget _messagesCard() => Container(
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(color: blush, borderRadius: BorderRadius.circular(28)),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Messages', style: GoogleFonts.playfairDisplay(fontSize: 16.5,
        fontWeight: FontWeight.w700)),
      const SizedBox(height: 16),
      Row(children: [
        Expanded(child: _messageShortcut(Icons.groups_outlined, 'Circle chats',
          'Your people', _showCircleChats)),
        const SizedBox(width: 18),
        Expanded(child: _messageShortcut(Icons.chat_bubble_outline, 'Village chats',
          'Conversations', () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const PrivateMessagesScreen())))),
      ]),
    ]),
  );

  Widget _messageShortcut(IconData icon, String title, String subtitle,
      VoidCallback action) => Material(
    color: cream, borderRadius: BorderRadius.circular(24),
    child: InkWell(onTap: action, borderRadius: BorderRadius.circular(24),
      child: Padding(padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 22),
        child: Row(children: [
          Icon(icon, color: sage, size: 44), const SizedBox(width: 18),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, maxLines: 1, overflow: TextOverflow.ellipsis,
              style: GoogleFonts.playfairDisplay(fontSize: 16.5, fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis,
              style: GoogleFonts.inter(fontSize: 11.5, height: 1.18)),
          ])),
        ]))));

  Widget _circleFeedMessage(String message) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 32),
    child: Text(message, textAlign: TextAlign.center,
      style: GoogleFonts.inter(fontSize: 13, color: sage, height: 1.4)),
  );

  Widget _sharedActivityPreview({required bool showAll}) => StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
    stream: circleService.activity(),
    builder: (context, snapshot) {
      if (snapshot.hasError) return const Text('Circle updates are unavailable right now.');
      if (!snapshot.hasData) return _circleFeedMessage('Loading your circle’s updates…');
      final updates = snapshot.data!.docs.where((item) => item.data()['kind'] != 'group');
      final items = showAll ? updates : updates.take(2);
      if (items.isEmpty) return _circleFeedMessage('Your circle’s updates will appear here.');
      return Column(children: [for (final item in items)
        if ((item.data()['deletedAuthor'] == true || item.data()['authorUid'] is String) &&
            item.data()['createdAt'] is Timestamp)
        _peopleUpdateCard(
        uid: item.data()['deletedAuthor'] == true ? null : item.data()['authorUid'] as String?,
        name: _sharedAuthorName(item.data()),
        time: _statusAge((item.data()['createdAt'] as Timestamp?)?.toDate()),
        label: item.data()['kind'] == 'win' ? 'Win' : null,
        text: item.data()['text'] as String? ?? '',
        postId: item.data()['deletedAuthor'] == true ? '' :
          circleService.activityPostId(item.data()['authorUid'] as String,
            (item.data()['createdAt'] as Timestamp).toDate()),
      )]);
    },
  );

  Future<String?> _writeCircleText(String title, String hint) async {
    final controller = TextEditingController();
    final value = await _openCirclePage<String>(
      context: context, scrollBody: true,
      builder: (pageContext) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(title, style: GoogleFonts.playfairDisplay(color: sage, fontSize: 26, fontWeight: FontWeight.w700)),
          const SizedBox(height: 14),
          TextField(controller: controller, autofocus: true, maxLength: 500, maxLines: 4,
            decoration: InputDecoration(hintText: hint, border: const OutlineInputBorder())),
          const SizedBox(height: 12),
          FilledButton(onPressed: () {
            final text = controller.text.trim();
            if (text.isNotEmpty) Navigator.pop(pageContext, text);
          }, child: const Text('Continue')),
        ]),
      ),
    );
    controller.dispose();
    return value;
  }

  Future<void> _shareWithCircle(String kind, String text, {String groupId = ''}) async {
    if (_visibleCircleMembers.isEmpty) { await _findPeople(); return; }
    final audience = await _chooseSupportAudience();
    if (audience == null || !mounted) return;
    if (audience.isEmpty) { await _findPeople(); return; }
    final members = _visibleCircleMembers.where((member) =>
        audience == 'My whole Circle' || member.name == audience);
    final recipientUids = members.where((member) => !_isTestMember(member))
        .map((member) => member.uid).whereType<String>().toList();
    if (recipientUids.isEmpty) return;
    try {
      await circleService.shareActivity(kind: kind, text: text,
        groupId: groupId,
        recipientUids: recipientUids);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Shared with $audience.')));
    } on Object {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not share this. Try again.')));
    }
  }

  Future<void> _shareMilestone() async {
    final text = await _writeCircleText('Share a moment',
      'A milestone, interview, appointment, or day you want support');
    if (text != null && mounted) await _shareWithCircle('moment', text);
  }

  Future<void> _editSupportProfile() async {
    var style = supportStyle;
    var presence = availability;
    var muted = muteRequests;
    final save = await _openCirclePage<bool>(context: context, backgroundColor: cream,
      builder: (sheetContext) => StatefulBuilder(builder: (context, update) =>
        SafeArea(child: SingleChildScrollView(child: Padding(
          padding: const EdgeInsets.all(20), child: Column(mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('How to support me', style: GoogleFonts.playfairDisplay(fontSize: 27)),
            const SizedBox(height: 12),
            const Text('When I am having a hard day, I prefer:'),
            for (final option in ['Listen first', 'Advice welcome', 'Practical help', 'Give me space'])
              RadioListTile<String>(title: Text(option), value: option, groupValue: style,
                onChanged: (value) => update(() => style = value!)),
            const Divider(),
            const Text('My availability'),
            for (final option in ['Here to listen', 'Low energy', 'Away today'])
              RadioListTile<String>(title: Text(option), value: option, groupValue: presence,
                onChanged: (value) => update(() => presence = value!)),
            SwitchListTile(title: const Text('Mute Circle requests'), value: muted,
              onChanged: (value) => update(() => muted = value)),
            SizedBox(width: double.infinity, child: FilledButton(
              onPressed: () => Navigator.pop(sheetContext, true),
              child: const Text('Save preferences'))),
          ]),
        )))),
    );
    if (save != true || !mounted) return;
    try {
      await circleService.saveSupportProfile(style: style,
        availability: presence, muteRequests: muted);
      if (mounted) setState(() { supportStyle = style; availability = presence; muteRequests = muted; });
    } on Object {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not save your preferences.')));
    }
  }

  Future<void> _openGroupConversation() async {
    await Navigator.of(context).push<void>(MaterialPageRoute<void>(
      builder: (pageContext) => Scaffold(
        backgroundColor: cream,
        appBar: AppBar(backgroundColor: cream, title: const Text('Circle conversation')),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: () async {
            final reply = await _writeCircleText('Message your Circle', 'Write a message');
            if (reply != null && mounted) await _shareWithCircle('group', reply, groupId: 'main');
          }, label: const Text('Message Circle'), icon: const Icon(Icons.edit_outlined)),
        body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: circleService.activity(), builder: (context, snapshot) {
            if (snapshot.hasError) return const Center(child: Text('Conversation unavailable.'));
            if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
            final items = snapshot.data!.docs.where((item) => item.data()['kind'] == 'group').toList();
            if (items.isEmpty) return const Center(child: Text('Start a conversation with your Circle.'));
            return ListView(padding: const EdgeInsets.all(18), children: [
              for (final item in items) Card(child: ListTile(
                title: Text(_sharedAuthorName(item.data())),
                subtitle: Text(item.data()['text'] as String? ?? ''),
              )),
            ]);
          }),
      )));
  }

  Future<void> _requestSupport(String need) async {
    final audience = await _chooseSupportAudience();
    if (audience == null || !mounted) return;
    if (audience.isEmpty) {
      await _findPeople();
      return;
    }
    setState(() => selectedNeed = need);
    await _openReachOut(audience: audience);
  }

  Widget _supportRequestPanel({String title = 'What do you need today?', bool embedded = false}) {
    return Container(
      padding: embedded ? EdgeInsets.zero : const EdgeInsets.all(10),
      decoration: embedded ? null : BoxDecoration(color: paleSage, borderRadius: BorderRadius.circular(20)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title,
          style: GoogleFonts.playfairDisplay(color: ink, fontSize: 19,
            fontWeight: FontWeight.w700)),
        const SizedBox(height: 7),
        LayoutBuilder(builder: (context, constraints) {
          final dropdown = DropdownButtonFormField<String>(
            initialValue: selectedNeed,
            isExpanded: true,
            dropdownColor: cream,
            decoration: InputDecoration(
              filled: true,
              fillColor: cream,
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
            ),
            hint: const Text('Choose what you need', overflow: TextOverflow.ellipsis),
            items: [
              for (final choice in supportChoices)
                DropdownMenuItem(value: choice.$2, child: Row(children: [
                  Icon(choice.$1, color: sage, size: 18),
                  const SizedBox(width: 8),
                  Expanded(child: Text(choice.$2, overflow: TextOverflow.ellipsis)),
                ])),
            ],
            onChanged: (value) => setState(() => selectedNeed = value),
          );
          final choosePeople = FilledButton.icon(
            onPressed: selectedNeed == null ? null : () async {
              if (_visibleCircleMembers.isEmpty) {
                await _findPeople();
                return;
              }
              await _openReachOut(audience: 'My whole Circle');
            },
            style: FilledButton.styleFrom(backgroundColor: sage),
            icon: const Icon(Icons.people_outline_rounded),
            label: const Text('Share to Circle'),
          );
          if (constraints.maxWidth >= 340 &&
              MediaQuery.textScalerOf(context).scale(14) <= 18) {
            return Row(children: [
              Expanded(child: dropdown),
              const SizedBox(width: 8),
              choosePeople,
            ]);
          }
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            dropdown,
            const SizedBox(height: 6),
            choosePeople,
          ]);
        }),
      ]),
    );
  }

  Widget _featureShortcuts() {
    final features = <(IconData, String, String, Color, VoidCallback)>[
      (Icons.chat_bubble_outline_rounded, 'Private chats',
        'Safe, supportive conversations.', blush, _showCircleChats),
      (Icons.emoji_events_outlined, 'Small wins',
        'Celebrate progress, big or small.', paleSage, _showCircleUpdates),
      (Icons.event_outlined, 'Important dates',
        'Keep the moments that matter.', blush, _showImportantDates),
    ];
    return LayoutBuilder(builder: (context, constraints) {
      final columns = constraints.maxWidth < 290 ||
          MediaQuery.textScalerOf(context).scale(14) > 20 ? 1 : 2;
      Widget card((IconData, String, String, Color, VoidCallback) feature) {
        return Material(
            color: feature.$4.withValues(alpha: .75),
            borderRadius: BorderRadius.circular(21),
            child: InkWell(
              onTap: feature.$5, borderRadius: BorderRadius.circular(21),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Icon(feature.$1, color: sage, size: 22),
                  const SizedBox(height: 7),
                  Row(children: [
                    Expanded(child: Text(feature.$2,
                      style: GoogleFonts.playfairDisplay(color: ink, fontSize: 16,
                        fontWeight: FontWeight.w700))),
                    const Icon(Icons.chevron_right_rounded, color: sage, size: 18),
                  ]),
                  const SizedBox(height: 5),
                  Text(feature.$3, style: const TextStyle(fontSize: 11,
                    color: Color(0xFF667066), height: 1.25)),
                ]),
              ),
            ),
          );
      }
      return Column(children: [
        for (var start = 0; start < features.length; start += columns) ...[
          if (start > 0) const SizedBox(height: 10),
          IntrinsicHeight(child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var offset = 0; offset < columns && start + offset < features.length; offset++) ...[
                if (offset > 0) const SizedBox(width: 10),
                Expanded(child: card(features[start + offset])),
              ],
            ],
          )),
        ],
      ]);
    });
  }

  Widget _circleUpdateCard(_CircleMoment moment) {
    final member = _memberForMoment(moment);
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: .65),
        border: Border.all(color: line), borderRadius: BorderRadius.circular(20)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          VillageAvatar(
            uid: member?.uid ?? FirebaseAuth.instance.currentUser?.uid, radius: 22),
          const SizedBox(width: 10),
          Expanded(child: Text('${moment.author} shared a small win',
            style: const TextStyle(color: ink, fontWeight: FontWeight.w700))),
        ]),
        const SizedBox(height: 10),
        Text(moment.text, style: const TextStyle(color: ink, height: 1.4)),
        if (member != null)
          Align(alignment: Alignment.centerRight, child: TextButton.icon(
            onPressed: () => _openMomentActions(moment),
            icon: const Icon(Icons.favorite_outline_rounded, size: 18),
            label: const Text('Celebrate'),
          )),
      ]),
    );
  }

  Future<void> _showCircleChats() {
    final membersStream = _isTestCircle ? null : circleService.members();
    final unreadStreams = <String, Stream<int>>{};
    return Navigator.of(context).push<void>(MaterialPageRoute<void>(
      builder: (pageContext) => Scaffold(
        backgroundColor: cream,
        appBar: AppBar(backgroundColor: cream, title: const Text('Private chats')),
        body: StreamBuilder<List<CirclePerson>>(
          stream: membersStream,
          builder: (context, snapshot) {
            final members = snapshot.data?.map((person) => _CircleMember(
              person.displayName, person.username.isEmpty ? '?' : person.username[0].toUpperCase(),
              paleSage, person.status.isEmpty ? 'Connected' : person.status,
              !person.deleted, person.uid, person.photoUrl, person.deleted,
            )).toList() ?? (_isTestCircle ? _visibleCircleMembers : circleMembers);
            return ListView(padding: const EdgeInsets.all(18), children: [
          ListTile(
            leading: const Icon(Icons.groups_outlined, color: sage),
            title: const Text('Circle conversation'),
            subtitle: const Text('Talk with your whole Circle'),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: _openGroupConversation,
          ),
          const Divider(),
          const Text('Choose someone from your Circle to read or send a private message.'),
          const SizedBox(height: 14),
          if (snapshot.hasError)
            const Text('Could not refresh your Circle. Check your connection and reopen this page.'),
          if (membersStream != null && !snapshot.hasData && members.isEmpty && !snapshot.hasError)
            const Center(child: CircularProgressIndicator()),
          if (members.isEmpty)
            OutlinedButton.icon(onPressed: _findPeople,
              icon: const Icon(Icons.person_add_alt_1_rounded),
              label: const Text('Invite your first person')),
          for (final member in members)
            ListTile(
              leading: member.deleted ? const CircleAvatar(child: Icon(Icons.person_off_outlined)) : VillageAvatar(uid: member.uid, radius: 22),
              title: Text(member.name),
              subtitle: Text(member.status.isEmpty ? 'Open private conversation' : member.status),
              trailing: member.uid == null || _isTestMember(member)
                  ? const Icon(Icons.chat_bubble_outline_rounded, color: sage)
                  : StreamBuilder<int>(
                      stream: unreadStreams.putIfAbsent(member.uid!,
                        () => circleService.unreadMessageCount(member.uid!)),
                      builder: (context, snapshot) {
                        final unread = (snapshot.data ?? 0) > 0;
                        return Semantics(label: unread ? 'Unread messages' : 'Open chat',
                          child: Icon(unread ? Icons.mark_chat_unread_rounded :
                            Icons.chat_bubble_outline_rounded, color: sage));
                      },
                    ),
              onTap: () => _openMemberProfile(member),
            ),
        ]);
          },
        ),
      ),
    )).then((_) {});
  }

  Future<void> _showCircleUpdates() {
    return Navigator.of(context).push<void>(MaterialPageRoute<void>(
      builder: (pageContext) => Scaffold(
        backgroundColor: cream,
        appBar: AppBar(backgroundColor: cream, title: const Text('Small wins')),
        body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: circleService.activity(), builder: (context, snapshot) {
            if (snapshot.hasError) return const Center(child: Text('Small wins unavailable.'));
            if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
            final wins = snapshot.data!.docs.where((item) => item.data()['kind'] == 'win');
            return ListView(padding: const EdgeInsets.all(18), children: [
              OutlinedButton.icon(onPressed: _shareSomethingGood,
                icon: const Icon(Icons.celebration_outlined),
                label: const Text('Share a small win')),
              const SizedBox(height: 12),
              if (wins.isEmpty) const Text('Your small wins will appear here.'),
              for (final item in wins) Card(child: ListTile(
                title: Text(_sharedAuthorName(item.data())),
                subtitle: Text(item.data()['text'] as String? ?? ''),
              )),
            ]);
          }),
      ),
    )).then((_) {});
  }

  Future<void> _showImportantDates() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    final key = 'circle_important_dates_$uid';
    List<String> dates;
    try {
      dates = await _preferences.getStringList(key) ?? [];
    } on Object {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not load your dates. Try again.')));
      return;
    }
    if (!mounted) return;
    await Navigator.of(context).push<void>(MaterialPageRoute<void>(
      builder: (pageContext) => StatefulBuilder(
        builder: (context, updatePage) => Scaffold(
          backgroundColor: cream,
          appBar: AppBar(backgroundColor: cream, title: const Text('Important dates')),
          body: ListView(padding: const EdgeInsets.all(18), children: [
            const Text('Your private list, saved on this device. Add birthdays, milestones, or a day to check in.'),
            const SizedBox(height: 16),
            FilledButton.icon(
              icon: const Icon(Icons.add_rounded), label: const Text('Add a date'),
              onPressed: () async {
                final picked = await showDatePicker(context: context,
                  initialDate: DateTime.now(), firstDate: DateTime(2000),
                  lastDate: DateTime(2100));
                if (picked == null || !context.mounted) return;
                final controller = TextEditingController();
                final label = await showDialog<String>(context: context,
                  builder: (dialogContext) => AlertDialog(
                    title: const Text('What would you like to remember?'),
                    content: TextField(controller: controller, autofocus: true,
                      maxLength: 100, decoration: const InputDecoration(hintText: 'Mom’s birthday')),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(dialogContext),
                        child: const Text('Cancel')),
                      FilledButton(onPressed: () {
                        if (controller.text.trim().isNotEmpty)
                          Navigator.pop(dialogContext, controller.text.trim());
                      }, child: const Text('Save')),
                    ],
                  ));
                if (label == null || !context.mounted) return;
                final next = [...dates, jsonEncode({
                  'label': label, 'date': picked.toIso8601String(),
                })]..sort((a, b) => (jsonDecode(a)['date'] as String)
                    .compareTo(jsonDecode(b)['date'] as String));
                try {
                  await _preferences.setStringList(key, next);
                  if (context.mounted) updatePage(() => dates = next);
                } on Object {
                  if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Could not save this date. Try again.')));
                }
              },
            ),
            const SizedBox(height: 16),
            if (dates.isEmpty) const Text('No important dates yet.'),
            for (final raw in dates)
              Builder(builder: (context) {
                final item = jsonDecode(raw) as Map<String, dynamic>;
                final date = DateTime.parse(item['date'] as String);
                return Card(elevation: 0, color: paleSage,
                  child: ListTile(
                    leading: const Icon(Icons.event_outlined, color: sage),
                    title: Text(item['label'] as String),
                    subtitle: Text(MaterialLocalizations.of(context).formatMediumDate(date)),
                    trailing: IconButton(tooltip: 'Remove date',
                      icon: const Icon(Icons.delete_outline_rounded),
                      onPressed: () async {
                        final next = [...dates]..remove(raw);
                        try {
                          await _preferences.setStringList(key, next);
                          if (context.mounted) updatePage(() => dates = next);
                        } on Object {
                          if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Could not remove this date. Try again.')));
                        }
                      }),
                  ));
              }),
          ]),
        ),
      ),
    ));
  }

  String get _circleDisplayName {
    if (_isTestCircle) return 'Ariel';
    final displayName = FirebaseAuth.instance.currentUser?.displayName?.trim() ?? '';
    if (displayName.isNotEmpty) return displayName.split(RegExp(r'\s+')).first;
    final username = myUsername.trim().replaceFirst('@', '');
    return username.isEmpty ? 'You' : username;
  }

  Widget _circleOrbit() {
    final count = _visibleCircleMembers.length;
    final people = _visibleCircleMembers.take(count > 5 ? 4 : 5).toList();
    final moreCount = math.max(0, count - people.length);

    return AnimatedBuilder(
      animation: _orbitController,
      builder: (context, _) {
        final turn = _orbitController.value * 2 * math.pi;
        return LayoutBuilder(
          builder: (context, constraints) {
            const width = 390.0;
            const centerX = width / 2;
            const centerY = 176.0;
            // Keep the original animation speed with a more compact ring.
            const ringRadius = 137.0;
            const outerDiameter = 64.0;
            const badgeSize = 78.0;

            // Five evenly spaced positions match the approved Circle layout.
            const firstAngle = -math.pi / 2;
            double movingAngle(int index) =>
                firstAngle + (index * 2 * math.pi / 5) + turn;

            Offset positionFor(int index, double diameter) {
              final angle = movingAngle(index);
              return Offset(
                centerX + ringRadius * math.cos(angle) - diameter / 2,
                centerY + ringRadius * math.sin(angle) - diameter / 2,
              );
            }

            return SizedBox(
              width: double.infinity,
              height: (constraints.maxWidth * .66).clamp(190.0, 310.0).toDouble(),
              child: FittedBox(
                fit: BoxFit.contain,
                child: SizedBox(
                width: width,
                height: 352,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned(
                      left: centerX - ringRadius,
                      top: centerY - ringRadius,
                      child: CustomPaint(
                        size: const Size(274, 274),
                        painter: const _OrbitRingPainter(),
                      ),
                    ),
                    for (var index = 0; index < 5; index++)
                      Builder(
                        builder: (context) {
                          // Reserve the first position only when more people exist.
                          final memberIndex = moreCount > 0 ? index - 1 : index;
                          final isMoreBadge = index == 0 && moreCount > 0;
                          final hasPerson =
                              memberIndex >= 0 && memberIndex < people.length;
                          final point = positionFor(index, outerDiameter);
                          return Positioned(
                            left: point.dx,
                            top: point.dy,
                            child: isMoreBadge
                                ? const SizedBox.shrink()
                                : hasPerson
                                    ? _orbitPerson(
                                        people[memberIndex].name.replaceFirst('@', ''),
                                        people[memberIndex].uid,
                                        () => _openMemberProfile(people[memberIndex]),
                                      )
                                    : _orbitAddAvatar(),
                          );
                        },
                      ),
                    if (moreCount > 0)
                      Builder(
                        builder: (context) {
                          final point = positionFor(0, badgeSize);
                          return Positioned(
                            left: point.dx,
                            top: point.dy,
                            child: _orbitMorePeople(moreCount),
                          );
                        },
                      ),
                    Positioned(
                      left: centerX - 70,
                      top: centerY - 70,
                      child: _orbitYou(),
                    ),
                  ],
                ),
              ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _orbitMorePeople(int count) {
    return Semantics(
      button: true,
      label: 'View $count more amazing people',
      child: InkWell(
        onTap: _showAllPeople,
        borderRadius: BorderRadius.circular(43),
        child: Container(
          width: 78,
          height: 78,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: blush,
            border: Border.all(color: Colors.white, width: 3),
            boxShadow: const [
              BoxShadow(color: Color(0x12000000), blurRadius: 8, offset: Offset(0, 3)),
            ],
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                '+$count',
                style: GoogleFonts.playfairDisplay(
                  color: sage,
                  fontSize: 23,
                  fontWeight: FontWeight.w700,
                  height: 1,
                ),
              ),
              const SizedBox(height: 3),
              const Text(
                'AMAZING\nPEOPLE',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: sage,
                  fontSize: 7.1,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.2,
                  height: 1.25,
                ),
              ),
              const SizedBox(height: 2),
              const Icon(Icons.favorite_border_rounded, color: gold, size: 13),
            ],
          ),
        ),
      ),
    );
  }

  Widget _orbitYou() {
    final photoUrl = _isTestCircle
        ? 'https://images.unsplash.com/photo-1531123897727-8f129e1688ce?auto=format&fit=crop&w=320&q=85'
        : FirebaseAuth.instance.currentUser?.photoURL ?? '';
    return Semantics(
      button: true,
      label: 'Build your avatar',
      child: SizedBox(
        width: 140,
        height: 140,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              left: 4,
              top: 4,
              child: Material(
                color: gold,
                shape: const CircleBorder(),
                child: InkWell(
                  onTap: _openAvatarBuilder,
                  customBorder: const CircleBorder(),
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: _isTestCircle
                        ? CircleAvatar(radius: 62, backgroundImage: NetworkImage(photoUrl))
                        : VillageAvatar(uid: FirebaseAuth.instance.currentUser?.uid, radius: 62),
                  ),
                ),
              ),
            ),
            Positioned(
              right: 2,
              bottom: 2,
              child: Tooltip(
                message: 'Build your avatar',
                child: Material(
                  color: sage,
                  shape: CircleBorder(side: BorderSide(color: cream, width: 2)),
                  child: InkWell(
                    onTap: _openAvatarBuilder,
                    customBorder: const CircleBorder(),
                    child: const SizedBox(
                      width: 31,
                      height: 31,
                      child: Icon(Icons.edit_rounded, color: Colors.white, size: 15),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _orbitPerson(
    String name,
    String? uid,
    VoidCallback onTap,
  ) {
    return ValueListenableBuilder<Map<String, Map<String, dynamic>>>(
      valueListenable: _checkIns,
      child: Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Colors.white,
          border: Border.all(color: line, width: 1.5),
          boxShadow: const [
            BoxShadow(color: Color(0x16000000), blurRadius: 7, offset: Offset(0, 3)),
          ],
        ),
        child: VillageAvatar(uid: uid, radius: 28),
      ),
      builder: (context, checkIns, avatar) {
        final status = _membersFailed || !_membersLoaded || uid == null
            ? null : _todaySharedStatus(checkIns[uid], DateTime.now());
        final needsSupport = status?.need != null;
        final label = status == null ? name : needsSupport
            ? '$name requested support today' : '$name checked in today';
        return Tooltip(
          message: label,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(44),
            child: Stack(clipBehavior: Clip.none, children: [
              avatar!,
              if (status != null)
                Positioned(right: -2, bottom: -2,
                  child: Container(
                    key: ValueKey('circle-today-$uid'),
                    width: 23, height: 23,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: needsSupport ? const Color(0xFF9B4C44) : sage,
                      border: Border.all(color: Colors.white, width: 2),
                    ),
                    child: Icon(needsSupport ? Icons.favorite_rounded : Icons.check_rounded,
                      color: Colors.white, size: 13),
                  )),
            ]),
          ),
        );
      },
    );
  }

  Widget _orbitAddAvatar() {
    return Semantics(
      button: true,
      label: 'Invite someone to your Circle',
      child: InkWell(
        onTap: _findPeople,
        borderRadius: BorderRadius.circular(32),
        child: Container(
          width: 64,
          height: 64,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: const Color(0xFFF4F0E7),
            border: Border.all(color: Colors.white, width: 3),
            boxShadow: const [
              BoxShadow(color: Color(0x12000000), blurRadius: 7, offset: Offset(0, 3)),
            ],
          ),
          child: const Icon(Icons.add_rounded, color: sage, size: 28),
        ),
      ),
    );
  }

  Widget _orbitAddSpot() {
    return InkWell(
      onTap: _findPeople,
      borderRadius: BorderRadius.circular(30),
      child: const Column(
        children: [
          CircleAvatar(
            radius: 28,
            backgroundColor: Color(0xFFF4F0E7),
            child: Icon(Icons.add_rounded, color: Color(0xFF667769), size: 27),
          ),
          SizedBox(height: 4),
          SizedBox(
            width: 66,
            child: Text(
              'Add',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }

  Widget _momentsRow() {
    final moments = _visibleCircleMoments;
    if (moments.isEmpty) {
      return InkWell(
        onTap: _shareSomethingGood,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: .58),
            border: Border.all(color: line),
            borderRadius: BorderRadius.circular(20),
          ),
          child: const Row(
            children: [
              CircleAvatar(
                backgroundColor: Color(0xFFF7EDD7),
                child: Icon(Icons.auto_awesome_rounded, color: gold),
              ),
              SizedBox(width: 12),
              Expanded(
                child: Text(
                  'The good things will live here. Share the first one.',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                ),
              ),
              Icon(Icons.arrow_forward_rounded, color: sage),
            ],
          ),
        ),
      );
    }

    return SizedBox(
      height: 132,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: moments.length,
        separatorBuilder: (_, __) => const SizedBox(width: 10),
        itemBuilder: (context, index) => _momentCard(moments[index]),
      ),
    );
  }

  String _momentKey(_CircleMoment moment) =>
      '${moment.author}|${moment.text}';

  _CircleMember? _memberForMoment(_CircleMoment moment) {
    for (final member in _visibleCircleMembers) {
      if (member.name.toLowerCase() == moment.author.toLowerCase()) return member;
    }
    return null;
  }

  Future<void> _openMomentActions(_CircleMoment moment) async {
    final member = _memberForMoment(moment);
    if (member == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('This is your private win.')),
      );
      return;
    }
    await _openCirclePage<void>(
      context: context, scrollBody: true,
      backgroundColor: cream,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 4, 22, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Celebrate ${member.name}',
                style: GoogleFonts.playfairDisplay(color: ink, fontSize: 29, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              Text('“${moment.text}”'),
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () {
                    setState(() => heartedMoments.add(_momentKey(moment)));
                    Navigator.pop(sheetContext);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Heart sent to ${member.name}.')),
                    );
                  },
                  style: FilledButton.styleFrom(
                    backgroundColor: blush, foregroundColor: sage, padding: const EdgeInsets.all(15),
                  ),
                  icon: const Icon(Icons.favorite_rounded),
                  label: Text(heartedMoments.contains(_momentKey(moment)) ? 'Heart sent' : 'Send a heart'),
                ),
              ),
              const SizedBox(height: 9),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () { Navigator.pop(sheetContext); _quickCheckIn(member); },
                  style: OutlinedButton.styleFrom(foregroundColor: sage, side: const BorderSide(color: sage), padding: const EdgeInsets.all(15)),
                  icon: const Icon(Icons.waving_hand_outlined),
                  label: const Text('Check in'),
                ),
              ),
              const SizedBox(height: 9),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () { Navigator.pop(sheetContext); _messageMember(member); },
                  style: OutlinedButton.styleFrom(foregroundColor: sage, side: const BorderSide(color: line), padding: const EdgeInsets.all(15)),
                  icon: const Icon(Icons.chat_bubble_outline_rounded),
                  label: const Text('Message'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _momentCard(_CircleMoment moment) {
    final hearted = heartedMoments.contains(_momentKey(moment));
    return InkWell(
      onTap: () => _openMomentActions(moment),
      borderRadius: BorderRadius.circular(20),
      child: Ink(
        width: 205,
        padding: const EdgeInsets.all(15),
        decoration: BoxDecoration(
          color: moment.author == 'You' ? blush.withValues(alpha: .8) : paleSage,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(hearted ? Icons.favorite_rounded : Icons.celebration_outlined, color: hearted ? const Color(0xFFC56868) : gold, size: 22),
            const SizedBox(height: 8),
            Expanded(
              child: Text(moment.text, maxLines: 3, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, height: 1.18),
              ),
            ),
            Text(
              hearted ? 'Heart sent • ${moment.author}' : moment.author == 'You' ? 'You • just now' : moment.author,
              style: const TextStyle(fontSize: 11, color: Color(0xFF667769)),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _shareSomethingGood() async {
    final controller = TextEditingController();
    final text = await _openCirclePage<String>(
      context: context, scrollBody: true,
      backgroundColor: cream,
      builder: (sheetContext) => Padding(
        padding: EdgeInsets.fromLTRB(22, 6, 22, MediaQuery.viewInsetsOf(sheetContext).bottom + 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Share something good',
              style: GoogleFonts.playfairDisplay(color: ink, fontSize: 30, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 5),
            const Text('A win, a milestone, or a bright spot worth celebrating.'),
            const SizedBox(height: 16),
            TextField(
              controller: controller,
              autofocus: true,
              maxLength: 180,
              minLines: 3,
              maxLines: 5,
              decoration: InputDecoration(
                hintText: 'What happened?',
                filled: true,
                fillColor: Colors.white.withValues(alpha: .7),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(18)),
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: () => Navigator.pop(sheetContext, controller.text.trim()),
                style: FilledButton.styleFrom(
                  backgroundColor: sage,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                icon: const Icon(Icons.celebration_outlined),
                label: const Text('Add to Circle Moments'),
              ),
            ),
          ],
        ),
      ),
    );
    if (text == null || text.isEmpty || !mounted) return;
    await _shareWithCircle('win', text);
  }

  Future<void> _showAllPeople() {
    final controller = TextEditingController();
    var query = '';
    return _openCirclePage<void>(
      context: context,
      backgroundColor: cream,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) {
          final visible = _visibleCircleMembers.where((person) {
            final searchable = '${person.name} ${person.status}'.toLowerCase();
            return searchable.contains(query.toLowerCase());
          }).toList();
          return SafeArea(
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                22, 4, 22, 24 + MediaQuery.of(sheetContext).viewInsets.bottom,
              ),
              child: SizedBox(
                height: MediaQuery.of(sheetContext).size.height * .68,
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Everyone in your Circle',
                            style: GoogleFonts.playfairDisplay(
                              color: ink, fontSize: 28, fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        TextButton.icon(
                          onPressed: _findPeople,
                          icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
                          label: const Text('Invite'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: controller,
                      onChanged: (value) => setSheetState(() => query = value.trim()),
                      decoration: InputDecoration(
                        hintText: 'Search your Circle',
                        prefixIcon: const Icon(Icons.search_rounded),
                        filled: true,
                        fillColor: Colors.white.withValues(alpha: .65),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
                          borderSide: const BorderSide(color: line),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
                          borderSide: const BorderSide(color: line),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Expanded(
                      child: visible.isEmpty
                          ? const Center(child: Text('No one matches that search.'))
                          : ListView.separated(
                              itemCount: visible.length,
                              separatorBuilder: (_, __) => const Divider(height: 1),
                              itemBuilder: (_, index) {
                                final person = visible[index];
                                return ListTile(
                                  contentPadding: const EdgeInsets.symmetric(vertical: 3),
                                  leading: VillageAvatar(uid: person.uid, radius: 20),
                                  title: Text(person.name.replaceFirst('@', '')),
                                  subtitle: Text(person.status),
                                  trailing: const Icon(Icons.chevron_right_rounded),
                                  onTap: () {
                                    Navigator.pop(sheetContext);
                                    _openMemberProfile(person);
                                  },
                                );
                              },
                            ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    ).whenComplete(controller.dispose);
  }

  Widget _myStatusStrip(String name, String profileStatus) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
      decoration: BoxDecoration(
        color: paleSage.withValues(alpha: .72),
        borderRadius: BorderRadius.circular(22),
      ),
      child: Row(
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              VillageAvatar(uid: FirebaseAuth.instance.currentUser?.uid, radius: 23),
              Positioned(
                right: -1, bottom: -1,
                child: Container(
                  width: 11, height: 11,
                  decoration: BoxDecoration(
                    color: const Color(0xFF5D8E62),
                    shape: BoxShape.circle,
                    border: Border.all(color: paleSage, width: 2),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name, style: const TextStyle(color: ink, fontSize: 15, fontWeight: FontWeight.w800)),
                const SizedBox(height: 1),
                Text(profileStatus, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: sage, fontSize: 13)),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Edit your status',
            onPressed: () => FocusScope.of(context).requestFocus(FocusNode()),
            icon: const Icon(Icons.edit_outlined, color: sage, size: 19),
          ),
        ],
      ),
    );
  }

  Widget _peopleShelf(String name) {
    final people = _visibleCircleMembers.take(3).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [
          Text('Your people',
            style: GoogleFonts.playfairDisplay(color: ink, fontSize: 28, fontWeight: FontWeight.w700)),
          const Spacer(),
          TextButton.icon(
            onPressed: _findPeople,
            style: TextButton.styleFrom(foregroundColor: sage),
            icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
            label: const Text('Invite'),
          ),
        ]),
        const Text('The people you trust to show up.',
          style: TextStyle(fontSize: 12.5, color: Color(0xFF667769))),
        const SizedBox(height: 14),
        Row(children: [
          _personShelfItem(
            label: 'You',
            status: _shortStatusLabel(),
            isYou: true,
            uid: FirebaseAuth.instance.currentUser?.uid,
          ),
          for (final person in people)
            _personShelfItem(
              label: person.name.replaceFirst('@', ''),
              status: person.status,
              uid: person.uid,
              onTap: () => _openMemberProfile(person),
            ),
          for (var i = people.length; i < 3; i++) _addPersonShelfItem(),
        ]),
      ],
    );
  }

  Widget _personShelfItem({
    required String label,
    required String status,
    String? uid,
    bool isYou = false,
    VoidCallback? onTap,
  }) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Column(children: [
          Stack(clipBehavior: Clip.none, children: [
            VillageAvatar(
              uid: uid ?? (isYou ? FirebaseAuth.instance.currentUser?.uid : null),
              radius: 27,
            ),
            Positioned(
              right: -1, bottom: -1,
              child: Container(
                width: 12, height: 12,
                decoration: BoxDecoration(
                  color: const Color(0xFF5D8E62), shape: BoxShape.circle,
                  border: Border.all(color: cream, width: 2),
                ),
              ),
            ),
          ]),
          const SizedBox(height: 6),
          Text(label, maxLines: 1, overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
          Text(status, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 9.5, color: Color(0xFF667769))),
        ]),
      ),
    );
  }

  Widget _addPersonShelfItem() {
    return Expanded(
      child: InkWell(
        onTap: _findPeople,
        borderRadius: BorderRadius.circular(20),
        child: const Column(children: [
          CircleAvatar(
            radius: 27, backgroundColor: Color(0xFFF4F0E7),
            child: Icon(Icons.add_rounded, color: Color(0xFF667769), size: 25),
          ),
          SizedBox(height: 6),
          Text('Add', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
          Text('', style: TextStyle(fontSize: 9.5)),
        ]),
      ),
    );
  }

  Widget _statusChoices() {
    const options = <(String, IconData)>[
      ('Available to listen', Icons.person_outline_rounded),
      ('Quiet today', Icons.dark_mode_outlined),
      ('I need support', Icons.favorite_border_rounded),
    ];
    return Row(children: [
      for (var index = 0; index < options.length; index++) ...[
        if (index > 0) const SizedBox(width: 8),
        Expanded(
          child: InkWell(
            onTap: () => _chooseStatus(options[index].$1),
            borderRadius: BorderRadius.circular(18),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              height: 80,
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 8),
              decoration: BoxDecoration(
                color: status == options[index].$1 ? paleSage : Colors.white.withValues(alpha: .48),
                border: Border.all(
                  color: status == options[index].$1 ? sage : line,
                  width: status == options[index].$1 ? 1.8 : 1),
                borderRadius: BorderRadius.circular(18),
              ),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(options[index].$2, color: sage, size: 21),
                const SizedBox(height: 5),
                Text(
                  switch (options[index].$1) {
                    'Available to listen' => 'Listen',
                    'Quiet today' => 'Quiet',
                    _ => 'Support',
                  },
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                ),
              ]),
            ),
          ),
        ),
      ],
    ]);
  }

  Widget _checkOnSomeoneCard() {
    return InkWell(
      onTap: _openCheckOnSomeone,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
        decoration: BoxDecoration(
          color: blush.withValues(alpha: .78),
          borderRadius: BorderRadius.circular(20),
        ),
        child: const Row(children: [
          CircleAvatar(
            backgroundColor: Color(0xFFFFEEE8),
            child: Icon(Icons.favorite_border_rounded, color: sage),
          ),
          SizedBox(width: 12),
          Expanded(child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Check on someone', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
              SizedBox(height: 2),
              Text('A small reach-out can mean a lot.', style: TextStyle(fontSize: 12.5)),
            ],
          )),
          Icon(Icons.arrow_forward_rounded, color: sage),
        ]),
      ),
    );
  }

  Widget _trustedPeoplePanel() {
    final people = <_CircleMember>[..._visibleCircleMembers.take(3)];
    final name = myUsername.isEmpty ? 'You' : myUsername;
    final hasOtherPeople = people.isNotEmpty;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 17, 16, 15),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: .72),
        border: Border.all(color: line),
        borderRadius: BorderRadius.circular(23),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Your trusted people',
            style: GoogleFonts.playfairDisplay(
              color: ink,
              fontSize: 25,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 2),
          const Text(
            'A small Circle. A big difference.',
            style: TextStyle(fontSize: 12.5),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(child: _myCircleProfile()),
              for (final person in people)
                Expanded(child: _trustedPerson(person)),
              ...List.generate(
                3 - people.length,
                (index) => Expanded(child: _emptyTrustedSpot()),
              ),
            ],
          ),
          const SizedBox(height: 15),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: _findPeople,
              icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
              label: Text(
                hasOtherPeople ? 'Add another person' : 'Add your first person',
              ),
              style: FilledButton.styleFrom(
                backgroundColor: sage,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                textStyle: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
          if (!hasOtherPeople) ...[
            const SizedBox(height: 10),
            const Center(
              child: Text(
                'Family. Friends. Neighbors. Anyone you trust.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Color(0xFF667769),
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.05,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _myCircleProfile() {
    final profileStatus =
        sharedStatusNote.trim().isEmpty ? _shortStatusLabel() : sharedStatusNote.trim();
    return InkWell(
      onTap: () => _chooseStatus(status),
      borderRadius: BorderRadius.circular(28),
      child: Column(
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              VillageAvatar(uid: FirebaseAuth.instance.currentUser?.uid, radius: 27),
              Positioned(
                right: -1,
                bottom: -1,
                child: Container(
                  width: 13,
                  height: 13,
                  decoration: BoxDecoration(
                    color: const Color(0xFF5D8E62),
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 2),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            'You',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
          ),
          Text(
            profileStatus,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 10.5, color: sage),
          ),
        ],
      ),
    );
  }

  String _shortStatusLabel() {
    return switch (status) {
      'Available to listen' => 'Available',
      'Quiet today' => 'Quiet today',
      _ => 'Needs support',
    };
  }

  Widget _emptyTrustedSpot() {
    return Semantics(
      button: true,
      label: 'Add a trusted person',
      child: InkWell(
        onTap: _findPeople,
        borderRadius: BorderRadius.circular(28),
        child: const Padding(
          padding: EdgeInsets.symmetric(vertical: 2),
          child: CircleAvatar(
            radius: 24,
            backgroundColor: Color(0xFFFFFAF1),
            child: Icon(
              Icons.add_rounded,
              color: Color(0xFF667769),
              size: 25,
            ),
          ),
        ),
      ),
    );
  }

  Widget _trustedPerson(_CircleMember person) {
    return InkWell(
      onTap: () => _openMemberProfile(person),
      borderRadius: BorderRadius.circular(16),
      child: Column(
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              VillageAvatar(uid: person.uid, radius: 27),
              Positioned(
                right: -1,
                bottom: -1,
                child: Container(
                  width: 13,
                  height: 13,
                  decoration: BoxDecoration(
                    color: person.available
                        ? const Color(0xFF5D8E62)
                        : const Color(0xFFB8B1A7),
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 2),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(person.name.replaceFirst('@', ''),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
          Text(person.status,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 10.5, color: sage)),
        ],
      ),
    );
  }

  Widget _addTrustedPerson() => InkWell(
    onTap: _findPeople,
    borderRadius: BorderRadius.circular(16),
    child: const Column(
      children: [
        CircleAvatar(
          radius: 27,
          backgroundColor: paleSage,
          child: Icon(Icons.add_rounded, color: sage),
        ),
        SizedBox(height: 6),
        Text('Add', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
        Text('someone', style: TextStyle(fontSize: 10.5, color: sage)),
      ],
    ),
  );

  void _openCheckOnSomeone() {
    final members = _visibleCircleMembers;
    if (members.isEmpty) {
      _findPeople();
      return;
    }
    _openCirclePage<void>(
      context: context, scrollBody: true,
      backgroundColor: cream,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 4, 22, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Who would you like to check in on?',
                style: GoogleFonts.playfairDisplay(
                  color: ink, fontSize: 25, fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 5),
              const Text('Choose someone from your Circle.'),
              const SizedBox(height: 12),
              ...members.map(
                (member) => ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: VillageAvatar(uid: member.uid, radius: 20),
                  title: Text(member.name.replaceFirst('@', '')),
                  subtitle: Text(member.status),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    _quickCheckIn(member);
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _recentConnections() {
    final recent = circleMessages.take(3).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle(
          'Recent connection',
          'Your newest private messages and check-ins.',
        ),
        const SizedBox(height: 10),
        if (recent.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(15),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: .58),
              border: Border.all(color: line),
              borderRadius: BorderRadius.circular(17),
            ),
            child: const Text(
              'No private history yet. Tap someone above to connect.',
            ),
          )
        else
          for (final message in recent)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(13),
              decoration: BoxDecoration(
                color: message.isQuickCheckIn
                    ? const Color(0xFFFFF3E4)
                    : Colors.white.withValues(alpha: .62),
                border: Border.all(color: line),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 18,
                    backgroundColor: message.isQuickCheckIn ? blush : paleSage,
                    child: Icon(
                      message.isQuickCheckIn
                          ? Icons.favorite_outline_rounded
                          : Icons.chat_bubble_outline_rounded,
                      color: message.isQuickCheckIn ? gold : sage,
                      size: 18,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          message.memberName,
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                        Text(
                          message.text,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  Text(
                    _shortMessageDate(message.createdAt),
                    style: const TextStyle(fontSize: 10),
                  ),
                ],
              ),
            ),
      ],
    );
  }

  Widget _moreCircleTools() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: .46),
        border: Border.all(color: line),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          initiallyExpanded: false,
          tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 3),
          childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 16),
          leading: const CircleAvatar(
            backgroundColor: paleSage,
            child: Icon(Icons.grid_view_rounded, color: sage),
          ),
          title: const Text(
            'More Circle tools',
            style: TextStyle(fontWeight: FontWeight.w800),
          ),
          subtitle: Text(
            incomingRequests.isEmpty
                ? 'Reach-outs, reminders and activity'
                : '${incomingRequests.length} request${incomingRequests.length == 1 ? '' : 's'} waiting',
          ),
          children: [
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _findPeople,
                icon: const Icon(Icons.person_search_rounded),
                label: const Text('Find People by Username'),
              ),
            ),
            if (incomingRequests.isNotEmpty) ...[
              const SizedBox(height: 18),
              _sectionTitle(
                'Circle requests',
                'Accept only people you trust.',
              ),
              const SizedBox(height: 9),
              for (final person in incomingRequests) ...[
                _requestTile(person),
                const SizedBox(height: 8),
              ],
            ],
            const SizedBox(height: 18),
            _sectionTitle(
              'My Reach-Outs',
              'Requests you shared with your Circle.',
            ),
            const SizedBox(height: 9),
            if (myReachOuts.isEmpty)
              const Align(
                alignment: Alignment.centerLeft,
                child: Text('No active reach-outs.'),
              )
            else
              for (var index = 0;
                  index < myReachOuts.length;
                  index++) ...[
                _reachOutCard(index, myReachOuts[index]),
                const SizedBox(height: 8),
              ],
            const SizedBox(height: 18),
            _sectionTitle(
              'Care reminders',
              'Small follow-ups can mean everything.',
            ),
            const SizedBox(height: 9),
            const Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'No care reminders right now. Follow-ups from real Circle activity will appear here.',
              ),
            ),
            const SizedBox(height: 18),
            _sectionTitle(
              'Circle activity',
              'Only updates people chose to share.',
            ),
            const SizedBox(height: 9),
            const Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'No new Circle activity. Updates will appear when members choose to share them.',
              ),
            ),
            const SizedBox(height: 16),
            _privacyCard(),
          ],
        ),
      ),
    );
  }

  Widget _reachOutCard(int index, _ReachOut reachOut) {
    final date =
        '${reachOut.createdAt.month}/${reachOut.createdAt.day}/${reachOut.createdAt.year}';
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: reachOut.completed
            ? paleSage.withValues(alpha: .72)
            : const Color(0xFFFFF6E8),
        border: Border.all(color: line),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 19,
                backgroundColor: reachOut.completed ? paleSage : blush,
                child: Icon(
                  reachOut.completed
                      ? Icons.check_rounded
                      : Icons.volunteer_activism_outlined,
                  color: sage,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  reachOut.type,
                  style: const TextStyle(
                    color: ink,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 9,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: reachOut.completed ? Colors.white : paleSage,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  reachOut.completed ? 'Complete' : 'Waiting for replies',
                  style: const TextStyle(
                    color: sage,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 9),
          if (reachOut.message.isNotEmpty) ...[
            Text(reachOut.message),
            const SizedBox(height: 7),
          ],
          Text(
            '${reachOut.audience}  •  $date',
            style: const TextStyle(fontSize: 11.5),
          ),
          Row(
            children: [
              TextButton.icon(
                onPressed: () => _deleteReachOut(index),
                style: TextButton.styleFrom(
                  foregroundColor: Colors.red.shade700,
                ),
                icon: const Icon(Icons.delete_outline_rounded, size: 17),
                label: const Text('Delete'),
              ),
              const Spacer(),
              TextButton.icon(
                onPressed: () => _toggleReachOut(index),
                icon: Icon(
                  reachOut.completed
                      ? Icons.refresh_rounded
                      : Icons.check_circle_outline_rounded,
                  size: 17,
                ),
                label: Text(
                  reachOut.completed ? 'Reopen' : 'Mark Complete',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _incomingRequestsCard() {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: .62),
        border: Border.all(color: line),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          tilePadding: const EdgeInsets.symmetric(horizontal: 14),
          childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          leading: const Icon(Icons.person_add_alt_1_rounded, color: sage),
          title: const Text('Circle requests',
              style: TextStyle(fontWeight: FontWeight.w700)),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (incomingRequests.isNotEmpty) ...[
                Text('${incomingRequests.length}',
                    style: const TextStyle(color: sage,
                        fontWeight: FontWeight.w800)),
                const SizedBox(width: 8),
              ],
              const Icon(Icons.expand_more_rounded, color: sage),
            ],
          ),
          children: [
            if (_requestLoadFailed)
              const Text('Could not load requests. Refresh the page to try again.')
            else if (incomingRequests.isEmpty)
              const Text('No pending requests right now.')
            else
              for (final person in incomingRequests) ...[
                _requestTile(person),
                const SizedBox(height: 8),
              ],
          ],
        ),
      ),
    );
  }

  Widget _requestTile(_CircleCandidate person) {
    final responding = _respondingToRequests.contains(person.uid);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF6E8),
        border: Border.all(color: line),
        borderRadius: BorderRadius.circular(17),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            VillageAvatar(uid: person.uid, radius: 20),
            const SizedBox(width: 11),
            Expanded(child: Text(person.username,
                style: const TextStyle(fontWeight: FontWeight.w800))),
          ]),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              FilledButton(
                onPressed: responding ? null : () => _acceptRequest(person),
                style: FilledButton.styleFrom(backgroundColor: sage),
                child: Text(responding ? 'Please wait…' : 'Accept'),
              ),
              OutlinedButton(
                onPressed: responding ? null : () => _declineRequest(person),
                child: const Text('Decline'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _welcomeCard() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: sage,
        borderRadius: BorderRadius.circular(25),
      ),
      child: Row(
        children: [
          const CircleAvatar(
            radius: 27,
            backgroundColor: Color(0xFFFFE8BE),
            child: Icon(Icons.groups_2_rounded, color: sage, size: 29),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Your people. Your pace.',
                  style: GoogleFonts.playfairDisplay(
                    color: Colors.white,
                    fontSize: 24,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 3),
                const Text(
                  'Ask clearly, show up gently, and stay connected.',
                  style: TextStyle(color: Colors.white, fontSize: 13),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionTitle(String title, String subtitle) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: GoogleFonts.playfairDisplay(
            color: ink,
            fontSize: 23,
            fontWeight: FontWeight.w600,
          ),
        ),
        Text(subtitle, style: const TextStyle(fontSize: 12.5)),
      ],
    );
  }

  Widget _memberCard(_CircleMember member, {bool isSelf = false}) {
    return InkWell(
      onTap: isSelf ? null : () => _openMemberProfile(member),
      borderRadius: BorderRadius.circular(18),
      child: Container(
        width: 136,
        padding: const EdgeInsets.fromLTRB(9, 8, 9, 7),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: .58),
          border: Border.all(color: line),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Column(
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                CircleAvatar(
                  radius: 19,
                  backgroundColor: member.color,
                  child: Text(
                    member.initials,
                    style: const TextStyle(
                      color: ink,
                      fontWeight: FontWeight.w800,
                      fontSize: 12,
                    ),
                  ),
                ),
                Positioned(
                  right: -1,
                  bottom: -1,
                  child: Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      color: member.available
                          ? const Color(0xFF5D8E62)
                          : const Color(0xFFB8B1A7),
                      shape: BoxShape.circle,
                      border: Border.all(color: cream, width: 2),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              member.name,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            Text(
              member.status,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 10.5),
            ),
            const Spacer(),
            if (isSelf)
              const Text(
                'Your status',
                style: TextStyle(
                  color: sage,
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                ),
              )
            else
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconButton(
                    tooltip: 'Message ${member.name}',
                    onPressed: () => _messageMember(member),
                    visualDensity: VisualDensity.compact,
                    constraints: const BoxConstraints.tightFor(
                      width: 34,
                      height: 30,
                    ),
                    padding: EdgeInsets.zero,
                    icon: const Icon(
                      Icons.chat_bubble_outline_rounded,
                      color: sage,
                      size: 18,
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    tooltip: 'Quick check-in with ${member.name}',
                    onPressed: () => _quickCheckIn(member),
                    visualDensity: VisualDensity.compact,
                    constraints: const BoxConstraints.tightFor(
                      width: 34,
                      height: 30,
                    ),
                    padding: EdgeInsets.zero,
                    icon: const Icon(
                      Icons.favorite_outline_rounded,
                      color: gold,
                      size: 19,
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _supportCard({
    required IconData icon,
    required String title,
    required String subtitle,
  }) {
    final selected = selectedNeed == title;
    return InkWell(
      onTap: () => setState(() => selectedNeed = title),
      borderRadius: BorderRadius.circular(20),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(
          color: selected ? paleSage : Colors.white.withValues(alpha: .58),
          border: Border.all(
            color: selected ? sage : line,
            width: selected ? 2 : 1,
          ),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: selected ? sage : gold, size: 25),
            const Spacer(),
            Text(
              title,
              style: const TextStyle(
                color: ink,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              subtitle,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 10.5),
            ),
          ],
        ),
      ),
    );
  }

  Widget _reminderTile(int index, String title, String subtitle) {
    final completed = completedReminders.contains(index);
    return InkWell(
      onTap: () {
        setState(() {
          completed ? completedReminders.remove(index) : completedReminders.add(index);
        });
      },
      borderRadius: BorderRadius.circular(17),
      child: Container(
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(
          color: completed ? paleSage : const Color(0xFFFFF6E8),
          border: Border.all(color: line),
          borderRadius: BorderRadius.circular(17),
        ),
        child: Row(
          children: [
            Icon(
              completed
                  ? Icons.check_circle_rounded
                  : Icons.notifications_active_outlined,
              color: completed ? sage : gold,
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      decoration: completed ? TextDecoration.lineThrough : null,
                    ),
                  ),
                  Text(subtitle, style: const TextStyle(fontSize: 11.5)),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Delete reminder',
              onPressed: () => _dismissReminder(index),
              icon: Icon(
                Icons.delete_outline_rounded,
                color: Colors.red.shade700,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _activityTile({
    required int index,
    required String initials,
    required Color color,
    required String name,
    required String update,
    required String time,
  }) {
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: .58),
        border: Border.all(color: line),
        borderRadius: BorderRadius.circular(17),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            backgroundColor: color,
            child: Text(
              initials,
              style: const TextStyle(color: ink, fontWeight: FontWeight.w800),
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name, style: const TextStyle(fontWeight: FontWeight.w800)),
                Text(update),
                const SizedBox(height: 3),
                Text(time, style: const TextStyle(fontSize: 10.5)),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Send support',
            onPressed: () {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('A little support was sent to $name.')),
              );
            },
            icon: const Icon(Icons.favorite_border_rounded, color: sage),
          ),
          IconButton(
            tooltip: 'Delete activity',
            onPressed: () => _dismissActivity(index),
            icon: Icon(
              Icons.delete_outline_rounded,
              color: Colors.red.shade700,
            ),
          ),
        ],
      ),
    );
  }

  Widget _privacyCard() {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: blush.withValues(alpha: .65),
        border: Border.all(color: line),
        borderRadius: BorderRadius.circular(18),
      ),
      child: const Row(
        children: [
          Icon(Icons.shield_outlined, color: sage),
          SizedBox(width: 11),
          Expanded(
            child: Text(
              'Your Circle is private. You approve members and choose what each person can see.',
              style: TextStyle(fontSize: 12.5),
            ),
          ),
        ],
      ),
    );
  }
}

class _OrbitRingPainter extends CustomPainter {
  const _OrbitRingPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2;
    final ring = Paint()
      ..color = const Color(0xFFCDBB9A)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.25;
    canvas.drawCircle(center, radius, ring);
    final dot = Paint()..color = const Color(0xFFD8C7AE);
    final inner = radius * .82;
    for (var i = 0; i < 82; i++) {
      final angle = i * math.pi * 2 / 82;
      canvas.drawCircle(center + Offset(math.cos(angle), math.sin(angle)) * inner, 1.25, dot);
    }

  }

  @override
  bool shouldRepaint(covariant _OrbitRingPainter oldDelegate) => false;
}

class _ReachOut {
  const _ReachOut({
    required this.type,
    required this.message,
    required this.audience,
    required this.createdAt,
    this.completed = false,
  });

  final String type;
  final String message;
  final String audience;
  final DateTime createdAt;
  final bool completed;

  Map<String, Object> toJson() => {
        'type': type,
        'message': message,
        'audience': audience,
        'createdAt': createdAt.toIso8601String(),
        'completed': completed,
      };

  factory _ReachOut.fromJson(Map<String, dynamic> json) {
    return _ReachOut(
      type: json['type'] as String? ?? 'Support request',
      message: json['message'] as String? ?? '',
      audience: json['audience'] as String? ?? 'My whole circle',
      createdAt: DateTime.tryParse(json['createdAt'] as String? ?? '') ??
          DateTime.now(),
      completed: json['completed'] as bool? ?? false,
    );
  }

  _ReachOut copyWith({bool? completed}) {
    return _ReachOut(
      type: type,
      message: message,
      audience: audience,
      createdAt: createdAt,
      completed: completed ?? this.completed,
    );
  }
}

class _CircleCandidate {
  const _CircleCandidate(
    this.name,
    this.username,
    this.initials,
    this.color, [
    this.uid,
  ]);

  final String name;
  final String username;
  final String initials;
  final Color color;
  final String? uid;
}


class _CircleMessage {
  const _CircleMessage({
    required this.memberName,
    required this.text,
    required this.createdAt,
    this.isQuickCheckIn = false,
    this.isMine = true,
  });

  factory _CircleMessage.fromJson(Map<String, dynamic> json) {
    return _CircleMessage(
      memberName: json['memberName'] as String? ?? '',
      text: json['text'] as String? ?? '',
      createdAt:
          DateTime.tryParse(json['createdAt'] as String? ?? '') ??
          DateTime.now(),
      isQuickCheckIn: json['isQuickCheckIn'] as bool? ?? false,
      isMine: json['isMine'] as bool? ?? true,
    );
  }

  final String memberName;
  final String text;
  final DateTime createdAt;
  final bool isQuickCheckIn;
  final bool isMine;

  Map<String, dynamic> toJson() => {
    'memberName': memberName,
    'text': text,
    'createdAt': createdAt.toIso8601String(),
    'isQuickCheckIn': isQuickCheckIn,
    'isMine': isMine,
  };
}

class _CircleMember {
  const _CircleMember(
    this.name,
    this.initials,
    this.color,
    this.status,
    this.available, [
    this.uid,
    this.photoUrl = '',
    this.deleted = false,
  ]);

  final String name;
  final String initials;
  final Color color;
  final String status;
  final bool available;
  final String? uid;
  final String photoUrl;
  final bool deleted;
}


class _CircleMoment {
  const _CircleMoment({
    required this.text,
    required this.author,
    required this.createdAt,
  });

  final String text;
  final String author;
  final DateTime createdAt;

  Map<String, dynamic> toJson() => {
        'text': text,
        'author': author,
        'createdAt': createdAt.toIso8601String(),
      };

  factory _CircleMoment.fromJson(Map<String, dynamic> json) => _CircleMoment(
        text: json['text'] as String? ?? '',
        author: json['author'] as String? ?? 'You',
        createdAt: DateTime.tryParse(json['createdAt'] as String? ?? '') ??
            DateTime.now(),
      );
}
