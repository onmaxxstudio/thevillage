import 'dart:convert';
import 'package:crypto/crypto.dart';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'profile_service.dart';
import 'village_community_catalog.dart';
import 'anonymous_identity_service.dart';

class VillageReply {
  const VillageReply({
    required this.id,
    required this.text,
    required this.author,
    required this.createdAt,
    this.supportTokens = const [],
    this.supportCount = 0,
    this.supportedByMe = false,
    this.authorUid,
  });

  final String id;
  final String text;
  final String author;
  final String? authorUid;
  final DateTime createdAt;
  final List<String> supportTokens;
  final int supportCount;
  final bool supportedByMe;

  Map<String, Object> toJson() => {
        'id': id,
        'text': text,
        'author': author,
        if (authorUid != null) 'authorUid': authorUid!,
        'createdAt': createdAt.toIso8601String(),
        'supportTokens': supportTokens,
        'supportCount': supportCount,
        'supportedByMe': supportedByMe,
      };

  Map<String, Object> toCloudJson() => {
        'id': id,
        'text': text,
        'author': author,
        if (authorUid != null) 'authorUid': authorUid!,
        'createdAt': Timestamp.fromDate(createdAt),
        'supportTokens': supportTokens,
        'supportCount': supportCount,
      };

  factory VillageReply.fromJson(Map<String, dynamic> json) {
    final rawCreatedAt = json['createdAt'];
    final createdAt = switch (rawCreatedAt) {
      Timestamp value => value.toDate(),
      String value => DateTime.tryParse(value) ?? DateTime.now(),
      _ => DateTime.now(),
    };
    return VillageReply(
      id: json['id'] as String? ?? '',
      text: json['text'] as String? ?? '',
      author: json['author'] as String? ?? 'Village neighbor',
      authorUid: json['authorUid'] as String?,
      createdAt: createdAt,
      supportTokens: List<String>.from(json['supportTokens'] as List? ?? const []),
      supportCount: json['supportCount'] as int? ?? 0,
      supportedByMe: json['supportedByMe'] as bool? ?? false,
    );
  }

  VillageReply copyWith({
    int? supportCount,
    bool? supportedByMe,
  }) {
    return VillageReply(
      id: id,
      text: text,
      author: author,
      authorUid: authorUid,
      createdAt: createdAt,
      supportTokens: supportTokens,
      supportCount: supportCount ?? this.supportCount,
      supportedByMe: supportedByMe ?? this.supportedByMe,
    );
  }
}

class VillagePost {
  const VillagePost({
    required this.id,
    required this.question,
    required this.category,
    required this.audience,
    required this.author,
    required this.createdAt,
    required this.needsSupport,
    this.supportIntent = 'Advice',
    this.welcomesPrayer = false,
    this.followUpStatus = 'Open',
    this.resolvedAt,
    this.supportCount = 0,
    this.saved = false,
    this.supportedByMe = false,
    this.replies = const [],
    this.isMine = true,
    this.authorUid,
    this.communityId,
    this.communityName,
  });

  final String id;
  final String question;
  final String category;
  final String audience;
  final String author;
  final String? authorUid;
  final String? communityId;
  final String? communityName;
  final DateTime createdAt;
  final bool needsSupport;
  final String supportIntent;
  final bool welcomesPrayer;
  final String followUpStatus;
  final DateTime? resolvedAt;
  final int supportCount;
  final bool saved;
  final bool supportedByMe;
  final List<VillageReply> replies;
  final bool isMine;

  Map<String, Object> toJson() => {
        'id': id,
        'question': question,
        'category': category,
        'audience': audience,
        'author': author,
        if (authorUid != null) 'authorUid': authorUid!,
        if (communityId != null) 'communityId': communityId!,
        if (communityName != null) 'communityName': communityName!,
        'createdAt': createdAt.toIso8601String(),
        'needsSupport': needsSupport,
        'supportIntent': supportIntent,
        'welcomesPrayer': welcomesPrayer,
        'followUpStatus': followUpStatus,
        if (resolvedAt != null) 'resolvedAt': resolvedAt!.toIso8601String(),
        'supportCount': supportCount,
        'saved': saved,
        'supportedByMe': supportedByMe,
        'replies': replies.map((reply) => reply.toJson()).toList(),
        'isMine': isMine,
      };

