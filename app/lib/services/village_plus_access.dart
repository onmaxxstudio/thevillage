import 'package:firebase_auth/firebase_auth.dart';
import 'founding_village_promotion.dart';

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
  if (await activeFoundingVillageEnd() != null) return true;
  final token = await user.getIdTokenResult(true);
  return hasVillagePlusAccess(user.uid, token.claims);
}
