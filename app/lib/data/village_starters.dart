/// Original editorial prompts. These are invitations to share, never fake member posts.
class VillageStarter {
  const VillageStarter(this.category, this.question);
  final String category;
  final String question;
}

const villageStarters = <VillageStarter>[
  VillageStarter("Relationships & Dating", "What makes you feel genuinely heard during a disagreement?"),
  VillageStarter("Relationships & Dating", "How do you rebuild trust after a small promise is broken?"),
  VillageStarter("Relationships & Dating", "What does healthy communication look like when life gets busy?"),
  VillageStarter("Family & Parenting", "What is one parenting lesson you wish someone had shared with you?"),
  VillageStarter("Family & Parenting", "How do you make time for yourself while caring for family?"),
  VillageStarter("Family & Parenting", "What traditions help your family feel connected?"),
  VillageStarter("Mental Wellness", "What helps you feel grounded on an overwhelming day?"),
  VillageStarter("Mental Wellness", "How do you ask for support when you are used to handling everything alone?"),
  VillageStarter("Mental Wellness", "What is one small boundary that protects your peace?"),
  VillageStarter("Friendship", "How do you make new friends as an adult?"),
  VillageStarter("Friendship", "What helps a friendship survive a major life change?"),
  VillageStarter("Friendship", "How do you handle feeling left out of a friend group?"),
  VillageStarter("Work & Money", "What would you tell someone who feels stuck at work?"),
  VillageStarter("Work & Money", "How do you start a budget when your income changes each month?"),
  VillageStarter("Work & Money", "What helped you feel more confident asking for a raise?"),
  VillageStarter("Life Changes & Growth", "What are you learning to do differently in this season of life?"),
  VillageStarter("Life Changes & Growth", "How do you decide when it is time for a fresh start?"),
  VillageStarter("Life Changes & Growth", "What small habit has made the biggest difference for you?"),
  VillageStarter("Health & Self-Care", "What does realistic self-care look like during a busy week?"),
  VillageStarter("Health & Self-Care", "How do you make movement feel enjoyable?"),
  VillageStarter("Health & Self-Care", "What helps you remember to rest before you burn out?"),
  VillageStarter("Faith", "What practices help you stay hopeful during uncertain times?"),
  VillageStarter("Faith", "How has your understanding of faith changed over time?"),
  VillageStarter("Faith", "What does community support look like in your faith journey?"),
  VillageStarter("Men", "What would make it easier for men to ask for support?"),
  VillageStarter("Men", "How do you keep friendships strong when everyone is busy?"),
  VillageStarter("Men", "What advice would you give a man starting a new chapter?"),
  VillageStarter("Women", "What helps you feel supported by other women?"),
  VillageStarter("Women", "How do you set boundaries without feeling guilty?"),
  VillageStarter("Women", "What advice would you give your younger self about confidence?"),
  VillageStarter("Other", "What is one question you wish you could ask the Village?"),
  VillageStarter("Other", "What kind of support would make this week easier?"),
  VillageStarter("Other", "What is a small win you want to celebrate today?"),
];


/// The selected topic gets its own prompts. All Topics gets three distinct
/// categories and rotates through the full topic bank over successive days.
List<VillageStarter> villageStartersForTopic(String topic, DateTime date) {
  final day = date.toUtc().millisecondsSinceEpoch ~/
      Duration.millisecondsPerDay;
  if (topic != 'All Topics') {
    final matching = villageStarters.where((s) => s.category == topic).toList();
    if (matching.isEmpty) return const [];
    final offset = day % matching.length;
    return [...matching.skip(offset), ...matching.take(offset)].take(3).toList();
  }
  final groups = <String, List<VillageStarter>>{};
  for (final starter in villageStarters) {
    groups.putIfAbsent(starter.category, () => []).add(starter);
  }
  if (groups.isEmpty) return const [];
  final categories = groups.values.toList();
  final offset = (day * 3) % categories.length;
  return [
    for (var i = 0; i < 3 && i < categories.length; i++)
      categories[(offset + i) % categories.length][
        (day ~/ categories.length) %
            categories[(offset + i) % categories.length].length
      ],
  ];
}
