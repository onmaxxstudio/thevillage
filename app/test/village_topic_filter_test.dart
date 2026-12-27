import 'package:flutter_test/flutter_test.dart';
import '../lib/data/village_topic_filter.dart';

void main() {
  test('Women community posts appear in Women and their subject topic', () {
    expect(matchesVillageTopic('Women', category: 'Life Changes & Growth',
        communityId: 'women', communityName: 'Women'), isTrue);
    expect(matchesVillageTopic('Life Changes & Growth', category: 'Life Changes & Growth',
        communityId: 'women'), isTrue);
    expect(matchesVillageTopic('Men', category: 'Life Changes & Growth',
        communityId: 'women'), isFalse);
  });
  test('renamed communities appear in the relevant topic', () {
    expect(matchesVillageTopic('Family & Parenting', category: 'Other',
        communityName: 'Dads'), isTrue);
    expect(matchesVillageTopic('Work & Money', category: 'Other',
        communityId: 'love'), isTrue);
    expect(matchesVillageTopic('Health & Self-Care', category: 'Mental Health',
        communityId: 'wellness'), isTrue);
  });
  test('old and new caregiver names keep the Family & Parenting topic', () {
    for (final name in ['Caregivers', 'Caring for Loved Ones']) {
      expect(matchesVillageTopic('Family & Parenting', category: 'Other', communityName: name), isTrue);
    }
  });
  test('legacy posts and all topics remain visible', () {
    expect(matchesVillageTopic('Family & Parenting', category: 'Parenting'), isTrue);
    expect(matchesVillageTopic('All Topics', category: 'Custom'), isTrue);
  });
}
