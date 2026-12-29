import 'package:flutter/material.dart';

const villageConversationTypes = <(String, IconData)>[
  ('Am I Wrong?', Icons.balance_rounded),
  ('Dear Diary', Icons.menu_book_outlined),
  ('Ask for Advice', Icons.chat_bubble_outline_rounded),
  ('Just Venting', Icons.cloud_outlined),
  ('Celebrate with Me', Icons.celebration_outlined),
  ('Everyday Life', Icons.coffee_outlined),
  ('I Need Support', Icons.favorite_border_rounded),
  ('Let’s Discuss', Icons.groups_outlined),
];

const villageResponsePreferences = <(String, String)>[
  ('Advice / different perspectives', 'Advice'),
  ('Someone to listen', 'Listening'),
  ('Encouragement', 'Encouragement'),
  ('An honest opinion', 'Honest opinion'),
  ('Shared experiences', 'Shared experiences'),
  ('No advice, just letting it out', 'No advice'),
];

/// Only the selected public, curated communities are advertised here. A post
/// in The Village is public to signed-in members, never a private group post.
const villagePublicDestinations = <String, String>{
  'women': 'Women',
  'men': 'Men',
  'moms': 'Moms',
  'admin_RnOvgVEYgZCq6bp2PSds': 'Dads',
  'love': 'Financial Wellness',
  'wellness': 'Wellness',
  'caregivers': 'Caring for Loved Ones',
  'personal_growth': 'Personal Growth',
};