  Map<String, Object> toCloudJson() => {
        'question': question,
        'category': category,
        'audience': audience,
        'author': author,
        if (authorUid != null) 'authorUid': authorUid!,
        if (communityId != null) 'communityId': communityId!,
        if (communityName != null) 'communityName': communityName!,
        'createdAt': Timestamp.fromDate(createdAt),
        'needsSupport': needsSupport,
        'supportIntent': supportIntent,
        'welcomesPrayer': welcomesPrayer,
        'followUpStatus': followUpStatus,
        if (resolvedAt != null) 'resolvedAt': Timestamp.fromDate(resolvedAt!),
        'supportCount': supportCount,
        'replies': replies.map((reply) => reply.toCloudJson()).toList(),
      };

  factory VillagePost.fromJson(Map<String, dynamic> json) {
    final rawCreatedAt = json['createdAt'];
    final createdAt = switch (rawCreatedAt) {
      Timestamp value => value.toDate(),
      String value => DateTime.tryParse(value) ?? DateTime.now(),
      _ => DateTime.now(),
    };
    final rawResolvedAt = json['resolvedAt'];
    final resolvedAt = switch (rawResolvedAt) {
      Timestamp value => value.toDate(),
      String value => DateTime.tryParse(value),
      _ => null,
    };
    return VillagePost(
      id: json['id'] as String? ?? '',
      question: json['question'] as String? ?? '',
      category: json['category'] as String? ?? 'Other',
      audience: json['audience'] as String? ?? 'The Village',
      author: json['author'] as String? ?? '@VillageMember',
      authorUid: json['authorUid'] as String?,
      communityId: json['communityId'] as String?,
      communityName: currentCommunityName(json['communityId'] as String?, json['communityName'] as String?),
      createdAt: createdAt,
      needsSupport: json['needsSupport'] as bool? ?? false,
      supportIntent: json['supportIntent'] as String? ?? 'Advice',
      welcomesPrayer: json['welcomesPrayer'] as bool? ?? false,
      followUpStatus: json['followUpStatus'] as String? ?? 'Open',
      resolvedAt: resolvedAt,
      supportCount: json['supportCount'] as int? ?? 0,
      saved: json['saved'] as bool? ?? false,
      supportedByMe: json['supportedByMe'] as bool? ?? false,
      replies: (json['replies'] as List<dynamic>? ?? const [])
          .map((item) {
            if (item is String) {
              return VillageReply(
                id: 'legacy-${item.hashCode}',
                text: item,
                author: 'Village neighbor',
                createdAt: DateTime.now(),
              );
            }
            if (item is Map<String, dynamic>) {
              return VillageReply.fromJson(item);
            }
            if (item is Map) {
              return VillageReply.fromJson(
                item.map((key, value) => MapEntry(key.toString(), value)),
              );
            }
            return null;
          })
          .whereType<VillageReply>()
          .toList(),
      isMine: json['isMine'] as bool? ?? true,
    );
  }

  VillagePost copyWith({
    String? question,
    String? category,
    String? supportIntent,
    bool? welcomesPrayer,
    int? supportCount,
    bool? saved,
    bool? supportedByMe,
    List<VillageReply>? replies,
    bool? isMine,
    bool? needsSupport,
    String? followUpStatus,
    DateTime? resolvedAt,
  }) {
    return VillagePost(
      id: id,
      question: question ?? this.question,
      category: category ?? this.category,
      audience: audience,
      author: author,
      authorUid: authorUid,
      communityId: communityId,
      communityName: communityName,
      createdAt: createdAt,
      needsSupport: needsSupport ?? this.needsSupport,
      supportIntent: supportIntent ?? this.supportIntent,
      welcomesPrayer: welcomesPrayer ?? this.welcomesPrayer,
      followUpStatus: followUpStatus ?? this.followUpStatus,
      resolvedAt: resolvedAt ?? this.resolvedAt,
      supportCount: supportCount ?? this.supportCount,
      saved: saved ?? this.saved,
      supportedByMe: supportedByMe ?? this.supportedByMe,
      replies: replies ?? this.replies,
      isMine: isMine ?? this.isMine,
    );
  }
}

