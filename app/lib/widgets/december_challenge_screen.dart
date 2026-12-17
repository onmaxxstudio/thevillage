import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../services/village_plus_access.dart';
import 'village_plus_join_button.dart';

/// Published challenges are immutable so saved days remain meaningful later.
class ChallengeDay {
  const ChallengeDay(this.action, this.prompt);
  final String action, prompt;
}

const decemberChallenge = <ChallengeDay>[
  ChallengeDay("Define choosing yourself: describe a recent moment when you ignored what you needed. Rewrite it with one different choice.", "What did I fear would happen if I chose myself? Whose reaction was I managing?"),
  ChallengeDay("Trace an automatic yes: write down the request, your first feeling, what you said, and what you wanted to say.", "What did my yes cost me? What did I hope it would protect?"),
  ChallengeDay("Complete: I’m a good person only if I… Explore where that rule came from and whether you still believe it.", "Who taught me this rule? How does it shape my choices now?"),
  ChallengeDay("Sort recent activities into: restores me, drains me but matters, and drains me and can change. Adjust one from the third group.", "What have I called normal that is actually wearing me down?"),
  ChallengeDay("Return to a difficult moment and identify the need beneath the feeling. Name one way to meet it that you can control.", "What would meeting this need look like in a way I can control?"),
  ChallengeDay("Find one hour you can reclaim this week. Decide exactly when and how to use it, then put it on your calendar.", "Why has this time been available to everyone except me?"),
  ChallengeDay("Leave one optional task unfinished for a day. Notice the urge to go back and fix it.", "What story did my mind tell me about leaving it undone? What actually happened?"),
  ChallengeDay("Choose one thing you do for someone else. Ask whether it comes from love, agreement, guilt, or fear. Adjust one part if needed.", "What would caring for them and respecting my capacity look like?"),
  ChallengeDay("Spend 20 minutes returning to a source of joy you abandoned, with no goal of being good at it.", "When did I start treating joy as something I had to earn?"),
  ChallengeDay("Write three signs you’re stretched too thin and three responses you can take before reaching your limit.", "Which early sign have I been dismissing? What will I do when it appears again?"),
  ChallengeDay("State one preference without apologizing, starting somewhere low pressure.", "What did I expect the other person to think? What did they actually do?"),
  ChallengeDay("Write a boundary in your own words: I can ___; I can’t ___. Practice saying it aloud.", "What part of holding this boundary is mine, even if someone dislikes it?"),
  ChallengeDay("Ask clearly for one specific kind of help, including what you need and when. Allow the other person to answer.", "What makes needing help feel difficult? Did I ask, or hope they would notice?"),
  ChallengeDay("Rehearse a difficult conversation: write what happened, how it affected you, and what you’re requesting. Read it aloud.", "Am I seeking understanding, a change in behavior, or permission to feel what I feel?"),
  ChallengeDay("Before answering one request, ask: Do I have the time, willingness, and capacity? Respond honestly or ask for time.", "How did it feel to decide instead of react?"),
  ChallengeDay("Compare Day 1 with today. Find one situation where you responded differently, even slightly.", "What changed in my behavior? What did I learn about what I can handle?"),
  ChallengeDay("Choose a situation that pulls you into an old pattern. Write: If ___ happens, then I will ___.", "What support or preparation would make that new response easier?"),
  ChallengeDay("Think of a day you did not follow through. Write a kind, honest account and choose a smaller next step.", "What can this slip teach me about the plan, rather than about my worth?"),
  ChallengeDay("Choose two practices from the month that you can realistically continue. Decide when they will happen.", "Which practices change my life in small but noticeable ways?"),
  ChallengeDay("Finish: When I feel pulled to abandon myself, I will… Include an action, a source of support, and why it matters.", "What does choosing myself look like in ordinary life, not just on a good day?"),
];

class DecemberChallengeScreen extends StatefulWidget {
  const DecemberChallengeScreen({super.key, this.membershipVerifier, this.firestore, this.uid});
  final Future<bool> Function()? membershipVerifier;
  final FirebaseFirestore? firestore;
  final String? uid;
  @override
  State<DecemberChallengeScreen> createState() => _DecemberChallengeScreenState();
}

class _DecemberChallengeScreenState extends State<DecemberChallengeScreen> {
  static const green = Color(0xFF003B23), cream = Color(0xFFFFFAF1), gold = Color(0xFFE6C579);
  final _journal = TextEditingController();
  final _records = <int, Map<String, dynamic>>{};
  int _selected = 1;
  bool _checking = true, _member = false, _saving = false, _preview = false, _journey = false;
  String? _error;
  DocumentReference<Map<String, dynamic>> _day(int day) =>
      (widget.firestore ?? FirebaseFirestore.instance).collection('users')
          .doc(widget.uid ?? FirebaseAuth.instance.currentUser!.uid)
          .collection('monthlyChallenges').doc('2026-12')
          .collection('days').doc(day.toString().padLeft(2, '0'));

