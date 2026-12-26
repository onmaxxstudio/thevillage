import 'dart:async';

import 'package:ask_the_village/services/village_post_service.dart';
import 'package:flutter_test/flutter_test.dart';

VillagePost post(String id, String? authorUid, {List<VillageReply> replies = const []}) =>
    VillagePost(
      id: id, question: 'Question', category: 'Other', audience: 'The Village',
      author: 'Neighbor', authorUid: authorUid, createdAt: DateTime.utc(2026),
      needsSupport: false, replies: replies,
    );

void main() {
  test('post and block reads start concurrently; nothing renders before both', () async {
    final posts = Completer<List<VillagePost>>();
    final blocks = Completer<Set<String>>();
    var blockReadStarted = false;
    var completed = false;
    final result = loadVisibleVillagePosts(
      readPosts: () => posts.future,
      readBlockedIds: () {
        blockReadStarted = true;
        return blocks.future;
      },
    ).then((value) {
      completed = true;
      return value;
    });
    expect(blockReadStarted, isTrue);
    posts.complete([post('one', 'visible')]);
    await Future<void>.delayed(Duration.zero);
    expect(completed, isFalse);
    blocks.complete(<String>{});
    expect((await result).single.id, 'one');
  });

  test('blocked authors and replies are excluded while anonymous content remains', () async {
    final reply = VillageReply(id: 'reply', text: 'Text', author: 'Neighbor',
        authorUid: 'blocked', createdAt: DateTime.utc(2026));
    final goodReply = VillageReply(id: 'good', text: 'Text', author: 'Neighbor',
        createdAt: DateTime.utc(2026));
    final result = await loadVisibleVillagePosts(
      readPosts: () async => [
        post('hidden', 'blocked'),
        post('visible', 'good', replies: [reply, goodReply]),
        post('anonymous', null),
      ],
      readBlockedIds: () async => {'blocked'},
    );
    expect(result.map((p) => p.id), ['visible', 'anonymous']);
    expect(result.first.replies.map((r) => r.id), ['good']);
  });

  test('a block-list failure does not expose unfiltered conversations', () async {
    await expectLater(
      loadVisibleVillagePosts(
        readPosts: () async => [post('one', 'blocked')],
        readBlockedIds: () async => throw StateError('Unavailable'),
      ),
      throwsStateError,
    );
  });
}
