import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_functions/cloud_functions.dart';

/// The founder's entitlement is independent of Stripe billing and has no expiry.
/// The same UID is enforced server-side by Firestore security rules.
const founderVillagePlusUid = 'GHOb6secI7RVWcs0O3I9agabc1z1';

bool hasVillagePlusAccess(String? uid, Map<String, dynamic>? claims) =>
    uid != null &&
    (uid == founderVillagePlusUid || claims?['villagePlus'] == true);

Future<bool> currentUserHasVillagePlusAccess() async {
  final user = FirebaseAuth.instance.currentUser;
  if (user == null) return false;
  if (user.uid == founderVillagePlusUid) return true;
  // Ask the server to reconcile Stripe/Firestore first. A webhook can have
  // written the membership while this user's cached Auth claim is stale.
  try {
    final result = await FirebaseFunctions.instanceFor(region: 'us-east1')
        .httpsCallable('refreshVillagePlusAccess')
        .call();
    await user.getIdToken(true);
    if (result.data is Map && (result.data as Map)['active'] == true) {
      return true;
    }
  } catch (_) {
    // Fall back to the already-issued claim during a transient function error.
  }
  final token = await user.getIdTokenResult(true);
  return hasVillagePlusAccess(user.uid, token.claims);
}
