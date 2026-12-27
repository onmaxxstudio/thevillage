/// Match the selected topic by both subject and originating community.
bool matchesVillageTopic(
  String topic, {
  required String category,
  String? communityId,
  String? communityName,
}) {
  if (topic == 'All Topics') return true;
  final subject = category.trim().toLowerCase();
  final id = communityId?.trim().toLowerCase();
  final name = communityName?.trim().toLowerCase();
  final categories = switch (topic) {
    'Relationships & Dating' => {'relationships & dating', 'relationship & dating', 'relationships'},
    'Men' => {'men'},
    'Women' => {'women'},
    'Family & Parenting' => {'family & parenting', 'parenting'},
    'Mental Wellness' => {'mental wellness', 'mental wellbeing', 'mental health', 'grief'},
    'Friendship' => {'friendship & social life', 'friendship'},
    'Work & Money' => {'work & money', 'work & school', 'financial wellness'},
    'Faith' => {'faith'},
    'Life Changes & Growth' => {'life changes & growth', 'life changes', 'life & growth', 'personal growth'},
    'Health & Self-Care' => {'health & self-care', 'health and fitness'},
    'Other' => {'something else', 'other', 'practical help'},
    _ => <String>{},
  };
  final communityIds = switch (topic) {
    'Men' => {'men'},
    'Women' => {'women'},
    'Relationships & Dating' => {'relationships'},
    'Family & Parenting' => {'moms', 'admin_rnovgveygzcq6bp2psds', 'caregivers'},
    'Mental Wellness' => {'wellness', 'grief'},
    'Friendship' => {'friendship'},
    'Work & Money' => {'career', 'love'},
    'Faith' => {'faith'},
    'Life Changes & Growth' => {'personal_growth', 'new_beginnings'},
    'Health & Self-Care' => {'wellness'},
    _ => <String>{},
  };
  final communityNames = switch (topic) {
    'Men' => {'men'},
    'Women' => {'women'},
    'Relationships & Dating' => {'relationships'},
    'Family & Parenting' => {'moms', 'dads', 'caregivers', 'caring for loved ones'},
    'Mental Wellness' => {'wellness', 'grief & healing'},
    'Friendship' => {'friendship'},
    'Work & Money' => {'career & purpose', 'financial wellness'},
    'Faith' => {'faith'},
    'Life Changes & Growth' => {'personal growth', 'new beginnings'},
    'Health & Self-Care' => {'wellness'},
    _ => <String>{},
  };
  return categories.contains(subject) ||
      (id != null && communityIds.contains(id)) ||
      (name != null && communityNames.contains(name));
}