/// Fetch the two required inputs concurrently and only expose filtered posts.
Future<List<VillagePost>> loadVisibleVillagePosts({
  required Future<List<VillagePost>> Function() readPosts,
  required Future<Set<String>> Function() readBlockedIds,
}) async {
  final results = await Future.wait<Object>([readPosts(), readBlockedIds()]);
  final posts = results[0] as List<VillagePost>;
  final blockedIds = results[1] as Set<String>;
  return posts
      .where((post) => !blockedIds.contains(post.authorUid))
      .map((post) => post.copyWith(
            replies: post.replies
                .where((reply) => !blockedIds.contains(reply.authorUid))
                .toList(),
          ))
      .toList();
}

/// Membership only affects ranking/filtering of posts currently visible.
/// Do not enumerate the entire community directory or query memberships for
/// blocked conversations. The caller must supply already safety-filtered posts.
Future<Set<String>> loadFeedMemberships({
  required Iterable<VillagePost> visiblePosts,
  required Future<Set<String>> Function(Set<String>) readMemberships,
}) async {
  final ids = visiblePosts
      .map((post) => post.communityId)
      .whereType<String>()
      .where((id) => id.trim().isNotEmpty)
      .toSet();
  if (ids.isEmpty) return <String>{};
  // The membership service may return its broader local fallback when offline;
  // restrict it to the same feed scope in either case.
  return (await readMemberships(ids)).intersection(ids);
}

class VillagePostService {
  static const _postsCollection = 'village_posts';
  static const _ownersCollection = 'village_post_owners';

  final SharedPreferencesAsync _preferences = SharedPreferencesAsync();
  bool lastLoadUsedCloud = false;

  String get _storageKey {
    final uid = FirebaseAuth.instance.currentUser?.uid ?? 'signed_out';
    return 'ask_the_village_posts_$uid';
  }

  bool get _cloudReady =>
      Firebase.apps.isNotEmpty && FirebaseAuth.instance.currentUser != null;

  CollectionReference<Map<String, dynamic>> get _posts =>
      FirebaseFirestore.instance.collection(_postsCollection);

  CollectionReference<Map<String, dynamic>> get _owners =>
      FirebaseFirestore.instance.collection(_ownersCollection);

  Future<List<VillagePost>> load() async {
    if (_cloudReady) {
      try {
        final user = FirebaseAuth.instance.currentUser!;
        final results = await Future.wait([
          _posts.orderBy('createdAt', descending: true).limit(100).get(),
          _owners.where('uid', isEqualTo: user.uid).get(),
          _loadLocal(),
          FirebaseFirestore.instance.collection('users').doc(user.uid)
              .collection('village_support').get(),
        ]);
        final postSnapshot =
            results[0] as QuerySnapshot<Map<String, dynamic>>;
        final ownerSnapshot =
            results[1] as QuerySnapshot<Map<String, dynamic>>;
        final localPosts = results[2] as List<VillagePost>;
        final supportedIds = (results[3] as QuerySnapshot<Map<String, dynamic>>)
            .docs.map((doc) => doc.id).toSet();
        final ownedIds = ownerSnapshot.docs.map((doc) => doc.id).toSet();
        final localById = {
          for (final post in localPosts) post.id: post,
        };
        final cloudPosts = postSnapshot.docs.map((doc) {
          final local = localById[doc.id];
          final cloudData = doc.data();
          return VillagePost.fromJson({
            ...cloudData,
            'id': doc.id,
            'replies': [for (final raw in (cloudData['replies'] as List? ?? const []))
              {...Map<String, dynamic>.from(raw as Map),
                'supportedByMe': (raw['supportTokens'] as List? ?? const []).contains(_replyToken(doc.id, raw['id'] as String))}],
            'isMine': ownedIds.contains(doc.id),
            'saved': local?.saved ?? false,
            'supportedByMe': supportedIds.contains(doc.id),
            if (!cloudData.containsKey('communityId') &&
                local?.communityId != null)
              'communityId': local!.communityId,
            if (!cloudData.containsKey('communityName') &&
                local?.communityName != null)
              'communityName': local!.communityName,
          });
        }).toList();
        lastLoadUsedCloud = true;
        await _saveLocal(cloudPosts);
        return cloudPosts;
      } on FirebaseException {
        // Keep the app usable while Firestore is being enabled or configured.
      }
    }
    lastLoadUsedCloud = false;
    return _loadLocal();
  }

