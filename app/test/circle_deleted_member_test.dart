import 'package:flutter_test/flutter_test.dart';
import 'package:ask_the_village/services/circle_service.dart';

void main() {
  test('deleted member hides stale identity and preserves routing ID', () {
    final member = CirclePerson.fromJson({
      'uid':'member-id', 'username':'oldname', 'photoUrl':'private-url',
      'status':'old profile details', 'deleted':true,
    });
    expect(member.uid, 'member-id');
    expect(member.deleted, isTrue);
    expect(member.displayName, 'Deleted Member');
    expect(member.photoUrl, isEmpty);
    expect(member.status, 'Account deleted — history only');
    expect(member.username, isNot('oldname'));
  });
  test('active member keeps ordinary display', () {
    final member = CirclePerson.fromJson({'uid':'active-id','username':'alex'});
    expect(member.deleted, isFalse);
    expect(member.displayName,'@alex');
  });
  test('sending to deleted member fails before accessing Firebase', () async {
    final member = CirclePerson.fromJson({'uid':'member-id','deleted':true});
    await expectLater(CircleService().sendMessage(recipient:member,text:'test'),
      throwsA(isA<CircleException>()));
  });
}
