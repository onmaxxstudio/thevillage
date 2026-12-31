import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';

/// Midnight Eastern: Dec 31 is EST; Apr 1 is EDT. End is exclusive.
final foundingVillageStart = DateTime.utc(2026, 12, 31, 5);
final foundingVillageDefaultEnd = DateTime.utc(2027, 4, 1, 4);

DateTime? foundingVillageEnd({
  required DateTime now,
  required bool registered,
  required Map<String, dynamic>? configuration,
}) {
  if (!registered) return null;
  final override = configuration?['endsAt'];
  if (configuration != null && override is! Timestamp) return null;
  final end = override is Timestamp ? override.toDate().toUtc() : foundingVillageDefaultEnd;
  return !now.isBefore(foundingVillageStart) && now.isBefore(end) ? end : null;
}

/// A server read is required: old rules, offline state, or invalid config fail
/// closed. A local clock is only used for UI; Firestore enforces request.time.
Future<DateTime?> activeFoundingVillageEnd() async {
  if (Firebase.apps.isEmpty) return null;
  final user = FirebaseAuth.instance.currentUser;
  if (user == null || user.isAnonymous) return null;
  try {
    final config = await FirebaseFirestore.instance
        .doc('app_config/founding_village')
        .get(const GetOptions(source: Source.server));
    if (FirebaseAuth.instance.currentUser?.uid != user.uid) return null;
    return foundingVillageEnd(
      now: DateTime.now().toUtc(), registered: true,
      configuration: config.exists ? config.data() : null,
    );
  } catch (_) {
    return null;
  }
}