  Future<List<VillagePost>> _loadLocal() async {
    final stored = await _preferences.getStringList(_storageKey) ?? const [];
    final posts = <VillagePost>[];
    for (final item in stored) {
      try {
        final post =
            VillagePost.fromJson(jsonDecode(item) as Map<String, dynamic>);
        if (!post.id.startsWith('sample-')) posts.add(post);
      } on Object {
        // Ignore one damaged local post without losing the others.
      }
    }
    posts.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return posts;
  }

  Future<VillagePost> publish({
    required String question,
    required String category,
    required String audience,
    required bool anonymous,
    required bool needsSupport,
    required String supportIntent,
    required bool welcomesPrayer,
    String? communityId,
    String? communityName,
  }) async {
    final trimmedQuestion = question.trim();
    if (trimmedQuestion.length < 10 || trimmedQuestion.length > 1500) {
      throw const PostValidationException(
        'Write between 10 and 1,500 characters.',
      );
    }
    if (audience != 'My Circle' && !_cloudReady) {
      throw const PostValidationException('Sign in and connect to the internet before posting. Your text is still here.');
    }
    await _enforceRateLimit('post', const Duration(seconds: 20));
    final now = DateTime.now();
    final username =
        await ProfileService.currentUsername() ?? 'VillageMember';
    final resolvedAuthor =
        anonymous ? await AnonymousIdentityService.currentName() : '@$username';
    if (_cloudReady && audience != 'My Circle') {
      try {
        final user = FirebaseAuth.instance.currentUser!;
        final postReference = _posts.doc();
        final post = VillagePost(
          id: postReference.id,
          question: trimmedQuestion,
          category: category,
          audience: audience,
          author: resolvedAuthor,
          authorUid: anonymous ? null : user.uid,
          communityId: communityId,
          communityName: communityName,
          createdAt: now,
          needsSupport: needsSupport,
          supportIntent: supportIntent,
          welcomesPrayer: welcomesPrayer,
        );
        Future<void> commit(Map<String, Object> postData) async {
          final batch = FirebaseFirestore.instance.batch();
          batch.set(postReference, postData);
          batch.set(_owners.doc(post.id), {
            'uid': user.uid,
            'createdAt': FieldValue.serverTimestamp(),
          });
          await batch.commit();
        }

        // A community post must retain its community association.
        await commit(post.toCloudJson());
        final local = await _loadLocal();
        await _saveLocal([post, ...local]);
        await _recordAction('post', now);
        return post;
      } on FirebaseException {
        throw const PostValidationException('Your post could not be shared. Your text is still here. Please try again.');
      }
    }

    final local = await _loadLocal();
    final post = VillagePost(
      id: now.microsecondsSinceEpoch.toString(),
      question: trimmedQuestion,
      category: category,
      audience: audience,
      author: resolvedAuthor,
      authorUid:
          anonymous ? null : FirebaseAuth.instance.currentUser?.uid,
      communityId: communityId,
      communityName: communityName,
      createdAt: now,
      needsSupport: needsSupport,
      supportIntent: supportIntent,
      welcomesPrayer: welcomesPrayer,
    );
    await _saveLocal([post, ...local]);
    await _recordAction('post', now);
    return post;
  }

  Future<VillagePost> support(VillagePost post) async {
    if (!_cloudReady || post.audience == 'My Circle') {
      throw const PostValidationException('Connect to the Village to support this post.');
    }
    final uid = FirebaseAuth.instance.currentUser!.uid;
    final vote = FirebaseFirestore.instance.collection('users').doc(uid)
        .collection('village_support').doc(post.id);
    int count;
    try {
    count = await FirebaseFirestore.instance.runTransaction<int>((tx) async {
      final current = await tx.get(_posts.doc(post.id));
      final existingVote = await tx.get(vote);
      if (!current.exists) {
        throw const PostValidationException('This post is no longer available.');
      }
      final currentCount = (current.data()?['supportCount'] as num?)?.toInt() ?? 0;
      if (existingVote.exists) return currentCount;
      tx.set(vote, {'createdAt': FieldValue.serverTimestamp()});
      tx.update(_posts.doc(post.id), {'supportCount': currentCount + 1});
      return currentCount + 1;
    });
    } on FirebaseException catch (error) {
      if (error.code != 'permission-denied' && error.code != 'aborted') rethrow;
      // Another device may have committed this profile's receipt first.
      final receipt = await vote.get(const GetOptions(source: Source.server));
      if (!receipt.exists) rethrow;
      final current = await _posts.doc(post.id).get(
        const GetOptions(source: Source.server));
      if (!current.exists) rethrow;
      count = (current.data()?['supportCount'] as num?)?.toInt() ?? 0;
    }
    final updated = post.copyWith(supportCount: count, supportedByMe: true);
    final local = await _loadLocal();
    await _saveLocal([
      for (final item in local) if (item.id == post.id) updated else item,
    ]);
    return updated;
  }

