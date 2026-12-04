diff --git a/app/lib/widgets/monthly_focus_screen.dart b/app/lib/widgets/monthly_focus_screen.dart
index c5d64a9..cf807ed 100644
--- a/app/lib/widgets/monthly_focus_screen.dart
+++ b/app/lib/widgets/monthly_focus_screen.dart
@@ -479,13 +479,6 @@ class _MonthlyFocusScreenState extends State<MonthlyFocusScreen> {
             ],
             Text(weeks[i].intention, style: const TextStyle(color: ink, height: 1.45)),
             const SizedBox(height: 12),
-            if (!_authorized && widget.onMembership != null)
-              FilledButton.icon(
-                key: const ValueKey('monthly-focus-join-button'),
-                onPressed: widget.onMembership,
-                icon: const Icon(Icons.workspace_premium_outlined),
-                label: const Text('Join Village Plus'),
-              ),
             Text(lessonTeaching[i], style: const TextStyle(color: ink, height: 1.5)),
             const SizedBox(height: 12),
             Text(lessonExamples[i], style: const TextStyle(color: green,
@@ -618,6 +611,15 @@ class _MonthlyFocusScreenState extends State<MonthlyFocusScreen> {
             icon: const Icon(Icons.menu_book_outlined),
             label: const Text('Preview Monthly Focus'),
           ),
+          if (widget.onMembership != null) ...[
+            const SizedBox(height: 12),
+            FilledButton.icon(
+              key: const ValueKey('monthly-focus-join-button'),
+              onPressed: widget.onMembership,
+              icon: const Icon(Icons.workspace_premium_outlined),
+              label: const Text('Join Village Plus'),
+            ),
+          ],
           const SizedBox(height: 8),
           const Text('See the C.A.R.E. overview. The lessons and saved reflections require Village Plus.',
             textAlign: TextAlign.center),
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../services/village_plus_access.dart';

class MonthlyFocusScreen extends StatefulWidget {
  const MonthlyFocusScreen({super.key, this.membershipVerifier, this.onMembership});

  final Future<bool> Function()? membershipVerifier;
  final VoidCallback? onMembership;

  @override
  State<MonthlyFocusScreen> createState() => _MonthlyFocusScreenState();
}

class _MonthlyFocusScreenState extends State<MonthlyFocusScreen> {
  // Add each published month here with its own immutable lessons before release.
  static const publishedMonth = '2026-11';
  static const green = Color(0xFF003B23);
  static const cream = Color(0xFFFFFAF1);
  static const gold = Color(0xFFE6C579);
  static const pale = Color(0xFFFFF4DF);
  static const weeks = <({
    String title,
    String intention,
    String activity,
    String journal,
    String thought,
  })>[
    (
      title: 'Notice your limits',
      intention: 'Understand where your energy is going.',
      activity: 'For three days, notice one moment when you say yes but mean no. Write down what you felt in your body and what you needed.',
      journal: 'Where in my life do I feel stretched thin? What am I afraid might happen if I ask for space?',
      thought: 'A boundary begins with noticing, before you have to explain anything to anyone.',
    ),
    (
      title: 'Name what you need',
      intention: 'Turn an uneasy feeling into a clear request.',
      activity: 'Choose one small limit. Practice saying: “I can do __, but I cannot do __.” Say it aloud, then try it in a low-pressure moment.',
      journal: 'Which needs have I been minimizing? What would it sound like to state one of them kindly and clearly?',
      thought: 'Can I allow someone to be disappointed without deciding I did something wrong?',
    ),
    (
      title: 'Hold your boundary',
      intention: 'Make room for discomfort without abandoning yourself.',
      activity: 'Use your boundary once this week. If you feel pressured, pause and repeat your answer without adding a long explanation.',
      journal: 'What happened when I held my limit? What felt hard, and what helped me stay grounded?',
      thought: 'Consistency is a practice. One difficult conversation does not define my progress.',
    ),
    (
      title: 'Build a gentler rhythm',
      intention: 'Keep what supports you beyond this month.',
      activity: 'Pick one boundary to carry forward. Put a reminder on your calendar to check how it is working in two weeks.',
      journal: 'What changed in my energy, relationships, or self-trust? Which limit needs adjusting?',
      thought: 'What would caring for myself look like if I made it a regular part of my life?',
    ),
  ];

  final _entries = List.generate(4, (_) => TextEditingController());
  final _scrollController = ScrollController();
  final _completed = <int>{};
  final _journalSaved = <int>{};
  final _practice = List.generate(4, (_) => <int>{});
  final _saving = <int>{};
  int? _savedWeek;
  int _selectedWeek = 0;
  bool _lessonExpanded = false;
  bool _loading = true;
  bool _authorized = false;
  bool _preview = false;
  bool _checkingAccess = true;
  String? _error;

  String _monthKey = publishedMonth;

  DocumentReference<Map<String, dynamic>>? get _record {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return null;
    return FirebaseFirestore.instance.collection('users').doc(uid)
      .collection('monthlyFocus').doc(_monthKey);
  }

  @override
  void initState() {
    super.initState();
    _checkAccess();
  }

  Future<void> _checkAccess() async {
    try {
      final authorized = widget.membershipVerifier != null
          ? await widget.membershipVerifier!()
          : await currentUserHasVillagePlusAccess();
      if (!mounted) return;
      setState(() { _authorized = authorized; _checkingAccess = false; });
      if (authorized) await _load();
    } catch (_) {
      if (mounted) setState(() { _checkingAccess = false; _error = 'Membership could not be verified. Please retry.'; });
    }
  }

  Future<void> _load() async {
    try {
      final snapshot = await _record?.get();
      final data = snapshot?.data() ?? {};
      if (!mounted) return;
      for (var i = 0; i < 4; i++) {
        _entries[i].text = (data['journal${i + 1}'] as String?) ?? '';
      }
      final completed = (data['completedWeeks'] as List<dynamic>?) ?? [];
      final saved = (data['journalSavedWeeks'] as List<dynamic>?) ?? [];
      final practices = List.generate(4, (i) =>
        ((data['practice${i + 1}'] as List<dynamic>?) ?? [])
          .whereType<int>().where((n) => n >= 0 && n < 4).toSet());
      setState(() {
        _completed.addAll(completed.whereType<int>().where((n) => n >= 1 && n <= 4));
        _journalSaved.addAll(saved.whereType<int>().where((n) => n >= 1 && n <= 4));
        for (var i = 0; i < 4; i++) {
          _practice[i]..clear()..addAll(practices[i]);
          // Entries saved before activity tracking were introduced still count.
          if (_entries[i].text.trim().isNotEmpty) _journalSaved.add(i + 1);
        }
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() {
        _error = 'Your saved reflections could not be loaded. Please try again.';
        _loading = false;
      });
    }
  }

  int get _activityCount => List.generate(4, (i) => _completed.contains(i + 1)
    ? 5 : _practice[i].length + (_journalSaved.contains(i + 1) ? 1 : 0))
      .fold(0, (sum, count) => sum + count);

  Future<void> _togglePractice(int week, int item, bool checked) async {
    if (_saving.contains(week)) return;
    final actions = _practice[week - 1];
    setState(() {
      if (checked) { actions.add(item); } else { actions.remove(item); }
      _error = null;
    });
    if (!_authorized) return; // Preview progress lasts only until this page closes.
    final nextCompleted = {..._completed};
    if (actions.length == 4 && _journalSaved.contains(week)) {
      nextCompleted.add(week);
    } else {
      nextCompleted.remove(week);
    }
    final record = _record;
    if (record == null) {
      setState(() {
        if (checked) { actions.remove(item); } else { actions.add(item); }
        _error = 'Sign in to save your progress.';
      });
      return;
    }
    setState(() => _saving.add(week));
    try {
      await record.set({
        'topic': 'Building Boundaries',
        'completedWeeks': nextCompleted.toList()..sort(),
        'practice$week': actions.toList()..sort(),
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
      if (mounted) setState(() => _completed..clear()..addAll(nextCompleted));
    } catch (_) {
      if (mounted) setState(() {
        if (checked) { actions.remove(item); } else { actions.add(item); }
        _error = 'Practice could not be saved. Please try again.';
      });
    } finally {
      if (mounted) setState(() => _saving.remove(week));
    }
  }

  Future<void> _save(int week) async {
    final record = _record;
    if (record == null) {
      setState(() => _error = 'Sign in with Village Plus to save your private reflections.');
      return;
    }
    setState(() { _saving.add(week); _savedWeek = null; _error = null; });
    try {
      final entry = _entries[week - 1].text.trim();
      final nextSaved = {..._journalSaved};
      if (entry.isEmpty) { nextSaved.remove(week); } else { nextSaved.add(week); }
      final nextCompleted = {..._completed};
      if (_practice[week - 1].length == 4 && entry.isNotEmpty) {
        nextCompleted.add(week);
      } else {
        nextCompleted.remove(week);
      }
      await record.set({
        'topic': 'Building Boundaries',
        'journal$week': entry,
        'journalSavedWeeks': nextSaved.toList()..sort(),
        'completedWeeks': nextCompleted.toList()..sort(),
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
      if (mounted) setState(() {
        _journalSaved..clear()..addAll(nextSaved);
        _completed..clear()..addAll(nextCompleted);
        _savedWeek = week;
      });
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not save. Check your connection and try again.');
    } finally {
      if (mounted) setState(() => _saving.remove(week));
    }
  }

  @override
  void dispose() {
    for (final controller in _entries) { controller.dispose(); }
    _scrollController.dispose();
    super.dispose();
  }

  static const ink = Color(0xFF133B29);
  static const border = Color(0xFFE0D4BC);
  static const softGreen = Color(0xFFE6EBD5);
  int _section = 0;

  Widget _heading(String value, {double size = 26}) => Text(value,
    style: TextStyle(fontFamily: 'VillagePlusDisplay', fontSize: size,
      fontWeight: FontWeight.bold, color: green, height: 1.15));

  Widget _panel(Widget child, {Color color = cream, EdgeInsets? padding}) => Container(
    width: double.infinity,
    padding: padding ?? const EdgeInsets.all(22),
    decoration: BoxDecoration(
      color: color, borderRadius: BorderRadius.circular(23),
      border: Border.all(color: border),
      boxShadow: const [BoxShadow(color: Color(0x160E3020), blurRadius: 12, offset: Offset(0, 4))]),
    child: child,
  );

  Widget _feature(IconData icon, String title, String subtitle) => Expanded(child: Column(children: [
    Container(width: 56, height: 56,
      decoration: BoxDecoration(color: pale, shape: BoxShape.circle, border: Border.all(color: gold)),
      child: Icon(icon, size: 30, color: green)),
    const SizedBox(height: 6),
    _heading(title, size: 20),
    Text(subtitle, textAlign: TextAlign.center, style: const TextStyle(color: ink, fontSize: 13)),
  ]));

  Widget _heroCopy(bool wide) => Padding(
    padding: const EdgeInsets.all(26),
    child: Column(mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text('VILLAGE PLUS  •  MONTHLY FOCUS', style: TextStyle(color: ink,
        fontWeight: FontWeight.w600, letterSpacing: 1.1, fontSize: 13)),
      const SizedBox(height: 8),
      SizedBox(width: double.infinity, child: FittedBox(
        fit: BoxFit.scaleDown, alignment: Alignment.centerLeft,
        child: Text('Building Boundaries', maxLines: 1, softWrap: false,
          style: TextStyle(fontFamily: 'VillagePlusDisplay', fontWeight: FontWeight.bold,
            fontSize: wide ? 42 : 34, color: green, height: 1.15)))),
      Container(margin: const EdgeInsets.symmetric(vertical: 9), width: 130, height: 4,
        decoration: BoxDecoration(color: gold, borderRadius: BorderRadius.circular(8))),
      const Text('A month of clarity, courage, and consistency. Learn to set, speak, and maintain healthy boundaries that protect your energy and keep you connected to what matters.',
        style: TextStyle(color: ink, height: 1.45, fontSize: 15)),
    ]),
  );

  Widget _hero(bool wide) => Container(
    decoration: BoxDecoration(color: cream, borderRadius: BorderRadius.circular(22)),
    clipBehavior: Clip.antiAlias,
    child: wide ? Row(children: [
      Expanded(child: _heroCopy(true)),
      Expanded(child: Image.asset('assets/images/monthly_focus_hero.jpg',
        height: 340, fit: BoxFit.cover)),
    ]) : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _heroCopy(false),
      Image.asset('assets/images/monthly_focus_hero.jpg', height: 140, fit: BoxFit.cover),
    ]),
  );

  Widget _focusCard() => _panel(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    _heading('This Month’s Focus'),
    const SizedBox(height: 16),
    Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Icon(Icons.spa_outlined, color: Color(0xFFB58B32), size: 42),
      const SizedBox(width: 15),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _heading('What is a Boundary?', size: 21),
        const SizedBox(height: 5),
        const Text('A clear limit around what you can do, accept, or share. It protects your time, energy, values, and peace — and helps you stay connected to what matters most.',
          style: TextStyle(color: ink, height: 1.45)),
      ])),
    ]),
    if (_section == 3) ...[
      const SizedBox(height: 12),
      const Text('A boundary describes your own actions; it does not control someone else’s response.',
        style: TextStyle(color: ink, height: 1.4)),
    ],
  ]));

  Widget _progressCard() {
    final progress = _activityCount / 20;
    return _panel(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text('Your Monthly Progress', style: TextStyle(
        fontFamily: 'VillagePlusDisplay', fontSize: 25,
        fontWeight: FontWeight.bold, color: cream)),
      const SizedBox(height: 4),
      Text('$_activityCount of 20 actions complete${_authorized ? '' : ' · preview only'}',
        style: const TextStyle(color: cream, fontSize: 13)),
      const SizedBox(height: 16),
      Row(children: [
        SizedBox(width: 112, height: 112, child: Stack(alignment: Alignment.center, children: [
          SizedBox.expand(child: CircularProgressIndicator(value: progress, strokeWidth: 11,
            backgroundColor: const Color(0xFF587C56), color: gold, strokeCap: StrokeCap.round)),
          Text('${(progress * 100).round()}%', style: const TextStyle(color: cream, fontSize: 25, fontWeight: FontWeight.bold)),
        ])),
        const SizedBox(width: 22),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (var i = 1; i <= 4; i++) Padding(padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(children: [
              Icon(_completed.contains(i) ? Icons.check_circle : Icons.radio_button_unchecked,
                color: _completed.contains(i) ? gold : cream, size: 21),
              const SizedBox(width: 9),
              Flexible(child: Text('Lesson $i · ${_completed.contains(i) ? 5 : _practice[i - 1].length + (_journalSaved.contains(i) ? 1 : 0)}/5',
                style: const TextStyle(color: cream))),
            ])),
        ])),
      ]),
    ]), color: green);
  }

  static const lessonWords = ['Check in', 'Ask clearly', 'Reinforce', 'Evolve'];
  static const lessonLetters = ['C', 'A', 'R', 'E'];
  static const lessonDescriptions = [
    'Notice where your energy and limits need attention.',
    'Put your needs into clear, kind words.',
    'Practice holding a limit when it feels uncomfortable.',
    'Adjust your boundaries as you grow.',
  ];

  static const lessonTeaching = [
    'Notice the signals that a limit may be needed: resentment, exhaustion, dread, or agreeing too quickly. These feelings are information, not a verdict. Pause and ask what you have capacity for before you commit.',
    'A clear boundary says what you can do and what you will do if a limit is crossed. Keep the words short and specific. You can be warm and firm at the same time; an explanation is optional.',
    'People may need time to adjust to a new limit. Discomfort does not mean your boundary is wrong. Repeat it calmly, follow through on the action within your control, and seek support if a conversation feels unsafe.',
    'A useful boundary can change as your needs and circumstances change. Review what gave you more peace, what felt too rigid, and where you need support. Progress is in practicing, adjusting, and trying again.',
  ];
  static const lessonExamples = [
    'Example: “I need to check my schedule before I say yes.”',
    'Example: “I can talk tonight for 20 minutes, then I need to rest.”',
    'Example: “If the conversation becomes insulting, I will pause it and come back later.”',
    'Example: “That limit helped last month; I need a different arrangement now.”',
  ];
  static const extraPrompts = <List<String>>[
    [
      'When do I feel most drained after saying yes?',
      'What sensations or emotions tell me I need a pause?',
      'Whose expectations am I carrying as if they are my responsibility?',
      'What is one small limit I could notice without changing anything yet?',
    ],
    [
      'What do I need more of: time, privacy, respect, help, or rest?',
      'What sentence could state that need without apologizing for it?',
      'Which part of my request is within my control?',
      'What fear comes up when I imagine saying it out loud?',
    ],
    [
      'How did I feel before, during, and after I held my limit?',
      'What reaction from someone else was hardest for me to tolerate?',
      'What can I say if I need to repeat my boundary?',
      'Who or what helps me stay grounded when a conversation is difficult?',
    ],
    [
      'Which boundary gave me more room to breathe this month?',
      'Where was I too rigid, or where do I need a firmer limit?',
      'What support would make this practice sustainable?',
      'What will I revisit in two weeks, and how will I know it is working?',
    ],
  ];

  Widget _careOverview() => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    _heading('C.A.R.E. at a glance', size: 28),
    const SizedBox(height: 6),
    Text(_authorized
      ? 'Four steps for building boundaries. Tap a letter below to open its lesson.'
      : 'Four steps for building boundaries. Join Village Plus to open each lesson.',
      style: const TextStyle(color: ink, height: 1.4)),
    const SizedBox(height: 20),
    Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (var i = 0; i < 4; i++) Expanded(
        child: Padding(
          key: ValueKey('care-overview-${i + 1}'),
          padding: const EdgeInsets.symmetric(horizontal: 2),
          child: Column(children: [
            Container(width: 54, height: 54,
              decoration: BoxDecoration(color: pale, shape: BoxShape.circle,
                border: Border.all(color: gold, width: 1.5)),
              child: Icon([Icons.menu_book_outlined, Icons.edit_outlined,
                Icons.track_changes, Icons.bar_chart][i], color: green, size: 28)),
            const SizedBox(height: 8),
            Text(lessonWords[i], maxLines: 2, textAlign: TextAlign.center,
              style: const TextStyle(fontFamily: 'VillagePlusDisplay',
                fontSize: 16, fontWeight: FontWeight.bold, color: green, height: 1.1)),
            const SizedBox(height: 4),
            Text(['Notice your limits', 'Speak your needs',
              'Hold your boundary', 'Grow with practice'][i],
              textAlign: TextAlign.center,
              style: const TextStyle(color: ink, fontSize: 11, height: 1.25)),
          ]),
        ),
      ),
    ]),
  ]);

  Widget _lessonPath() => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    SizedBox(width: double.infinity, child: FittedBox(
      fit: BoxFit.scaleDown, alignment: Alignment.centerLeft,
      child: Text('Explore the C.A.R.E. lessons', maxLines: 1, softWrap: false,
        style: const TextStyle(fontFamily: 'VillagePlusDisplay', fontSize: 28,
          fontWeight: FontWeight.bold, color: green, height: 1.15)))),
    const SizedBox(height: 5),
    Text(_authorized
      ? 'Tap each letter to explore its lesson. Move at your own pace.'
      : 'Lesson details are available with Village Plus.',
      style: const TextStyle(color: ink, height: 1.4)),
    const SizedBox(height: 16),
    for (var i = 0; i < weeks.length; i++) ...[
      Material(
        color: _authorized && _lessonExpanded && _selectedWeek == i ? softGreen : cream,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          key: ValueKey('monthly-focus-week-${i + 1}'),
          borderRadius: BorderRadius.circular(20),
          onTap: !_authorized ? null : () => setState(() {
            if (_selectedWeek == i && _lessonExpanded) {
              _lessonExpanded = false;
            } else {
              _selectedWeek = i;
              _lessonExpanded = true;
            }
          }),
          child: Container(
            padding: const EdgeInsets.all(15),
            decoration: BoxDecoration(border: Border.all(color: _authorized && _lessonExpanded && _selectedWeek == i ? gold : border),
              borderRadius: BorderRadius.circular(20)),
            child: Row(children: [
              Container(width: 54, height: 54, alignment: Alignment.center,
                decoration: const BoxDecoration(color: green, shape: BoxShape.circle),
                child: Text(lessonLetters[i], style: const TextStyle(color: cream,
                  fontFamily: 'VillagePlusDisplay', fontSize: 29, fontWeight: FontWeight.bold))),
              const SizedBox(width: 13),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _heading(lessonWords[i], size: 21),
                Text('Lesson ${i + 1} · ${lessonDescriptions[i]}',
                  style: const TextStyle(color: ink, height: 1.3, fontSize: 13)),
              ])),
              Icon(!_authorized ? Icons.lock_outline : _completed.contains(i + 1) ? Icons.check_circle :
                _lessonExpanded && _selectedWeek == i ? Icons.expand_less : Icons.expand_more, color: green),
            ]),
          ),
        ),
      ),
      if (_authorized && _lessonExpanded && _selectedWeek == i) Padding(
        padding: const EdgeInsets.fromLTRB(4, 12, 4, 20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _panel(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('LESSON ${i + 1} · ${lessonLetters[i]} IS FOR ${lessonWords[i].toUpperCase()}',
              style: const TextStyle(color: ink, fontWeight: FontWeight.bold, letterSpacing: 1)),
            const SizedBox(height: 10),
            _heading(weeks[i].title, size: 26),
            const SizedBox(height: 8),
            if (i == 0) ...[
              const Text('What is a boundary?', style: TextStyle(
                color: green, fontWeight: FontWeight.bold, fontSize: 17)),
              const SizedBox(height: 5),
              const Text('A boundary is a clear limit around what you can do, accept, or share. It protects your time, energy, values, and peace. It describes your own actions rather than controlling someone else’s response.',
                style: TextStyle(color: ink, height: 1.45)),
              const SizedBox(height: 12),
            ],
            Text(weeks[i].intention, style: const TextStyle(color: ink, height: 1.45)),
            const SizedBox(height: 12),
            if (!_authorized && widget.onMembership != null)
              FilledButton.icon(
                key: const ValueKey('monthly-focus-join-button'),
                onPressed: widget.onMembership,
                icon: const Icon(Icons.workspace_premium_outlined),
                label: const Text('Join Village Plus'),
              ),
            Text(lessonTeaching[i], style: const TextStyle(color: ink, height: 1.5)),
            const SizedBox(height: 12),
            Text(lessonExamples[i], style: const TextStyle(color: green,
              fontWeight: FontWeight.w600, height: 1.45)),
            const SizedBox(height: 12),
            Text(weeks[i].thought, style: const TextStyle(color: ink, height: 1.45)),
          ])),
          const SizedBox(height: 12),
          _practiceCard(),
          const SizedBox(height: 12),
          _journalCard(),
        ]),
      ),
      const SizedBox(height: 9),
    ],
  ]);

  Widget _journalCard() => _panel(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Row(children: [const Icon(Icons.menu_book_outlined, color: green), const SizedBox(width: 9),
      Expanded(child: _heading('Journal Reflection'))]),
    const SizedBox(height: 13),
    Text('Lesson ${_selectedWeek + 1}  •  Reflection prompts',
      style: const TextStyle(color: ink, fontSize: 17)),
    const SizedBox(height: 8),
    Container(width: double.infinity, padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(color: softGreen, borderRadius: BorderRadius.circular(13)),
      child: Text('“${weeks[_selectedWeek].journal}”',
        style: const TextStyle(fontStyle: FontStyle.italic, color: ink, height: 1.4))),
    const SizedBox(height: 12),
    for (var i = 0; i < extraPrompts[_selectedWeek].length; i++) Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text('${i + 2}. ${extraPrompts[_selectedWeek][i]}',
        style: const TextStyle(color: ink, height: 1.4))),
    const SizedBox(height: 8),
    const Text('Write about any prompts that speak to you. Village Plus entries are private.',
      style: TextStyle(color: ink, fontSize: 13)),
    const SizedBox(height: 12),
    TextField(key: ValueKey('monthly-focus-journal-${_selectedWeek + 1}'),
      controller: _entries[_selectedWeek], maxLength: 4000, minLines: 5, maxLines: 10,
      decoration: InputDecoration(hintText: 'Write your thoughts here...',
        filled: true, fillColor: cream, border: OutlineInputBorder(borderRadius: BorderRadius.circular(13)))),
    if (!_authorized) const Padding(
      padding: EdgeInsets.only(bottom: 8),
      child: Text('Preview only · Your draft and progress will disappear when you leave. Sign in with Village Plus to save.',
        style: TextStyle(color: ink, fontSize: 13)),
    ),
    if (_savedWeek == _selectedWeek + 1)
      const Text('Saved to your private journal.', style: TextStyle(color: green)),
    Align(alignment: Alignment.centerRight, child: Wrap(spacing: 8, runSpacing: 7, children: [
      OutlinedButton.icon(onPressed: !_authorized || _saving.isNotEmpty || _loading ? null : () => _save(_selectedWeek + 1),
        icon: const Icon(Icons.save_outlined),
        label: Text(_authorized ? 'Save Reflection' : 'Save requires Village Plus')),
      if (_authorized && _completed.contains(_selectedWeek + 1))
        const Chip(label: Text('Lesson complete')),
    ])),
  ]));

  Widget _practiceCard() => _panel(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Row(children: [const Icon(Icons.track_changes, color: green), const SizedBox(width: 8),
      Expanded(child: _heading('This Week’s Practice', size: 23))]),
    const SizedBox(height: 8),
    Text(weeks[_selectedWeek].activity, style: const TextStyle(color: ink, height: 1.4)),
    for (final (index, label) in <String>[
      'Notice when your boundary is tested.',
      'Write one clear boundary you need.',
      'Practice saying it with kindness.',
      'Reflect on how it felt and what you learned.',
    ].indexed) CheckboxListTile(
      dense: true, contentPadding: EdgeInsets.zero,
      value: _practice[_selectedWeek].contains(index),
      onChanged: _saving.contains(_selectedWeek + 1) ? null :
        (v) => _togglePractice(_selectedWeek + 1, index, v == true),
      title: Text(label, style: const TextStyle(color: ink, fontSize: 13)),
      controlAffinity: ListTileControlAffinity.leading,
      activeColor: green,
    ),
    if (!_authorized) const Text('Preview checks and progress reset when you leave this page.',
      style: TextStyle(fontSize: 12, color: ink)),
    if (_authorized) const Text('Each check saves automatically. Save a journal entry and complete all four checks to finish this lesson.',
      style: TextStyle(fontSize: 12, color: ink)),
  ]));

  Widget _insightCard() => _panel(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Row(children: [const Icon(Icons.lightbulb_outline, color: gold), const SizedBox(width: 8),
      Expanded(child: Text('Weekly Insight', style: TextStyle(fontFamily: 'VillagePlusDisplay',
        fontSize: 24, fontWeight: FontWeight.bold, color: cream)))]),
    const SizedBox(height: 14),
    Text('“${weeks[_selectedWeek].thought}”',
      style: const TextStyle(color: cream, fontSize: 17, height: 1.5)),
    const SizedBox(height: 12),
    Container(width: 110, height: 3, color: gold),
  ]), color: green);

  Widget _sectionTabs(bool wide) {
    const labels = ['My Journey', 'Weekly Plan', 'Journal Entries', 'Insights & Tools'];
    const icons = [Icons.menu_book_outlined, Icons.calendar_month_outlined,
      Icons.article_outlined, Icons.auto_awesome_outlined];
    return Wrap(spacing: 10, runSpacing: 9, children: [
      for (var i = 0; i < labels.length; i++) SizedBox(
        width: wide ? 220 : null,
        child: OutlinedButton.icon(onPressed: () => setState(() => _section = i),
          style: OutlinedButton.styleFrom(backgroundColor: _section == i ? green : pale,
            foregroundColor: _section == i ? cream : green,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
            side: BorderSide(color: _section == i ? gold : border)),
          icon: Icon(icons[i], size: 21), label: Text(labels[i])),
      ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    if (_checkingAccess) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    if (!_authorized && !_preview) return Scaffold(
      backgroundColor: cream,
      appBar: AppBar(title: const Text('Monthly Focus'), backgroundColor: cream),
      body: Center(child: Padding(padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.lock_outline, size: 42, color: green),
          const SizedBox(height: 14),
          const Text('Monthly Focus is included with Village Plus.',
            textAlign: TextAlign.center),
          if (_error != null) Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(_error!, textAlign: TextAlign.center)),
          const SizedBox(height: 24),
          FilledButton.icon(
            key: const ValueKey('monthly-focus-preview-button'),
            onPressed: () => setState(() { _preview = true; _loading = false; _error = null; }),
            icon: const Icon(Icons.menu_book_outlined),
            label: const Text('Preview Monthly Focus'),
          ),
          const SizedBox(height: 8),
          const Text('See the C.A.R.E. overview. The lessons and saved reflections require Village Plus.',
            textAlign: TextAlign.center),
          TextButton(onPressed: () { setState(() => _checkingAccess = true); _checkAccess(); },
            child: const Text('Check membership again')),
        ]))));
    return Scaffold(backgroundColor: cream,
      appBar: AppBar(title: Text('Monthly Focus', style: TextStyle(
          fontFamily: 'VillagePlusDisplay', fontWeight: FontWeight.bold, color: green)),
        centerTitle: true, backgroundColor: cream, foregroundColor: green,
        actions: [IconButton(tooltip: 'Past topics', onPressed: () {
          if (_scrollController.hasClients) {
            _scrollController.animateTo(_scrollController.position.maxScrollExtent,
              duration: const Duration(milliseconds: 350), curve: Curves.easeOut);
          }
        }, icon: const Icon(Icons.bookmark_border))]),
      body: LayoutBuilder(builder: (context, constraints) {
        final wide = constraints.maxWidth >= 780;
        Widget pair(Widget a, Widget b) => wide
          ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: a), const SizedBox(width: 16), Expanded(child: b)])
          : Column(children: [a, const SizedBox(height: 16), b]);
        return Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 1120),
          child: ListView(controller: _scrollController,
            padding: EdgeInsets.fromLTRB(wide ? 24 : 16, 6, wide ? 24 : 16, 42), children: [
            if (_preview && !_authorized) Padding(padding: const EdgeInsets.only(bottom: 12),
              child: _panel(const Text('Preview only · C.A.R.E. lessons and private journaling are available with Village Plus.',
                style: TextStyle(color: green)))),
            _careOverview(),
            const SizedBox(height: 14),
            _hero(wide),
            const SizedBox(height: 20),
            _lessonPath(),
            const SizedBox(height: 12),
            _progressCard(),
            const SizedBox(height: 18),
            if (_loading) const Padding(padding: EdgeInsets.all(12), child: Center(child: CircularProgressIndicator())),
            if (_error != null) Padding(padding: const EdgeInsets.all(12),
              child: Text(_error!, style: const TextStyle(color: Colors.red))),
            const SizedBox(height: 18),
            _panel(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SizedBox(width: double.infinity, child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: _heading('Past Monthly Focus Topics'),
              )),
              const SizedBox(height: 8),
              if (DateTime.now().isBefore(DateTime(2026, 12)))
                const Text('Past topics will appear here after a new monthly topic is published.',
                  style: TextStyle(color: ink, height: 1.5))
              else ListTile(title: const Text('November 2026 · Building Boundaries'),
                subtitle: Text('${_completed.length} of 4 weeks complete'),
                onTap: () => setState(() => _monthKey = publishedMonth)),
            ])),
          ])));
      }),
    );
  }
}
