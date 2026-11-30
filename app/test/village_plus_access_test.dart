import 'package:flutter_test/flutter_test.dart';
import 'package:ask_the_village/services/village_plus_access.dart';

void main() {
  test('founder has access without a payment claim', () {
    expect(hasVillagePlusAccess(founderVillagePlusUid, null), isTrue);
    expect(hasVillagePlusAccess(founderVillagePlusUid, {'villagePlus': false}), isTrue);
  });

  test('other accounts require an active membership claim', () {
    expect(hasVillagePlusAccess(null, {'villagePlus': true}), isFalse);
    expect(hasVillagePlusAccess('another-account', null), isFalse);
    expect(hasVillagePlusAccess('another-account', {'villagePlus': false}), isFalse);
    expect(hasVillagePlusAccess('another-account', {'villagePlus': true}), isTrue);
  });
}