  @override
  void initState() {
    super.initState();
    _initialize();
  }

  Future<void> _initialize() async {
    try {
      final allowed = widget.membershipVerifier != null
          ? await widget.membershipVerifier!()
          : await currentUserHasVillagePlusAccess();
      if (!mounted) return;
      setState(() { _member = allowed; _checking = false; });
      if (allowed) await _load();
    } catch (_) {
      if (mounted) setState(() { _checking = false; _error = 'Could not verify Village Plus. Please retry.'; });
    }
  }

  Future<void> _load() async {
    try {
      final snapshot = await _day(1).parent.get();
      if (!mounted) return;
      setState(() {
        _records.clear();
        for (final doc in snapshot.docs) {
          final day = int.tryParse(doc.id);
          if (day != null && day >= 1 && day <= 20) _records[day] = doc.data();
        }
        _journal.text = _records[_selected]?['journal'] as String? ?? '';
        _error = null;
      });
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not load your challenge. Please retry.');
    }
  }

  void _select(int day) {
    setState(() {
      _selected = day;
      _journal.text = _records[day]?['journal'] as String? ?? '';
      _error = null;
    });
  }

  Future<void> _save({required bool complete}) async {
    if (_saving) return;
    setState(() { _saving = true; _error = null; });
    final text = _journal.text.trim();
    final completed = complete || _records[_selected]?['completed'] == true;
    try {
      await _day(_selected).set({
        'journal': text,
        'completed': completed,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      if (mounted) setState(() => _records[_selected] = {'journal': text, 'completed': completed});
    } catch (_) {
      if (mounted) setState(() => _error = 'Your entry was not saved. Check your connection and try again.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  void dispose() { _journal.dispose(); super.dispose(); }


  static const _themes = ['See the pattern', 'Make room', 'Use your voice', 'Make it sustainable'];
  Widget _cover() => Container(
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(
      gradient: const LinearGradient(colors: [Color(0xFFFFF1D5), cream, Color(0xFFE8EAD7)]),
      border: Border.all(color: gold), borderRadius: BorderRadius.circular(24)),
    child: const Column(children: [
      Icon(Icons.auto_stories_outlined, size: 35, color: green),
      Text('20 Days of Choosing Yourself', textAlign: TextAlign.center,
        style: TextStyle(fontFamily: 'VillagePlusDisplay', fontSize: 28, color: green)),
      Text('Four weeks · five action days · two rest days each week',
        textAlign: TextAlign.center, style: TextStyle(color: green)),
    ]));
  Widget _progress(int count) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Text('$count of 20 actions complete', style: const TextStyle(fontWeight: FontWeight.bold, color: green)),
    const SizedBox(height: 8),
    LinearProgressIndicator(value: count / 20, minHeight: 8, color: green, backgroundColor: gold),
  ]);
  Widget _days(int week, {bool enabled = true}) => SizedBox(
    width: double.infinity,
    child: LayoutBuilder(
      builder: (context, constraints) {
        final cellWidth = constraints.maxWidth / 5;
        final diameter = (cellWidth - 8).clamp(0.0, 56.0).toDouble();
        return Row(
          children: [
            for (var day = week * 5 + 1; day <= week * 5 + 5; day++)
              Expanded(
                child: Center(
                  child: InkWell(key: ValueKey('december-day-$day'),
                    onTap: enabled ? () => setState(() { _journey = false; _select(day); }) : null,
                    borderRadius: BorderRadius.circular(40),
                    child: CircleAvatar(radius: diameter / 2,
                      backgroundColor: _records[day]?['completed'] == true ? gold : _selected == day ? green : cream,
                      foregroundColor: _selected == day && _records[day]?['completed'] != true ? cream : green,
                      child: FittedBox(fit: BoxFit.scaleDown,
                        child: Text('$day' + (_records[day]?['completed'] == true ? ' ✓' : ''),
                          style: const TextStyle(fontSize: 14)))),
                  ),
                ),
              ),
          ],
        );
      },
    ),
  );
  Widget _journeyView(int count, bool enabled) => ListView(padding: const EdgeInsets.all(18), children: [
    _cover(), const SizedBox(height: 18), _progress(count), const SizedBox(height: 18),
    for (var week = 0; week < 4; week++) Card(
      color: const Color(0xFFFFF6E7),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: const BorderSide(color: gold)),
      child: Padding(padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Week '+(week+1).toString()+' · '+_themes[week],
            style: const TextStyle(fontFamily: 'VillagePlusDisplay', fontSize: 23, color: green)),
          const SizedBox(height: 12), _days(week, enabled: enabled),
          const SizedBox(height: 10),
          const Text('☾  Two rest days · Pause and recharge', style: TextStyle(color: green)),
        ]))),
    if (!enabled) const Padding(padding: EdgeInsets.all(16),
      child: Text('Preview only · Activities and private journaling open for Village Plus members December 1.',
        textAlign: TextAlign.center)),
    if (!enabled) Center(child: VillagePlusJoinButton(onReturn: _initialize)),
    if (enabled) FilledButton(onPressed: () => setState(() => _journey = false),
      child: Text('Continue with Day $_selected')),
  ]);
  Widget _journalView(int count) => ListView(padding: const EdgeInsets.all(18), children: [
    _cover(), const SizedBox(height: 18), _progress(count),
    Align(alignment: Alignment.centerRight, child: TextButton.icon(
      onPressed: () => setState(() => _journey = true),
      icon: const Icon(Icons.grid_view_outlined), label: const Text('View full journey'))),
    Text('Week '+((_selected-1) ~/ 5 + 1).toString()+' · '+_themes[(_selected-1) ~/ 5],
      style: const TextStyle(fontFamily: 'VillagePlusDisplay', fontSize: 23, color: green)),
    const SizedBox(height: 8), _days((_selected-1) ~/ 5), const SizedBox(height: 18),
    Container(padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(color: const Color(0xFFFFF6E7), border: Border.all(color: gold),
        borderRadius: BorderRadius.circular(22)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('DAY $_selected', textAlign: TextAlign.center,
          style: const TextStyle(color: green, fontWeight: FontWeight.bold)),
        const SizedBox(height: 12),
        Text(_themes[(_selected-1) ~/ 5], textAlign: TextAlign.center,
          style: const TextStyle(fontFamily: 'VillagePlusDisplay', fontSize: 28, color: green)),
        const SizedBox(height: 20),
        const Text('ACTION', style: TextStyle(color: green, fontWeight: FontWeight.bold)),
        Text(decemberChallenge[_selected-1].action, style: const TextStyle(fontSize: 17)),
        const SizedBox(height: 16),
        const Text('REFLECT', style: TextStyle(color: green, fontWeight: FontWeight.bold)),
        Text(decemberChallenge[_selected-1].prompt, style: const TextStyle(fontSize: 17)),
        const SizedBox(height: 20),
        TextField(key: ValueKey('december-journal-$_selected'), controller: _journal,
          minLines: 12, maxLines: null, maxLength: 20000,
          decoration: InputDecoration(labelText: 'Your private reflection',
            alignLabelWithHint: true, hintText: 'Write what came up for you…',
            filled: true, fillColor: cream,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)))),
        if (_error != null) Text(_error!, style: const TextStyle(color: Colors.red)),
        Wrap(spacing: 10, runSpacing: 8, children: [
          OutlinedButton.icon(onPressed: _saving ? null : () => _save(complete: false),
            icon: const Icon(Icons.save_outlined), label: const Text('Save reflection')),
          FilledButton.icon(onPressed: _saving ? null : () => _save(complete: true),
            icon: const Icon(Icons.check),
            label: Text(_records[_selected]?['completed'] == true ? 'Completed' : 'Complete day')),
        ]),
      ])),
  ]);
  @override
  Widget build(BuildContext context) {
    final count = _records.values.where((entry) => entry['completed'] == true).length;
    final content = _checking ? const Center(child: CircularProgressIndicator())
      : !_member && !_preview ? Center(child: Padding(padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          _cover(), const SizedBox(height: 20),
          const Text('December challenge · Village Plus exclusive', textAlign: TextAlign.center),
          const SizedBox(height: 14),
          FilledButton.icon(key: const ValueKey('december-preview-button'),
            onPressed: () => setState(() { _preview = true; _journey = true; }),
            icon: const Icon(Icons.visibility_outlined), label: const Text('Preview full journey')),
          const SizedBox(height: 12),
          VillagePlusJoinButton(onReturn: _initialize),
          if (_error != null) Text(_error!, textAlign: TextAlign.center),
        ])))
      : _journey ? _journeyView(count, _member) : _journalView(count);
    return Scaffold(backgroundColor: cream,
      appBar: AppBar(title: const Text('Monthly Challenge'), backgroundColor: cream),
      body: SafeArea(child: Center(child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 850), child: content))));
  }
}
