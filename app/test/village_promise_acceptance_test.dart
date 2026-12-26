import 'package:ask_the_village/services/auth_service.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> receipt(bool consent) => {
  'consentVersion': 'census-consent-v1',
  'allowAggregateUse': consent,
  'updatedAt': Timestamp.fromDate(DateTime.utc(2026, 12, 26)),
};

void main() {
  test('remembered members do not need another receipt read', () async {
    expect(await resolveVillagePromiseAcceptance(
      readLocal: () async => true,
      readReceipt: () async => throw StateError('Unexpected read'),
      cacheAccepted: () async => throw StateError('Unexpected write'),
    ), isTrue);
  });

  for (final consent in [true, false]) {
    test('recognizes completed onboarding on a new browser: consent $consent', () async {
      var cached = false;
      final existing = receipt(consent);
      expect(await resolveVillagePromiseAcceptance(
        readLocal: () async => false,
        readReceipt: () async => existing,
        cacheAccepted: () async { cached = true; },
      ), isTrue);
      expect(cached, isTrue);
      expect(existing['allowAggregateUse'], consent);
    });
  }

  test('acceptance survives unavailable browser storage', () async {
    expect(await resolveVillagePromiseAcceptance(
      readLocal: () async => throw StateError('Storage unavailable'),
      readReceipt: () async => receipt(false),
      cacheAccepted: () async => throw StateError('Storage unavailable'),
    ), isTrue);
  });

  test('new members still need to explicitly accept all promises', () async {
    var cached = false;
    expect(await resolveVillagePromiseAcceptance(
      readLocal: () async => false,
      readReceipt: () async => null,
      cacheAccepted: () async { cached = true; },
    ), isFalse);
    expect(cached, isFalse);
  });

  test('malformed receipt is not proof of onboarding', () async {
    expect(await resolveVillagePromiseAcceptance(
      readLocal: () async => false,
      readReceipt: () async => {'allowAggregateUse': true},
      cacheAccepted: () async => throw StateError('Unexpected cache'),
    ), isFalse);
  });

  test('network failure does not force returning members to re-consent', () async {
    await expectLater(resolveVillagePromiseAcceptance(
      readLocal: () async => false,
      readReceipt: () async => throw StateError('Network unavailable'),
      cacheAccepted: () async => throw StateError('Unexpected cache'),
    ), throwsStateError);
  });
}
