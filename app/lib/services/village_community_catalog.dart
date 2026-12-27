class VillageCommunity {
  const VillageCommunity(this.id, this.name, this.description, this.category, this.imageUrl);
  final String id;
  final String name;
  final String description;
  final String category;
  final String imageUrl;
}

const caringForLovedOnesName = 'Caring for Loved Ones';
const caringForLovedOnesDescription = 'A supportive space for those caring for aging parents, ill family members or loved ones with additional needs. Because the people who care for others need care, too.';

/// Display historical posts from this community under its current name.
String? currentCommunityName(String? id, String? name) {
  if (id == 'caregivers' ||
      ((id == null || id.isEmpty) && name?.trim().toLowerCase() == 'caregivers')) {
    return caringForLovedOnesName;
  }
  return name;
}

const villageCommunities = <VillageCommunity>[
    VillageCommunity('men', 'Men', 'Honest advice about relationships, fatherhood, purpose, friendship, pressure, and emotional wellbeing.', 'Men', 'https://mln3bxmeodme.i.optimole.com/cb:1pY8.fd30/w:800/h:800/q:mauto/f:best/https://blackmensbrotherhood.com/wp-content/uploads/2024/03/Group-of-black-men-unity-together.png'),
    VillageCommunity('relationships', 'Relationships', 'For the conversations you cannot always have with people you know.', 'Relationships', 'https://images.unsplash.com/photo-1516589178581-6cd7833ae3b2?auto=format&fit=crop&w=1200&q=85'),
    VillageCommunity('women', 'Women', 'Support, perspective, and connection through every season of womanhood.', 'Life & Growth', 'https://static.vecteezy.com/system/resources/previews/075/686/275/non_2x/a-group-of-beautiful-black-women-smiling-free-photo.jpg'),
    VillageCommunity('moms', 'Moms', 'Real talk and practical support for motherhood.', 'Parenting', 'https://askthevillage.app/community-covers/moms-20261226.jpg'),
    VillageCommunity('friendship', 'Friendship', 'Navigate closeness, change, conflict, and connection.', 'Friendship', 'https://images.unsplash.com/photo-1529156069898-49953e39b3ac?auto=format&fit=crop&w=1200&q=85'),
    VillageCommunity('faith', 'Faith', 'A welcoming space for prayer, encouragement, spiritual growth, and walking through life together.', 'Faith', 'https://images.unsplash.com/photo-1447069387593-a5de0862481e?auto=format&fit=crop&w=1200&q=85'),
    VillageCommunity('wellness', 'Wellness', 'Support for mental and physical health, fitness, self-care, and healthy habits.', 'Mental Health', 'https://images.unsplash.com/photo-1506126613408-eca07ce68773?auto=format&fit=crop&w=1200&q=85'),
    VillageCommunity('career', 'Career & Purpose', 'Work, confidence, growth, and your next move.', 'Work & School', 'https://images.unsplash.com/photo-1521737711867-e3b97375f902?auto=format&fit=crop&w=1200&q=85'),
    VillageCommunity('grief', 'Grief & Healing', 'A softer place for loss, remembrance, and healing.', 'Grief', 'https://images.unsplash.com/photo-1500530855697-b586d89ba3ee?auto=format&fit=crop&w=1200&q=85'),
    VillageCommunity('new_beginnings', 'New Beginnings', 'Moves, endings, transitions, and fresh starts.', 'Life & Growth', 'https://images.unsplash.com/photo-1500534623283-312aade485b7?auto=format&fit=crop&w=1200&q=85'),
    VillageCommunity('personal_growth', 'Personal Growth', 'A space to discover yourself, build confidence, and grow through every season of life.', 'Life & Growth', 'https://askthevillage.app/community-covers/personal-growth-illustration-20261227.jpg'),
    VillageCommunity('caregivers', caringForLovedOnesName, caringForLovedOnesDescription, 'Practical help', 'https://images.unsplash.com/photo-1559839734-2b71ea197ec2?auto=format&fit=crop&w=1200&q=85'),
  ];


/// Short, community-specific messages for the featured carousel.
const communityCarouselTaglines = <String, String>{
  'men': 'HONEST TALK. REAL SUPPORT.',
  'women': 'SISTERHOOD IN EVERY SEASON',
  'relationships': 'LOVE WITH INTENTION',
  'moms': 'MOTHERHOOD, NOT ALONE',
  'admin_RnOvgVEYgZCq6bp2PSds': 'FATHERHOOD WITH PURPOSE',
  'friendship': 'BUILD LASTING FRIENDSHIPS',
  'wellness': 'NOURISH MIND AND BODY',
  'personal_growth': 'BECOMING YOUR BEST SELF',
  'career': 'FIND WORK WITH PURPOSE',
  'love': 'MAKE PEACE WITH MONEY',
  'faith': 'WALK BY FAITH',
  'grief': 'HEAL AT YOUR OWN PACE',
  'new_beginnings': 'YOUR NEXT CHAPTER AWAITS',
  'caregivers': 'CARE FOR THE CAREGIVER',
};

String communityCarouselTagline(VillageCommunity community) {
  final curated = communityCarouselTaglines[community.id];
  if (curated != null) return curated;
  final summary = community.description.trim();
  if (summary.isNotEmpty && summary.length <= 42) return summary.toUpperCase();
  return 'CONNECT THROUGH ${community.name.toUpperCase()}';
}

/// Default Browse All order. Related communities sit next to one another.
/// The Dads and Financial Wellness records retain their original IDs.
const communityDirectoryOrder = <String>[
  'women', 'men',
  'moms', 'admin_RnOvgVEYgZCq6bp2PSds',
  'relationships', 'friendship',
  'wellness', 'personal_growth',
  'career', 'love',
  'faith', 'grief',
  'new_beginnings', 'caregivers',
];

List<VillageCommunity> orderCommunityDirectory(
  List<VillageCommunity> communities, {
  List<String> extraOrder = const [],
}) {
  final order = {...communityDirectoryOrder, ...extraOrder};
  return [
    for (final id in order)
      ...communities.where((community) => community.id == id),
    ...communities.where((community) => !order.contains(community.id)),
  ];
}
