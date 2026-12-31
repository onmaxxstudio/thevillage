import 'dart:async';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

/// Published question metadata returned by the authenticated server.
class VillageQuestionSummary {
  const VillageQuestionSummary({
    required this.id, required this.question, required this.publishAt,
  });

  final String id;
  final String question;
  final DateTime publishAt;

  factory VillageQuestionSummary.fromJson(Map<dynamic, dynamic> json) {
    return VillageQuestionSummary(
      id: json['id'] as String,
      question: json['question'] as String,
      publishAt: DateTime.fromMillisecondsSinceEpoch(
        (json['publishAtMillis'] as num).toInt(), isUtc: true),
    );
  }
}

/// Question publication dates are keyed to America/New_York.

class DailyVillageQuestionService {
  DailyVillageQuestionService({
    FirebaseFirestore? firestore,
    FirebaseAuth? auth,
    FirebaseFunctions? functions,
  }) : _db = firestore ?? FirebaseFirestore.instance,
       _auth = auth ?? FirebaseAuth.instance,
       _functions = functions ?? FirebaseFunctions.instanceFor(region: 'us-east1');

  final FirebaseFirestore _db;
  final FirebaseAuth _auth;
  final FirebaseFunctions _functions;

  static String dateKey(DateTime easternDate) =>
      '${easternDate.year.toString().padLeft(4, '0')}-'
      '${easternDate.month.toString().padLeft(2, '0')}-'
      '${easternDate.day.toString().padLeft(2, '0')}';

  /// Convert a UTC instant to the Eastern calendar used by the question bank.
  static DateTime easternCalendar(DateTime instant) {
    final utc = instant.toUtc();
    int sunday(int month, int nth) {
      final first = DateTime.utc(utc.year, month, 1);
      return 1 + (7 - first.weekday) % 7 + (nth - 1) * 7;
    }
    final start = DateTime.utc(utc.year, 3, sunday(3, 2), 7);
    final end = DateTime.utc(utc.year, 11, sunday(11, 1), 6);
    return utc.subtract(Duration(hours:
        !utc.isBefore(start) && utc.isBefore(end) ? 4 : 5));
  }

  static String publicationTheme(DateTime easternDate) {
    switch (easternDate.weekday) {
      case DateTime.monday: return 'Mindful Monday';
      case DateTime.wednesday: return 'Perspective Wednesday';
      case DateTime.friday: return 'Open Conversation Friday';
      default: return 'The Village Question';
    }
  }

  // The callable uses server time and only returns already-published metadata.
  // Direct document reads and response writes remain protected by Firestore.
  Future<List<VillageQuestionSummary>> _loadPublished({required bool archive}) async {
    final result = await _functions.httpsCallable('publishedVillageQuestions')
        .call({'archive': archive});
    final data = result.data as Map;
    return (data['questions'] as List)
        .map((row) => VillageQuestionSummary.fromJson(row as Map))
        .toList(growable: false);
  }

  Stream<List<VillageQuestionSummary>> _watchPublished({required bool archive}) {
    Timer? timer;
    var loading = false;
    late final StreamController<List<VillageQuestionSummary>> controller;
    Future<void> refresh() async {
      if (loading || controller.isClosed) return;
      loading = true;
      try {
        final uid = _auth.currentUser?.uid;
        if (uid == null) {
          if (!controller.isClosed) controller.add(const []);
          return;
        }
        final questions = await _loadPublished(archive: archive);
        if (!controller.isClosed && _auth.currentUser?.uid == uid) {
          controller.add(questions);
        }
      } catch (error, stack) {
        if (!controller.isClosed) controller.addError(error, stack);
      } finally {
        loading = false;
      }
    }
    controller = StreamController<List<VillageQuestionSummary>>(
      onListen: () {
        unawaited(refresh());
        timer = Timer.periodic(const Duration(minutes: 1), (_) => unawaited(refresh()));
      },
      onCancel: () {
        timer?.cancel();
        unawaited(controller.close());
      },
    );
    return controller.stream;
  }

  Stream<List<VillageQuestionSummary>> watchCurrent() =>
      _watchPublished(archive: false);

