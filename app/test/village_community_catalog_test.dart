import 'package:ask_the_village/services/village_community_catalog.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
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
}
