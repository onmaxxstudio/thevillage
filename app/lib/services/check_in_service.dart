import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The most recent saved entries for the Overview and Mood previews.
List<MoodCheckIn> recentCheckInPreview(Iterable<MoodCheckIn> history) {
  final sorted = history.toList()
    ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  return sorted.take(3).toList();
}

class MoodCheckIn {
  const MoodCheckIn({
    required this.mood,
    required this.createdAt,
    this.details = '',
    this.periodStarted = false,
    this.healthNotes = '',
    this.periodEnded = false,
    this.spotting = false,
    this.flowLevel = '',
    this.symptoms = const [],
    this.feelingTags = const [],
  });

  final String mood;
  final DateTime createdAt;
  final String details;
  final bool periodStarted;
  final String healthNotes;
  final bool periodEnded;
  final bool spotting;
  final String flowLevel;
  final List<String> symptoms;
  final List<String> feelingTags;

  Map<String, Object> toJson() => {
        'mood': mood,
        'createdAt': createdAt.toIso8601String(),
        'details': details,
        'periodStarted': periodStarted,
        'healthNotes': healthNotes,
        'periodEnded': periodEnded,
        'spotting': spotting,
        'flowLevel': flowLevel,
        'symptoms': symptoms,
        'feelingTags': feelingTags,
      };

  factory MoodCheckIn.fromJson(Map<String, dynamic> json) {
    return MoodCheckIn(
      mood: json['mood'] as String? ?? 'Okay',
      createdAt: DateTime.tryParse(json['createdAt'] as String? ?? '') ??
          DateTime.now(),
      details: json['details'] as String? ?? '',
      periodStarted: json['periodStarted'] as bool? ??
          json['periodStatus'] == 'Started today',
      healthNotes: json['healthNotes'] as String? ?? '',
      periodEnded: json['periodEnded'] == true,
      spotting: json['spotting'] == true,
      flowLevel: json['flowLevel'] as String? ?? '',
      symptoms: (json['symptoms'] as List<dynamic>? ?? const []).whereType<String>().toList(),
      feelingTags: (json['feelingTags'] as List<dynamic>? ?? const []).whereType<String>().toList(),
    );
  }
}

// Keep one entry per local calendar day. Pending device entries take precedence
// until their write is acknowledged by Firestore.
List<MoodCheckIn> mergeCheckInHistory(
  Iterable<MoodCheckIn> device,
  Iterable<MoodCheckIn> cloud,
  Iterable<MoodCheckIn> pending,
) {
  String day(MoodCheckIn entry) {
    final date = entry.createdAt.toLocal();
    return '${date.year}-${date.month}-${date.day}';
  }

  final byDay = <String, MoodCheckIn>{};
  for (final entry in [...device, ...cloud, ...pending]) {
    byDay[day(entry)] = entry;
  }
  return byDay.values.toList()
    ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
}

class CheckInService {
  final SharedPreferencesAsync _preferences = SharedPreferencesAsync();
  static Future<void> _tail = Future<void>.value();

  // Serialize saves and loads so a background refresh cannot overwrite a save.
  Future<T> _run<T>(Future<T> Function() operation) {
    final result = _tail.then((_) => operation());
    _tail = result.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    return result;
  }

  String _key(String uid) => 'ask_the_village_mood_history_$uid';
  String _pendingKey(String uid) => '${_key(uid)}_pending';

  String _dayId(DateTime value) {
    final date = value.toLocal();
    return '${date.year.toString().padLeft(4, '0')}-'
        '${date.month.toString().padLeft(2, '0')}-'
        '${date.day.toString().padLeft(2, '0')}';
  }

  CollectionReference<Map<String, dynamic>> _items(String uid) =>
      FirebaseFirestore.instance.collection('check_ins').doc(uid).collection('items');

  String _uid() => FirebaseAuth.instance.currentUser?.uid ?? 'signed_out';

