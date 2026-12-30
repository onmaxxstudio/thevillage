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

const lifeTogetherId = 'life_together';
const lifeTogetherCover = 'https://askthevillage.app/community-covers/life-together.webp';
const villageCommunities = <VillageCommunity>[
    VillageCommunity('men', 'Men', 'Honest advice about relationships, fatherhood, purpose, friendship, pressure, and emotional wellbeing.', 'Men', 'https://mln3bxmeodme.i.optimole.com/cb:1pY8.fd30/w:800/h:800/q:mauto/f:best/https://blackmensbrotherhood.com/wp-content/uploads/2024/03/Group-of-black-men-unity-together.png'),
    VillageCommunity('relationships', 'Relationships', 'For the conversations you cannot always have with people you know.', 'Relationships', 'https://images.unsplash.com/photo-1516589178581-6cd7833ae3b2?auto=format&fit=crop&w=1200&q=85'),
    VillageCommunity('women', 'Women', 'Support, perspective, and connection through every season of womanhood.', 'Life & Growth', 'https://static.vecteezy.com/system/resources/previews/075/686/275/non_2x/a-group-of-beautiful-black-women-smiling-free-photo.jpg'),
    VillageCommunity('moms', 'Moms', 'Real talk and practical support for motherhood.', 'Parenting', 'https://askthevillage.app/community-covers/moms-20261226.jpg'),
    VillageCommunity(lifeTogetherId, 'Life Together', 'Find a journey partner or a small group to work toward a shared goal.', 'Life & Growth', lifeTogetherCover),
    VillageCommunity('friendship', 'Friendship', 'Navigate closeness, change, conflict, and connection.', 'Friendship', 'https://images.unsplash.com/photo-1529156069898-49953e39b3ac?auto=format&fit=crop&w=1200&q=85'),
    VillageCommunity('faith', 'Faith', 'A welcoming space for prayer, encouragement, spiritual growth, and walking through life together.', 'Faith', 'https://images.unsplash.com/photo-1447069387593-a5de0862481e?auto=format&fit=crop&w=1200&q=85'),
    VillageCommunity('wellness', 'Wellness', 'Support for mental and physical health, fitness, self-care, and healthy habits.', 'Mental Health', 'https://images.unsplash.com/photo-1506126613408-eca07ce68773?auto=format&fit=crop&w=1200&q=85'),
    VillageCommunity('career', 'Career & Purpose', 'Work, confidence, growth, and your next move.', 'Work & School', 'https://images.unsplash.com/photo-1521737711867-e3b97375f902?auto=format&fit=crop&w=1200&q=85'),
    VillageCommunity('grief', 'Grief & Healing', 'A softer place for loss, remembrance, and healing.', 'Grief', 'https://images.unsplash.com/photo-1500530855697-b586d89ba3ee?auto=format&fit=crop&w=1200&q=85'),
    VillageCommunity('new_beginnings', 'New Beginnings', 'Moves, endings, transitions, and fresh starts.', 'Life & Growth', 'https://images.unsplash.com/photo-1500534623283-312aade485b7?auto=format&fit=crop&w=1200&q=85'),
    VillageCommunity('personal_growth', 'Personal Growth', 'A space to discover yourself, build confidence, and grow through every season of life.', 'Life & Growth', 'https://askthevillage.app/community-covers/personal-growth-illustration-20261227.jpg'),
    VillageCommunity('caregivers', caringForLovedOnesName, caringForLovedOnesDescription, 'Practical help', 'https://askthevillage.app/community-covers/caring-for-loved-ones-20261227.webp'),
  ];


/// Short, community-specific messages for the featured carousel.
const communityCarouselTaglines = <String, String>{
  'men': 'HONEST TALK. REAL SUPPORT.',
  'women': 'SISTERHOOD IN EVERY SEASON',
  'relationships': 'LOVE WITH INTENTION',
  'moms': 'MOTHERHOOD, NOT ALONE',
  'admin_RnOvgVEYgZCq6bp2PSds': 'FATHERHOOD WITH PURPOSE',
  'friendship': 'BUILD LASTING FRIENDSHIPS',
  lifeTogetherId: 'FIND YOUR PEOPLE. GROW.',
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
  'relationships', 'friendship', lifeTogetherId,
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

/// Curated draft prompts for every directory community. They are suggestions,
/// never automatic posts or messages attributed to members.
const communityStarterQuestions = <String, List<String>>{
  'men': ['How do you handle the pressure to always appear strong?', 'How have you built honest friendships with other men as an adult?', 'What has helped you become a more present father or partner?'],
  'women': ['What is one expectation you are learning to let go of?', 'How do you make room for friendships in a busy season?', 'What kind of support makes you feel seen?'],
  'moms': ['What is one thing you wish more people understood about motherhood?', 'How do you handle a day when everything feels overwhelming?', 'What small routine has made family life easier?'],
  'admin_RnOvgVEYgZCq6bp2PSds': ['What is one lesson fatherhood has taught you about patience?', 'How do you stay connected with your children when life gets busy?', 'What support would make being a dad feel less lonely?'],
  'relationships': ['What helps you feel heard during a disagreement?', 'How do you make time for connection when schedules are busy?', 'What does a useful apology sound like to you?'],
  lifeTogetherId: ['What goal would you love to work toward with someone?', 'What kind of accountability would help you stay consistent?', 'Would you prefer a partner or a small group for your next journey?'],
  'friendship': ['What helps you maintain friendships when life changes?', 'How do you make a new friend as an adult?', 'What does a dependable friendship look like to you?'],
  'wellness': ['What small habit helps you feel grounded?', 'What does rest look like when your schedule is full?', 'How do you find movement you actually enjoy?'],
  'personal_growth': ['What is one belief about yourself you are ready to reconsider?', 'What would you try if you did not need to be perfect?', 'What small promise to yourself do you want to keep?'],
  'career': ['What helped you speak up for yourself at work?', 'What skill would you like to build next?', 'How do you make sense of a career change?'],
  'love': ['What budgeting habit has made your week less stressful?', 'What is one money lesson you wish you had learned earlier?', 'How do you talk about financial goals with loved ones?'],
  'faith': ['What practice helps you reconnect with your faith?', 'What has helped you hold on to hope?', 'How do you make time for reflection in a busy week?'],
  'grief': ['What kind of support feels comforting during grief?', 'What helps you give yourself permission to rest?', 'Is there a small ritual that brings you comfort?'],
  'new_beginnings': ['What is one thing you are looking forward to in this new season?', 'How do you cope with uncertainty during a transition?', 'What helped you feel at home after a big change?'],
  'caregivers': ['What kind of help would make caregiving easier this week?', 'How do you ask for a break when someone relies on you?', 'What is one thing you wish your support network understood?'],
};

List<String> availableCommunityStarters(String communityId, Iterable<String> postedQuestions) {
  final posted = postedQuestions.map((q) => q.trim().toLowerCase()).toSet();
  final suggestions = communityStarterQuestions[communityId] ?? const [
    'What brought you to this community?',
    'What is one thing you would like support with right now?',
    'What have you learned that might help someone here?',
  ];
  return suggestions.where((q) => !posted.contains(q.trim().toLowerCase())).toList();
}
