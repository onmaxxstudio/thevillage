import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'profile_service.dart';

class CirclePerson {
  const CirclePerson({
    required this.uid,
    required this.username,
    this.photoUrl = '',
    this.status = '',
    this.deleted = false,
  });

  final String uid;
  final String username;
  final String photoUrl;
  final String status;
  final bool deleted;
  String get displayName => deleted ? 'Deleted Member' : '@$username';

  factory CirclePerson.fromJson(Map<String, dynamic> json) {
    final deleted = json['deleted'] == true;
    return CirclePerson(
      uid: json['uid'] as String? ?? '',
      username: deleted ? 'DeletedMember' : (json['username'] as String? ?? 'Village member'),
      photoUrl: deleted ? '' : (json['photoUrl'] as String? ?? ''),
      status: deleted ? 'Account deleted — history only' : (json['status'] as String? ?? ''),
      deleted: deleted,
    );
  }
}

/// Circle membership documents already contain usable names and deletion flags.
/// Emit them before optional directory lookups; deleted members are never
/// resolved back to an identity. A second snapshot is emitted only if a name
/// actually changes.
Stream<List<CirclePerson>> resolveCircleMemberNames(
  List<CirclePerson> people, {
  required Future<String?> Function(String uid) lookupUsername,
}) async* {
  yield people;
  final resolved = await Future.wait(people.map((person) async {
    if (person.deleted) return person;
    String? latest;
    try {
      latest = await lookupUsername(person.uid)
          .timeout(const Duration(seconds: 3));
    } on Object {
      // An unavailable public directory must not hide existing members.
    }
    if (latest == null || latest == person.username) return person;
    return CirclePerson(
      uid: person.uid,
      username: latest,
      photoUrl: person.photoUrl,
      status: person.status,
      deleted: person.deleted,
    );
  }));
  if (resolved.asMap().entries.any((entry) =>
      !identical(entry.value, people[entry.key]))) {
    yield resolved;
  }
}

class CircleRequest {
  const CircleRequest({
    required this.sender,
    required this.createdAt,
  });

  final CirclePerson sender;
  final DateTime createdAt;

  factory CircleRequest.fromDocument(
    QueryDocumentSnapshot<Map<String, dynamic>> document,
  ) {
    final data = document.data();
    final rawCreatedAt = data['createdAt'];
    return CircleRequest(
      sender: CirclePerson.fromJson({
        ...data,
        'uid': data['senderUid'] ?? document.id,
      }),
      createdAt:
          rawCreatedAt is Timestamp ? rawCreatedAt.toDate() : DateTime.now(),
    );
  }
}

class CircleMessage {
  const CircleMessage({
    required this.id,
    required this.senderUid,
    required this.text,
    required this.createdAt,
    this.recipientUid = '',
    this.readAt,
  });

  final String id;
  final String senderUid;
  final String text;
  final DateTime createdAt;
  final String recipientUid;
  final DateTime? readAt;

  factory CircleMessage.fromDocument(
    QueryDocumentSnapshot<Map<String, dynamic>> document,
  ) {
    final data = document.data();
    final rawCreatedAt = data['createdAt'];
    return CircleMessage(
      id: document.id,
      recipientUid: data['recipientUid'] as String? ?? '',
      readAt: data['readAt'] is Timestamp ? (data['readAt'] as Timestamp).toDate() : null,
      senderUid: data['senderUid'] as String? ?? '',
      text: data['text'] as String? ?? '',
      createdAt:
          rawCreatedAt is Timestamp ? rawCreatedAt.toDate() : DateTime.now(),
    );
  }
}

class CircleService {
  static const _needMarker = '[circle-need]';

  final Map<String, Stream<DocumentSnapshot<Map<String, dynamic>>>> _profileStreams = {};
  final Map<String, Stream<DocumentSnapshot<Map<String, dynamic>>>> _heartStreams = {};
  Stream<QuerySnapshot<Map<String, dynamic>>>? _activityStream;

  static ({String text, String? need}) readWrittenStatus(String raw) {
    if (!raw.startsWith(_needMarker)) return (text: raw, need: null);
    final separator = raw.indexOf('\n', _needMarker.length);
    if (separator < 0) return (text: raw, need: null);
    return (text: raw.substring(separator + 1),
      need: raw.substring(_needMarker.length, separator));
  }

  FirebaseAuth get _auth => FirebaseAuth.instance;
  FirebaseFirestore get _firestore => FirebaseFirestore.instance;

