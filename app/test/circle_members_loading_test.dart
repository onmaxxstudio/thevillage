import 'dart:async';

import 'package:ask_the_village/services/circle_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('membership renders before optional directory lookups finish', () async {
    final name = Completer<String?>();
    const member = CirclePerson(uid: 'member', username: 'Existing');
    final stream = StreamIterator(resolveCircleMemberNames(
      const [member], lookupUsername: (_) => name.future,
    ));
    expect(await stream.moveNext(), isTrue);
    expect(stream.current.single, same(member));
    expect(name.isCompleted, isFalse);
    name.complete('Updated');
    expect(await stream.moveNext(), isTrue);
    expect(stream.current.single.username, 'Updated');
    expect(stream.current.single.uid, member.uid);
    expect(await stream.moveNext(), isFalse);
  });

  test('deleted members retain anonymized identity and trigger no lookup', () async {
    final deleted = CirclePerson.fromJson({
      'uid': 'deleted', 'username': 'OldName', 'deleted': true,
    });
    var lookups = 0;
    final emissions = await resolveCircleMemberNames([deleted],
      lookupUsername: (_) async { lookups++; return 'OldName'; },
    ).toList();
    expect(lookups, 0);
    expect(emissions.single.single.displayName, 'Deleted Member');
    expect(emissions.single.single.deleted, isTrue);
  });

  test('failed or unchanged directory names do not duplicate membership', () async {
    const member = CirclePerson(uid: 'member', username: 'Existing');
    final failed = await resolveCircleMemberNames(const [member],
      lookupUsername: (_) async => throw StateError('Unavailable'),
    ).toList();
    expect(failed.single.single, same(member));
    final unchanged = await resolveCircleMemberNames(const [member],
      lookupUsername: (_) async => 'Existing',
    ).toList();
    expect(unchanged.single.single, same(member));
  });
}