  Stream<DocumentSnapshot<Map<String, dynamic>>> watchQuestion(String date) =>
      _db.collection('village_daily_questions').doc(date).snapshots();

  Stream<QuerySnapshot<Map<String, dynamic>>> watchResponses(String date) =>
      _db.collection('village_daily_questions').doc(date)
          .collection('responses').orderBy('createdAt', descending: true)
          .limit(100).snapshots();

  // The new Monday/Wednesday/Friday season starts at midnight Eastern.
  static final DateTime archiveSeasonStart = DateTime.utc(2026, 12, 28, 5);

  // The first result is the active question, not a past conversation.
  // Legacy question IDs can differ from their scheduled publication dates.
  static List<T> pastArchiveEntries<T>(
    Iterable<T> newestFirst,
    DateTime? Function(T entry) publishedAt,
  ) => newestFirst.skip(1).where((entry) {
    final published = publishedAt(entry);
    return published != null && !published.isBefore(archiveSeasonStart);
  }).take(60).toList();

  Stream<List<VillageQuestionSummary>> watchArchive() =>
      _watchPublished(archive: true);

  String get _uid {
    final uid = _auth.currentUser?.uid;
    if (uid == null) throw StateError('Sign in to participate.');
    return uid;
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> watchReplies(
          String date, String responseId) =>
      _db.collection('village_daily_questions').doc(date)
          .collection('responses').doc(responseId)
          .collection('replies').orderBy('createdAt').limit(100).snapshots();

  Future<void> postReply(String date, String responseId, String text) async {
    final message = text.trim();
    if (message.isEmpty || message.length > 1000) {
      throw ArgumentError('Replies must contain 1–1000 characters.');
    }
    await _db.collection('village_daily_questions').doc(date)
        .collection('responses').doc(responseId)
        .collection('replies').add({
          'authorUid': _uid,
          'body': message,
          'createdAt': FieldValue.serverTimestamp(),
        });
  }

  DocumentReference<Map<String, dynamic>> _savedRef(
          String date, String responseId) =>
      _db.collection('users').doc(_uid)
          .collection('saved_village_perspectives').doc('${date}_${responseId}');

  Stream<DocumentSnapshot<Map<String, dynamic>>> watchSaved(
          String date, String responseId) =>
      _savedRef(date, responseId).snapshots();

  Stream<QuerySnapshot<Map<String, dynamic>>> watchSavedPerspectives() =>
      _db.collection('users').doc(_uid)
          .collection('saved_village_perspectives')
          .orderBy('savedAt', descending: true).limit(100).snapshots();

  Future<void> toggleSaved(String date, String responseId, String body) async {
    final ref = _savedRef(date, responseId);
    final existing = await ref.get();
    if (existing.exists) {
      await ref.delete();
    } else {
      await ref.set({
        'date': date,
        'responseId': responseId,
        'body': body,
        'savedAt': FieldValue.serverTimestamp(),
      });
    }
  }

  DocumentReference<Map<String, dynamic>> _helpfulRef(
          String date, String responseId) =>
      _db.collection('village_daily_questions').doc(date)
          .collection('responses').doc(responseId)
          .collection('helpful').doc(_uid);

  Stream<DocumentSnapshot<Map<String, dynamic>>> watchHelpful(
          String date, String responseId) =>
      _helpfulRef(date, responseId).snapshots();

  Future<void> markHelpful(String date, String responseId) async {
    final ref = _helpfulRef(date, responseId);
    await ref.set({'uid': _uid, 'createdAt': FieldValue.serverTimestamp()});
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> watchMyResponses() =>
      _db.collectionGroup('responses')
          .where('authorUid', isEqualTo: _uid)
          .orderBy('createdAt', descending: true).limit(100).snapshots();

  Future<void> postResponse(String date, String text) async {
    final user = _auth.currentUser;
    if (user == null) throw StateError('Sign in to participate.');
    final message = text.trim();
    if (message.isEmpty || message.length > 2000) {
      throw ArgumentError('Responses must contain 1–2000 characters.');
    }
    await _db.collection('village_daily_questions').doc(date)
        .collection('responses').add({
          'authorUid': user.uid,
          'body': message,
          'createdAt': FieldValue.serverTimestamp(),
          'supportCount': 0,
        });
  }
}