  User get _user {
    final user = _auth.currentUser;
    if (user == null) throw StateError('You must be signed in.');
    return user;
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> activity() => _activityStream ??= _firestore
      .collection('circles').doc(_user.uid).collection('activity')
      .orderBy('createdAt', descending: true).limit(100).snapshots();

  Stream<DocumentSnapshot<Map<String, dynamic>>> supportProfile(String uid) =>
      _profileStreams.putIfAbsent(uid, () => _firestore.collection('circles')
          .doc(uid).collection('settings').doc('profile')
          .snapshots(includeMetadataChanges: true));

  Future<DocumentSnapshot<Map<String, dynamic>>> fetchSupportProfile(String uid) =>
      _firestore.collection('circles').doc(uid).collection('settings')
          .doc('profile').get();

  Future<void> saveSupportProfile({required String style,
      required String availability, required bool muteRequests}) => _firestore
      .collection('circles').doc(_user.uid).collection('settings')
      .doc('profile').set({'supportStyle': style,
        'availability': availability, 'muteRequests': muteRequests}, SetOptions(merge: true));

  Future<void> saveWrittenStatus(String text, bool justToday, {String? need}) async {
    final savedText = need == null || need.isEmpty
        ? text : '$_needMarker$need\n$text';
    if (savedText.length > 280) {
      throw const CircleException('Shorten your status to include what you need.');
    }
    await _firestore.collection('circles').doc(_user.uid).collection('settings')
        .doc('profile').set({
      'statusText': savedText,
      'statusExpiresAt': justToday
          ? Timestamp.fromDate(DateTime.now().add(const Duration(days: 1)))
          : null,
      'statusUpdatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  String statusPostId(String authorUid, DateTime postedAt) =>
      'status_${authorUid}_${postedAt.microsecondsSinceEpoch}';

  String activityPostId(String authorUid, DateTime postedAt) =>
      'activity_${authorUid}_${postedAt.microsecondsSinceEpoch}';

  DocumentReference<Map<String, dynamic>> _postRef(String authorUid, String postId) =>
      _firestore.collection('circles').doc(authorUid)
          .collection('post_interactions').doc(postId);

  Stream<DocumentSnapshot<Map<String, dynamic>>> myHeart(String authorUid, String postId) =>
      _heartStreams.putIfAbsent('$authorUid/$postId/${_user.uid}', () =>
        _postRef(authorUid, postId).collection('hearts').doc(_user.uid).snapshots());

  Future<void> toggleHeart(String authorUid, String postId) async {
    final ref = _postRef(authorUid, postId).collection('hearts').doc(_user.uid);
    final current = await ref.get();
    if (current.exists) {
      await ref.delete();
    } else {
      await ref.set({'createdAt': FieldValue.serverTimestamp()});
    }
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> postComments(String authorUid, String postId) =>
      _postRef(authorUid, postId).collection('comments')
          .orderBy('createdAt').limit(100).snapshots();

  Future<void> commentOnPost(String authorUid, String postId, String text) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty || trimmed.length > 500) return;
    final username = await ProfileService.currentUsername() ?? 'Circle member';
    await _postRef(authorUid, postId).collection('comments').add({
      'authorUid': _user.uid,
      'authorName': username,
      'text': trimmed,
      'createdAt': FieldValue.serverTimestamp(),
    });
  }


  Future<void> shareActivity({required String kind, required String text,
      required List<String> recipientUids, String groupId = ''}) async {
    final recipients = {...recipientUids, _user.uid};
    if (recipients.length > 100) {
      throw const CircleException('Choose fewer than 100 people.');
    }
    final username = await ProfileService.currentUsername() ?? 'Circle member';
    final batch = _firestore.batch();
    for (final uid in recipients) {
      batch.set(_firestore.collection('circles').doc(uid)
          .collection('activity').doc(), {
        'authorUid': _user.uid, 'authorName': username, 'kind': kind,
        'text': text, 'groupId': groupId,
        'createdAt': FieldValue.serverTimestamp(),
      });
    }
    await batch.commit();
  }

  String conversationId(String otherUid) {
    final ids = [_user.uid, otherUid]..sort();
    return ids.join('_');
  }

  Future<CirclePerson?> findPerson(String username) async {
    final result = await ProfileService.findUsername(username);
    if (result == null) return null;
    return CirclePerson(
      uid: result.uid,
      username: result.username,
    );
  }

  Future<List<CirclePerson>> searchPeople(String username) async {
    final matches = await ProfileService.searchUsernames(username);
    return matches.map((person) => CirclePerson(
      uid: person.uid, username: person.username,
    )).toList();
  }

  Future<void> sendRequest(CirclePerson recipient) async {
    final user = _user;
    if (recipient.uid == user.uid) {
      throw const CircleException('That is your own username.');
    }

    final myUsername =
        await ProfileService.currentUsername() ?? 'Village member';
    const visiblePhoto = '';
    final requestReference = _firestore
        .collection('circle_requests')
        .doc(recipient.uid)
        .collection('incoming')
        .doc(user.uid);
    final existingMember = await _firestore
        .collection('circles')
        .doc(user.uid)
        .collection('members')
        .doc(recipient.uid)
        .get();
    if (existingMember.exists) {
      throw const CircleException('This person is already in your Circle.');
    }

    await requestReference.set({
      'senderUid': user.uid,
      'recipientUid': recipient.uid,
      'username': myUsername,
      'photoUrl': visiblePhoto,
      'createdAt': FieldValue.serverTimestamp(),
    });

    await _createNotification(
      recipientUid: recipient.uid,
      type: 'circle_request',
      title: 'New Circle request',
      message: '@$myUsername would like to join your trusted circle.',
      destinationIndex: 1,
    );
  }

  Stream<List<CircleRequest>> incomingRequests() {
    return _firestore
        .collection('circle_requests')
        .doc(_user.uid)
        .collection('incoming')
        .orderBy('createdAt', descending: true)
        .snapshots()
        .asyncMap((snapshot) async {
          final requests = snapshot.docs.map(CircleRequest.fromDocument).toList();
          return Future.wait(requests.map((request) async {
            final latest = await ProfileService.publicUsername(
              request.sender.uid,
            );
            if (latest == null) return request;
            return CircleRequest(
              sender: CirclePerson(
                uid: request.sender.uid,
                username: latest,
                photoUrl: request.sender.photoUrl,
                status: request.sender.status,
              ),
              createdAt: request.createdAt,
            );
          }));
        });
  }

  Stream<List<CirclePerson>> members() {
    return _firestore
        .collection('circles')
        .doc(_user.uid)
        .collection('members')
        .orderBy('usernameLower')
        .snapshots()
        .asyncExpand((snapshot) {
          final people = snapshot.docs
              .map((document) => CirclePerson.fromJson({
                  ...document.data(),
                  'uid': document.id,
                }))
              .toList();
          return resolveCircleMemberNames(
            people,
            lookupUsername: ProfileService.publicUsername,
          );
        });
  }

  Future<void> acceptRequest(CircleRequest request) async {
    final user = _user;
    final myUsername =
        await ProfileService.currentUsername() ?? 'Village member';
    const visiblePhoto = '';
    final incomingReference = _firestore
        .collection('circle_requests')
        .doc(user.uid)
        .collection('incoming')
        .doc(request.sender.uid);
    final myMemberReference = _firestore
        .collection('circles')
        .doc(user.uid)
        .collection('members')
        .doc(request.sender.uid);
    final theirMemberReference = _firestore
        .collection('circles')
        .doc(request.sender.uid)
        .collection('members')
        .doc(user.uid);
    final conversationReference = _firestore
        .collection('conversations')
        .doc(conversationId(request.sender.uid));

    final batch = _firestore.batch();
    batch.set(myMemberReference, {
      'uid': request.sender.uid,
      'username': request.sender.username,
      'usernameLower': request.sender.username.toLowerCase(),
      'photoUrl': request.sender.photoUrl,
      'status': '',
      'connectedAt': FieldValue.serverTimestamp(),
    });
    batch.set(theirMemberReference, {
      'uid': user.uid,
      'username': myUsername,
      'usernameLower': myUsername.toLowerCase(),
      'photoUrl': visiblePhoto,
      'status': '',
      'connectedAt': FieldValue.serverTimestamp(),
    });
    batch.set(conversationReference, {
      'members': [user.uid, request.sender.uid]..sort(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
    batch.delete(incomingReference);
    await batch.commit();

    await _createNotification(
      recipientUid: request.sender.uid,
      type: 'circle_accepted',
      title: 'Circle request accepted',
      message: '@$myUsername is now in your Circle.',
      destinationIndex: 1,
    );
  }

  Future<void> declineRequest(CircleRequest request) {
    return _firestore
        .collection('circle_requests')
        .doc(_user.uid)
        .collection('incoming')
        .doc(request.sender.uid)
        .delete();
  }

  Future<void> removeMember(String memberUid) async {
    final user = _user;
    final batch = _firestore.batch();
    batch.delete(_firestore
        .collection('circles')
        .doc(user.uid)
        .collection('members')
        .doc(memberUid));
    batch.delete(_firestore
        .collection('circles')
        .doc(memberUid)
        .collection('members')
        .doc(user.uid));
    await batch.commit();
  }

  Stream<List<CircleMessage>> messages(String otherUid) {
    return _firestore
        .collection('conversations')
        .doc(conversationId(otherUid))
        .collection('messages')
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((snapshot) =>
            snapshot.docs.map(CircleMessage.fromDocument).toList());
  }

  Stream<int> unreadMessageCount(String otherUid) {
    final uid = _user.uid;
    return _firestore.collection('conversations').doc(conversationId(otherUid))
        .collection('messages').where('recipientUid', isEqualTo: uid)
        .where('readAt', isNull: true).snapshots()
        .map((snapshot) => snapshot.docs.length);
  }

  Future<void> sendMessage({
    required CirclePerson recipient,
    required String text,
  }) async {
    if (recipient.deleted) {
      throw const CircleException('This account was deleted. Conversation history is read-only.');
    }
    final message = text.trim();
    if (message.isEmpty || message.length > 1000) {
      throw const CircleException('Write a message under 1,000 characters.');
    }

    final user = _user;
    final conversationReference =
        _firestore.collection('conversations').doc(conversationId(recipient.uid));
    final messageReference = conversationReference.collection('messages').doc();
    final batch = _firestore.batch();
    batch.set(
      conversationReference,
      {
        'members': [user.uid, recipient.uid]..sort(),
        'updatedAt': FieldValue.serverTimestamp(),
      },
      SetOptions(merge: true),
    );
    batch.set(messageReference, {
      'senderUid': user.uid,
      'recipientUid': recipient.uid,
      'text': message,
      'createdAt': FieldValue.serverTimestamp(),
      'readAt': null,
    });
    await batch.commit();

    // Notification delivery is secondary: a saved message must not be retried
    // merely because the recipient's notification could not be written.
    try {
    final username =
        await ProfileService.currentUsername() ?? 'A Circle member';
    await _createNotification(
      recipientUid: recipient.uid,
      type: 'message',
      title: 'New private message',
      message: '@$username sent you a message.',
      destinationIndex: 1,
    );
    } on Object {
      // The message batch has already committed successfully.
    }
  }

  // Only acknowledge messages present in the open chat's snapshot. A delayed
  // query of all unread messages can acknowledge a new message after the
  // sheet has already closed, hiding its unread indicator.
  Future<void> markDisplayedMessagesRead(
      String otherUid, Iterable<CircleMessage> displayed) async {
    final uid = _user.uid;
    final ids = displayed
        .where((message) => message.recipientUid == uid && message.readAt == null)
        .map((message) => message.id).toSet().toList();
    final messages = _firestore.collection('conversations')
        .doc(conversationId(otherUid)).collection('messages');
    for (var start = 0; start < ids.length; start += 100) {
      final batch = _firestore.batch();
      for (final id in ids.skip(start).take(100)) {
        batch.update(messages.doc(id), {'readAt': FieldValue.serverTimestamp()});
      }
      await batch.commit();
    }
  }

  Future<void> markMessagesRead(String otherUid) async {
    final snapshot = await _firestore
        .collection('conversations')
        .doc(conversationId(otherUid))
        .collection('messages')
        .where('recipientUid', isEqualTo: _user.uid)
        .where('readAt', isNull: true)
        .limit(100)
        .get();
    if (snapshot.docs.isEmpty) return;
    final batch = _firestore.batch();
    for (final document in snapshot.docs) {
      batch.update(document.reference, {
        'readAt': FieldValue.serverTimestamp(),
      });
    }
    await batch.commit();
  }

  Future<void> updateStatus(String status) async {
    final user = _user;
    final membersSnapshot = await _firestore
        .collection('circles')
        .doc(user.uid)
        .collection('members')
        .get();
    if (membersSnapshot.docs.isEmpty) return;

    final batch = _firestore.batch();
    for (final member in membersSnapshot.docs) {
      final visibleProfile = _firestore
          .collection('circles')
          .doc(member.id)
          .collection('members')
          .doc(user.uid);
      batch.set(
        visibleProfile,
        {'status': status, 'statusUpdatedAt': FieldValue.serverTimestamp()},
        SetOptions(merge: true),
      );
    }
    await batch.commit();
  }

  Future<void> _createNotification({
    required String recipientUid,
    required String type,
    required String title,
    required String message,
    required int destinationIndex,
  }) {
    final reference = _firestore
        .collection('notifications')
        .doc(recipientUid)
        .collection('items')
        .doc();
    return reference.set({
      'recipientUid': recipientUid,
      'actorUid': _user.uid,
      'type': type,
      'title': title,
      'message': message,
      'destinationIndex': destinationIndex,
      'isRead': false,
      'createdAt': FieldValue.serverTimestamp(),
    });
  }
}

class CircleException implements Exception {
  const CircleException(this.message);
  final String message;
}
