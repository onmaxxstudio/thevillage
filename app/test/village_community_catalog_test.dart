import 'package:ask_the_village/services/village_community_catalog.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('every directory community has three distinct scoped starter prompts', () {
    expect(communityStarterQuestions.keys, unorderedEquals(communityDirectoryOrder));
    for (final id in communityDirectoryOrder) {
      final prompts = availableCommunityStarters(id, []);
      expect(prompts.length, 3);
      expect(prompts.toSet().length, 3);
      expect(availableCommunityStarters(id, [prompts.first.toUpperCase()]), prompts.skip(1));
    }
    expect(availableCommunityStarters('custom', []).length, 3);
  });
  test('onboarding catalog has unique valid community identifiers', () {
    final ids = villageCommunities.map((community) => community.id).toSet();
    expect(ids.length, villageCommunities.length);
    for (final community in villageCommunities) {
      expect(community.id.length, inInclusiveRange(2, 40));
      expect(community.name.length, inInclusiveRange(2, 50));
      expect(community.category, isNotEmpty);
    }
  });

  test('catalog includes broad and topic-specific communities', () {
    final ids = villageCommunities.map((community) => community.id).toSet();
    expect(ids, containsAll(['men', 'women', 'friendship', 'faith', 'caregivers', 'career', 'wellness', 'personal_growth']));
  });
  test('renamed caregiver community keeps its existing ID and old post names', () {
    final community = villageCommunities.singleWhere((c) => c.id == 'caregivers');
    expect(community.name, 'Caring for Loved Ones');
    expect(community.description, contains('aging parents'));
    expect(currentCommunityName('caregivers', 'Caregivers'), community.name);
    expect(currentCommunityName(null, 'Caregivers'), community.name);
    expect(currentCommunityName('custom', 'Caregivers'), 'Caregivers');
  });
  test('all 15 directory communities have distinct carousel messages', () {
    expect(communityCarouselTaglines.keys, unorderedEquals(communityDirectoryOrder));
    expect(communityCarouselTaglines.values.toSet().length, 15);
    for (final line in communityCarouselTaglines.values) {
      expect(line.length, inInclusiveRange(1, 28));
      expect(line, isNot('A PLACE TO BELONG'));
    }
    for (final community in villageCommunities) {
      expect(communityCarouselTagline(community), communityCarouselTaglines[community.id]);
    }
    expect(communityCarouselTagline(const VillageCommunity('custom', 'Book Club', 'Share your favorite reads', '', '')), 'SHARE YOUR FAVORITE READS');
  });
  test('Browse All pairs related communities and appends new member spaces', () {
    const extras = [
      VillageCommunity('love', 'Financial Wellness', '', '', ''),
      VillageCommunity('admin_RnOvgVEYgZCq6bp2PSds', 'Dads', '', '', ''),
      VillageCommunity('new-member-space', 'New member space', '', '', ''),
      VillageCommunity('other-space', 'Other space', '', '', ''),
    ];
    final sorted = orderCommunityDirectory(
      [...extras, ...villageCommunities.reversed],
      extraOrder: ['men', 'other-space'],
    );
    expect(sorted.map((community) => community.name), [
      'Women', 'Men', 'Moms', 'Dads', 'Relationships', 'Friendship', 'Life Together',
      'Wellness', 'Personal Growth', 'Career & Purpose', 'Financial Wellness',
      'Faith', 'Grief & Healing', 'New Beginnings', 'Caring for Loved Ones',
      'Other space', 'New member space',
    ]);
  });
}
