import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import '../widgets/monthly_gathering_schedule.dart';

class AdminContentService {
  /// Village Plus events are cross-posted through March 31, 2027 (local time).
  static bool isVillagePlusEvent(ManagedContentItem item) =>
      item.data['villagePlusCrossPost'] == true ||
      const {'village plus', 'village_plus'}
          .contains(item.text('community').trim().toLowerCase());

  static bool isVillagePlusCrossPostActive(ManagedContentItem item, {DateTime? now}) =>
      isVillagePlusEvent(item) &&
      (now ?? DateTime.now()).isBefore(DateTime(2027, 4, 1));

  /// Keeps one source event record and exposes the current Plus gathering in
  /// both public event lists during the temporary sharing window.
  static List<ManagedContentItem> withVillagePlusGatherings(
      List<ManagedContentItem> events, {DateTime? now, bool includeCurrentGathering = true}) {
    final gathering = includeCurrentGathering
        ? currentVillagePlusGathering(now: now)
        : null;
    var matchedGathering = false;
    final merged = events.map((item) {
      final isMonthlyGathering = item.id == MonthlyGatheringSchedule.eventId ||
          item.text('title').trim() == MonthlyGatheringSchedule.topic;
      if (!isMonthlyGathering) return item;
      matchedGathering = true;
      return ManagedContentItem(id: item.id, data: {
        ...item.data,
        'dateTimeLabel': MonthlyGatheringSchedule.dateLabel,
        'villagePlusCrossPost': true,
        'community': 'Life Together',
        'experienceType': 'gatherings',
      });
    }).toList();
    if (gathering != null && !matchedGathering) merged.add(gathering);
    return merged;
  }

  static ManagedContentItem? currentVillagePlusGathering({DateTime? now}) {
    if (!(now ?? DateTime.now()).isBefore(DateTime(2027, 4, 1))) return null;
    return ManagedContentItem(id: MonthlyGatheringSchedule.eventId, data: {
      'title': MonthlyGatheringSchedule.topic,
      'description': 'Join us for an introduction to Ask the Village. Discover how to navigate the app, connect with your village, and use the tools designed to support you through different seasons of life. A guided walkthrough of Daily Check-In, Growth Studio, Plan My Week, My Circle, and community spaces, followed by an optional Q&A.',
      'dateTimeLabel': MonthlyGatheringSchedule.dateLabel,
      'community': 'Life Together',
      'experienceType': 'gatherings',
      'villagePlusCrossPost': true,
    });
  }

  static List<ManagedContentItem> communityHubEventItems(
      List<ManagedContentItem> events, {DateTime? now}) =>
      withVillagePlusGatherings(events, now: now)
          .where((item) => !isVillagePlusEvent(item) ||
              isVillagePlusCrossPostActive(item, now: now))
          .toList();

  bool get cloudReady => Firebase.apps.isNotEmpty;

  CollectionReference<Map<String, dynamic>> _collection(String type) =>
      FirebaseFirestore.instance.collection('admin_$type');

  Stream<QuerySnapshot<Map<String, dynamic>>> watch(String type) {
    return _collection(type).orderBy('sortOrder').snapshots();
  }

  List<ManagedContentItem> _publishedItems(
      QuerySnapshot<Map<String, dynamic>> snapshot) {
    final items = snapshot.docs
        .where((doc) => doc.data()['published'] == true &&
            doc.data()['kind'] != 'hub_config')
        .map((doc) => ManagedContentItem(id: doc.id, data: doc.data()))
        .toList();
    items.sort((a, b) {
      final aOrder = a.data['sortOrder'];
      final bOrder = b.data['sortOrder'];
      final av = aOrder is num ? aOrder.toInt() : 0;
      final bv = bOrder is num ? bOrder.toInt() : 0;
      return av.compareTo(bv);
    });
    return items;
  }

  Stream<List<ManagedContentItem>> watchPublished(String type) {
    if (!cloudReady) return Stream.value(const []);
    return _collection(type)
        .where('published', isEqualTo: true)
        .snapshots()
        .map(_publishedItems);
  }

  Future<List<ManagedContentItem>> loadPublished(String type) async {
    if (!cloudReady) return const [];
    try {
      final snapshot =
          await _collection(type).where('published', isEqualTo: true).get();
      return _publishedItems(snapshot);
    } on FirebaseException {
      return const [];
    }
  }

  Future<void> save({
    required String type,
    String? id,
    required Map<String, dynamic> data,
  }) async {
    if (!cloudReady) return;
    final ref = id == null ? _collection(type).doc() : _collection(type).doc(id);
    await ref.set({
      ...data,
      'updatedAt': FieldValue.serverTimestamp(),
      if (id == null) 'createdAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  Future<void> delete(String type, String id) async {
    if (!cloudReady) return;
    await _collection(type).doc(id).delete();
  }

  Future<void> setPublished(String type, String id, bool value) async {
    if (!cloudReady) return;
    await _collection(type).doc(id).set({
      'published': value,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }
}

class ManagedContentItem {
  const ManagedContentItem({required this.id, required this.data});

  final String id;
  final Map<String, dynamic> data;

  String text(String key, [String fallback = '']) =>
      (data[key] ?? fallback).toString();
}