  // Scope the opaque voter token to this comment so anonymous activity cannot
  // be linked across comments through a shared account identifier.
  String _replyToken(String postId, String replyId) => sha256.convert(utf8.encode(
      '$postId/$replyId/${FirebaseAuth.instance.currentUser!.uid}')).toString();

  Future<VillageReply> supportReply(String postId, String replyId) async {
    if (!_cloudReady) {
      throw const PostValidationException('Connect to the Village to support this reply.');
    }
    final token = _replyToken(postId, replyId);
    try {
      return await FirebaseFirestore.instance.runTransaction<VillageReply>((tx) async {
      final snapshot = await tx.get(_posts.doc(postId));
      final replies = [for (final raw in (snapshot.data()?['replies'] as List? ?? const []))
        Map<String, dynamic>.from(raw as Map)];
      final index = replies.indexWhere((reply) => reply['id'] == replyId);
      if (index < 0) throw const PostValidationException('This reply is no longer available.');
      final reply = replies[index];
      final tokens = List<String>.from(reply['supportTokens'] as List? ?? const []);
      if (!tokens.contains(token)) {
        tokens.add(token);
        reply['supportTokens'] = tokens;
        reply['supportCount'] = ((reply['supportCount'] as num?)?.toInt() ?? 0) + 1;
        final receipt = FirebaseFirestore.instance
            .collection('users').doc(FirebaseAuth.instance.currentUser!.uid)
            .collection('reply_support_tokens').doc('${postId}_$replyId');
        final existingReceipt = await tx.get(receipt);
        if (existingReceipt.exists) {
          throw const PostValidationException('Support could not be synchronized.');
        }
        tx.set(receipt, {'postId': postId, 'replyId': replyId, 'token': token});
        tx.update(_posts.doc(postId), {
          'replies': replies,
          'replyMutationIndex': index,
        });
      }
      return VillageReply.fromJson({...reply, 'supportedByMe': true});
      });
    } on Object {
      // A concurrent device may have committed the same support first.
      // Confirm the server state before treating a rejected write as success.
      try {
        final latest = await _posts.doc(postId).get(const GetOptions(source: Source.server));
        final replies = latest.data()?['replies'] as List? ?? const [];
        for (final raw in replies) {
          final reply = Map<String, dynamic>.from(raw as Map);
          if (reply['id'] == replyId && (reply['supportTokens'] as List? ?? const []).contains(token)) {
            return VillageReply.fromJson({...reply, 'supportedByMe': true});
          }
        }
      } on Object {
        // Preserve the original failure if verification is unavailable.
      }
      rethrow;
    }
  }

  Future<void> guardReply() async {
    await _enforceRateLimit('reply', const Duration(seconds: 8));
  }

  Future<void> recordReply() => _recordAction('reply', DateTime.now());

  String _rateKey(String action) {
    final uid = FirebaseAuth.instance.currentUser?.uid ?? 'signed_out';
    return 'village_last_${action}_at_$uid';
  }

  Future<void> _enforceRateLimit(String action, Duration minimumGap) async {
    final raw = await _preferences.getString(_rateKey(action));
    final last = raw == null ? null : DateTime.tryParse(raw);
    if (last != null && DateTime.now().difference(last) < minimumGap) {
      throw PostValidationException(
        action == 'post'
            ? 'Please wait a few seconds before posting again.'
            : 'Please wait a few seconds before replying again.',
      );
    }
  }

  Future<void> _recordAction(String action, DateTime time) {
    return _preferences.setString(
      _rateKey(action),
      time.toIso8601String(),
    );
  }

