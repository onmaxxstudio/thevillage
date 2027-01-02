import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'founding_village_promotion.dart';
import 'village_plus_access.dart';

enum SettingsMembershipKind { paid, founder, complimentary, free }

class SettingsMembership {
  const SettingsMembership(this.kind, {this.end});
  final SettingsMembershipKind kind;
  final DateTime? end;
}

/// A paid claim takes precedence over any promotional or founder entitlement.
/// The claim alone does not prove that a Stripe customer record exists.
SettingsMembership resolveSettingsMembership({
  required String uid,
  required Map<String, dynamic>? claims,
  required DateTime? promotionalEnd,
}) {
  if (claims?['villagePlus'] == true) {
    return const SettingsMembership(SettingsMembershipKind.paid);
  }
  if (uid == founderVillagePlusUid) {
    return const SettingsMembership(SettingsMembershipKind.founder);
  }
  if (promotionalEnd != null) {
    return SettingsMembership(
      SettingsMembershipKind.complimentary,
      end: promotionalEnd,
    );
  }
  return const SettingsMembership(SettingsMembershipKind.free);
}

Future<SettingsMembership> loadSettingsMembership() async {
  final user = FirebaseAuth.instance.currentUser;
  if (user == null || user.isAnonymous) {
    throw StateError('Sign in to view membership.');
  }
  final token = await user.getIdTokenResult(true);
  DateTime? end;
  // Paid and lifetime access do not depend on the campaign configuration.
  if (token.claims?['villagePlus'] != true &&
      user.uid != founderVillagePlusUid) {
    final config = await FirebaseFirestore.instance
        .doc('app_config/founding_village')
        .get(const GetOptions(source: Source.server));
    end = foundingVillageEnd(
      now: DateTime.now().toUtc(),
      registered: true,
      configuration: config.exists ? config.data() : null,
    );
  }
  if (FirebaseAuth.instance.currentUser?.uid != user.uid) {
    throw StateError('Account changed.');
  }
  return resolveSettingsMembership(
    uid: user.uid,
    claims: token.claims,
    promotionalEnd: end,
  );
}

/// The existing callable deliberately rejects members without a Stripe customer.
/// This is a normal state, not an application error.
bool isMissingBillingAccount(String? message) =>
    message?.toLowerCase().contains('no billing account found') ?? false;
