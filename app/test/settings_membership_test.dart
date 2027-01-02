import 'package:ask_the_village/services/founding_village_promotion.dart';
import 'package:ask_the_village/services/settings_membership.dart';
import 'package:ask_the_village/services/village_plus_access.dart';
import 'package:ask_the_village/widgets/settings_membership_tile.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('paid status wins over free access and lifetime entitlement', () {
    for (final uid in ['member', founderVillagePlusUid]) {
      expect(resolveSettingsMembership(
        uid: uid, claims: {'villagePlus': true},
        promotionalEnd: foundingVillageDefaultEnd,
      ).kind, SettingsMembershipKind.paid);
    }
  });

  test('separate founder, promotion and free membership states', () {
    expect(resolveSettingsMembership(
      uid: founderVillagePlusUid, claims: null, promotionalEnd: null,
    ).kind, SettingsMembershipKind.founder);
    final before = foundingVillageEnd(
      now: DateTime.utc(2027, 4, 1, 3, 59, 59),
      registered: true, configuration: null,
    );
    final after = foundingVillageEnd(
      now: DateTime.utc(2027, 4, 1, 4),
      registered: true, configuration: null,
    );
    expect(resolveSettingsMembership(uid: 'member', claims: null,
      promotionalEnd: before).kind, SettingsMembershipKind.complimentary);
    expect(resolveSettingsMembership(uid: 'member', claims: null,
      promotionalEnd: after).kind, SettingsMembershipKind.free);
  });

  Future<void> mount(WidgetTester tester, SettingsMembership? membership, {
    required Future<void> Function() billing,
    required VoidCallback upgrade,
  }) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(
      body: SettingsMembershipTile(
        loadMembership: () async => membership ?? (throw StateError('offline')),
        onUpgrade: upgrade,
        openBilling: billing,
      ),
    )));
    await tester.pumpAndSettle();
  }

  testWidgets('complimentary details never call Stripe; missing billing is friendly',
      (tester) async {
    var calls = 0;
    await mount(tester, SettingsMembership(SettingsMembershipKind.complimentary,
      end: foundingVillageDefaultEnd),
      billing: () async {
        calls++;
        throw FirebaseFunctionsException(
          code: 'failed-precondition', message: 'No billing account found. [400]',
        );
      },
      upgrade: () => fail('Complimentary member should not upgrade'),
    );
    expect(find.textContaining('March 31, 2027'), findsOneWidget);
    expect(find.textContaining('No automatic charges'), findsOneWidget);
    expect(find.text('Upgrade to Village Plus'), findsNothing);
    await tester.tap(find.text('Founding Village access'));
    await tester.pumpAndSettle();
    expect(calls, 0);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Manage existing billing'));
    await tester.pumpAndSettle();
    expect(calls, 1);
    expect(find.text('No billing account'), findsOneWidget);
    expect(find.textContaining('[400]'), findsNothing);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('paid subscribers keep their billing action', (tester) async {
    var calls = 0;
    await mount(tester, const SettingsMembership(SettingsMembershipKind.paid),
      billing: () async { calls++; },
      upgrade: () => fail('Paid member should not upgrade'),
    );
    await tester.tap(find.text('Manage subscription'));
    await tester.pumpAndSettle();
    expect(calls, 1);
    expect(find.text('Upgrade to Village Plus'), findsNothing);
  });

  testWidgets('free members can upgrade and former subscribers can manage billing',
      (tester) async {
    var upgrades = 0;
    var billing = 0;
    await mount(tester, const SettingsMembership(SettingsMembershipKind.free),
      billing: () async { billing++; },
      upgrade: () { upgrades++; },
    );
    await tester.tap(find.text('Upgrade to Village Plus'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Manage existing billing'));
    await tester.pumpAndSettle();
    expect(upgrades, 1);
    expect(billing, 1);
  });

  testWidgets('unknown status never offers checkout and preserves billing access',
      (tester) async {
    await mount(tester, null,
      billing: () async {},
      upgrade: () => fail('Unknown membership should not upgrade'),
    );
    expect(find.text('Membership status unavailable'), findsOneWidget);
    expect(find.text('Upgrade to Village Plus'), findsNothing);
    expect(find.text('Manage existing billing'), findsOneWidget);
  });

  testWidgets('founder access has no payment requirement', (tester) async {
    await mount(tester, const SettingsMembership(SettingsMembershipKind.founder),
      billing: () async {},
      upgrade: () => fail('Founder should not upgrade'),
    );
    expect(find.text('Lifetime Village Plus access'), findsOneWidget);
    expect(find.text('Upgrade to Village Plus'), findsNothing);
  });
}