  Future<void> save(List<VillagePost> posts) async {
    await _saveLocal(posts);
    if (!_cloudReady || !lastLoadUsedCloud) return;

    for (final post in posts) {
      if (post.id.startsWith('sample-') || post.audience == 'My Circle') continue;
      // Append new replies against current server data; stale feed copies must
      // never overwrite another member's reply or its support receipts.
      await FirebaseFirestore.instance.runTransaction<void>((tx) async {
        final snapshot = await tx.get(_posts.doc(post.id));
        if (!snapshot.exists) return;
        final replies = List<dynamic>.from(snapshot.data()?['replies'] as List? ?? const []);
        final ids = replies.map((reply) => reply['id']).toSet();
        final additions = post.replies.where((reply) => !ids.contains(reply.id)).toList();
        if (additions.isEmpty) return;
        replies.addAll(additions.map((reply) => reply.toCloudJson()));
        tx.update(_posts.doc(post.id), {'replies': replies});
      });
    }
  }

  Future<void> notifyPostOwner({
    required VillagePost post,
    required String type,
  }) async {
    final actor = FirebaseAuth.instance.currentUser;
    final recipientUid = post.authorUid;
    if (!_cloudReady ||
        actor == null ||
        recipientUid == null ||
        recipientUid == actor.uid ||
        post.id.startsWith('sample-')) {
      return;
    }

    final notificationId = type == 'post_support'
        ? '${post.id}_${actor.uid}_support'
        : '${post.id}_${actor.uid}_${DateTime.now().microsecondsSinceEpoch}';
    final username =
        await ProfileService.currentUsername() ?? 'A Village member';
    await FirebaseFirestore.instance
        .collection('notifications')
        .doc(recipientUid)
        .collection('items')
        .doc(notificationId)
        .set({
      'recipientUid': recipientUid,
      'actorUid': actor.uid,
      'type': type,
      'title': type == 'post_support'
          ? 'Someone supported your question'
          : 'New reply to your question',
      'message': type == 'post_support'
          ? '@$username supported your Village question.'
          : '@$username replied to your Village question.',
      'destinationIndex': 3,
      'postId': post.id,
      'isRead': false,
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> delete(VillagePost post) async {
    final local = await _loadLocal();
    await _saveLocal(local.where((item) => item.id != post.id).toList());
    if (!_cloudReady ||
        post.id.startsWith('sample-') ||
        post.audience == 'My Circle') {
      return;
    }
    try {
      final batch = FirebaseFirestore.instance.batch();
      batch.delete(_posts.doc(post.id));
      batch.delete(_owners.doc(post.id));
      await batch.commit();
    } on FirebaseException {
      // Firestore rules will reject deleting a post the user does not own.
      rethrow;
    }
  }

  Future<VillagePost> edit(
    VillagePost post, {
    required String question,
    required String category,
    required String supportIntent,
  }) async {
    final trimmed = question.trim();
    if (trimmed.length < 10 || trimmed.length > 1500) {
      throw const PostValidationException(
        'Write between 10 and 1,500 characters.',
      );
    }
    final updated = post.copyWith(
      question: trimmed,
      category: category,
      supportIntent: supportIntent,
    );
    final local = await _loadLocal();
    await _saveLocal([
      for (final item in local) if (item.id == post.id) updated else item,
    ]);
    if (_cloudReady && !post.id.startsWith('sample-')) {
      await _posts.doc(post.id).update({
        'question': trimmed,
        'category': category,
        'supportIntent': supportIntent,
      });
    }
    return updated;
  }

  Future<void> updateFollowUp(
    VillagePost post, {
    required String status,
  }) async {
    final resolved = status == 'Resolved';
    final updated = post.copyWith(
      followUpStatus: status,
      needsSupport: resolved ? false : post.needsSupport,
      resolvedAt: resolved ? DateTime.now() : post.resolvedAt,
    );
    final local = await _loadLocal();
    await _saveLocal([
      for (final item in local) if (item.id == post.id) updated else item,
    ]);
    if (!_cloudReady || post.audience == 'My Circle') return;
    await _posts.doc(post.id).update({
      'followUpStatus': status,
      'needsSupport': updated.needsSupport,
      if (resolved) 'resolvedAt': Timestamp.fromDate(updated.resolvedAt!),
    });
  }

  Future<void> _saveLocal(List<VillagePost> posts) {
    return _preferences.setStringList(
      _storageKey,
      posts.map((post) => jsonEncode(post.toJson())).toList(),
    );
  }
}

class PostValidationException implements Exception {
  const PostValidationException(this.message);
  final String message;
}