  Future<List<MoodCheckIn>> _read(String key) async {
    final stored = await _preferences.getStringList(key) ?? const [];
    final entries = <MoodCheckIn>[];
    for (final item in stored) {
      try {
        entries.add(MoodCheckIn.fromJson(jsonDecode(item) as Map<String, dynamic>));
      } on Object {
        // Preserve other entries if one local record is damaged.
      }
    }
    return entries;
  }

  Future<void> _write(String key, List<MoodCheckIn> entries) =>
      _preferences.setStringList(key, entries.map((e) => jsonEncode(e.toJson())).toList());

  Future<void> _upload(String uid, MoodCheckIn entry) async {
    await _items(uid).doc(_dayId(entry.createdAt)).set({
      ...entry.toJson(),
      'createdAt': Timestamp.fromDate(entry.createdAt),
      'updatedAt': FieldValue.serverTimestamp(),
    }).timeout(const Duration(seconds: 15));
  }

  // Render the device history without waiting for network synchronization.
  Future<List<MoodCheckIn>> loadDeviceHistory() async {
    final uid = _uid();
    final device = await _read(_key(uid));
    final pending = await _read(_pendingKey(uid));
    return mergeCheckInHistory(device, [], pending);
  }

  Future<List<MoodCheckIn>> load() => _run(() async {
    final uid = _uid();
    final pending = await _read(_pendingKey(uid));
    final device = mergeCheckInHistory(await _read(_key(uid)), [], pending);
    if (uid == 'signed_out') return mergeCheckInHistory(device, [], pending);

    // Only remove a pending entry after the server acknowledges the write.
    final attempts = await Future.wait(pending.map((entry) async {
      try {
        await _upload(uid, entry);
        return null;
      } on Object {
        return entry;
      }
    }));
    final remaining = attempts.whereType<MoodCheckIn>().toList();
    await _write(_pendingKey(uid), remaining);

    try {
      final snapshot = await _items(uid)
          .orderBy('createdAt', descending: true)
          .limit(370)
          .get(const GetOptions(source: Source.server))
          .timeout(const Duration(seconds: 15));
      final cloud = snapshot.docs.map((document) {
        final data = document.data();
        final date = data['createdAt'];
        return MoodCheckIn.fromJson({
          ...data,
          'createdAt': date is Timestamp ? date.toDate().toIso8601String() : date,
        });
      }).toList();
      final merged = mergeCheckInHistory(device, cloud, remaining);
      await _write(_key(uid), merged);
      return merged;
    } on Object {
      // A failed or empty offline query must never wipe device history.
      return mergeCheckInHistory(device, [], remaining);
    }
  });

  Future<List<MoodCheckIn>> saveToday({
    required String mood,
    required String details,
    required bool periodStarted,
    required String healthNotes,
    bool periodEnded = false,
    bool spotting = false,
    String flowLevel = '',
    List<String> symptoms = const [],
    List<String> feelingTags = const [],
  }) => _run(() async {
    final uid = _uid();
    final entry = MoodCheckIn(
      mood: mood,
      createdAt: DateTime.now(),
      details: details.trim(),
      periodStarted: periodStarted,
      healthNotes: healthNotes.trim(),
      periodEnded: periodEnded,
      spotting: spotting,
      flowLevel: flowLevel,
      symptoms: symptoms,
      feelingTags: feelingTags,
    );
    final history = mergeCheckInHistory(await _read(_key(uid)), [], [entry]);
    if (uid != 'signed_out') {
      final pending = mergeCheckInHistory(await _read(_pendingKey(uid)), [], [entry]);
      await _write(_pendingKey(uid), pending);
    }
    await _write(_key(uid), history);
    if (uid != 'signed_out') {
      await _upload(uid, entry);
      final pending = await _read(_pendingKey(uid));
      await _write(_pendingKey(uid), pending.where(
        (e) => _dayId(e.createdAt) != _dayId(entry.createdAt),
      ).toList());
    }
    return history;
  });
}
