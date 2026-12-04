import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../services/village_plus_access.dart';

/// The Growth Studio Boundaries book. Each reflection is stored in the
/// signed-in member's existing private journal collection.
class BoundariesBookScreen extends StatefulWidget {
  const BoundariesBookScreen({super.key, this.membershipVerifier, this.onMembership});
  final Future<bool> Function()? membershipVerifier;
  final VoidCallback? onMembership;

  @override
  State<BoundariesBookScreen> createState() => _BoundariesBookScreenState();
}

typedef _BookPage = ({String title, String lesson, String question, String practice});

class _BoundariesBookScreenState extends State<BoundariesBookScreen> {
  static const forest = Color(0xFF173F35);
  static const cream = Color(0xFFFFFAF1);
  static const gold = Color(0xFFB79354);
  static const pages = <_BookPage>[
    (title: 'A gentle beginning', lesson: 'A boundary is a way to care for your time, energy, body, and peace. You can be kind and still have limits. You do not need to earn the right to have needs.', question: 'What would feel different if your needs mattered in your decisions?', practice: 'Notice one area this week: time, energy, privacy, or relationships.'),
    (title: 'What is a boundary?', lesson: 'A boundary names what you will allow, decline, or do when a situation affects you. It describes your participation and choices. It cannot guarantee how another person responds.', question: 'Where have you been waiting for permission to choose differently?', practice: 'Complete: When ___ happens, I will ___.'),
    (title: 'Notice your signals', lesson: 'Resentment, dread, exhaustion, and the urge to say yes while wanting to say no may signal a limit worth examining. A feeling is information. Pause and get curious.', question: 'When do you feel most stretched beyond your limits?', practice: 'Name one recent moment and the need underneath it.'),
    (title: 'The kinds of boundaries', lesson: 'Boundaries can protect your time, emotional space, physical comfort, money, privacy, and digital access. One clear limit is more useful than a long list you cannot sustain.', question: 'Which area needs the most attention right now, and why?', practice: 'Choose one: time, emotional, physical, financial, or digital.'),
    (title: 'Start with what matters', lesson: 'A strong boundary protects a value. If rest matters, you may stop answering work messages at night. If honesty matters, you may step away from a conversation that depends on hiding facts.', question: 'What value are you trying to protect?', practice: 'Write: I value ___, so I need ___.'),
    (title: 'Find your actual limit', lesson: 'Ask: What am I willing to do? What am I no longer willing to do? What action can I realistically take? Keep the action within your control and specific enough to follow.', question: 'What have you been tolerating that you want to change?', practice: 'Draft one limit in a single sentence.'),
    (title: 'Say it clearly', lesson: 'Try: “I can help on Saturday, but I cannot do it tonight.” Or: “I want to talk, and I will return when we can speak respectfully.” You can be brief without being harsh.', question: 'Which conversation have you been rehearsing in your head?', practice: 'Write a kind, direct sentence you could actually say.'),
    (title: 'When someone pushes back', lesson: 'Someone may feel disappointed or disagree. You can listen without undoing your decision. Repeat your limit once, then follow the action you named. Consistency makes it understandable.', question: 'What response are you afraid of hearing?', practice: 'Try: “I hear you. My decision is still ___.”'),
    (title: 'Make room for guilt', lesson: 'Guilt can show up when you change an old pattern. It does not automatically mean you have done harm. Check whether your boundary is fair, clear, and grounded in your needs.', question: 'What story does guilt tell you about saying no?', practice: 'Replace that story with one compassionate sentence.'),
    (title: 'Boundaries with loved ones', lesson: 'Care and limits can coexist. You can offer what you have capacity for without promising more. For example: “I care about you. I can talk for twenty minutes tonight.”', question: 'Where does love make a clear limit feel difficult?', practice: 'Write one sentence that holds both care and your limit.'),
    (title: 'Work and digital space', lesson: 'Availability is not the same as commitment. Set a reply window, decline tasks beyond capacity, mute notifications, or protect private information. Choose an action that fits your situation.', question: 'Where are you reachable more often than you want to be?', practice: 'Pick one notification, schedule, or request to adjust.'),
    (title: 'When safety matters', lesson: 'A boundary script alone cannot resolve threats, coercion, stalking, or violence. If stating a limit could increase danger, prioritize safety and reach out to trusted people or local professional support.', question: 'What helps you feel safe enough to make choices?', practice: 'Identify a trusted person or support option you can contact.'),
    (title: 'Your seven-day practice', lesson: 'Choose one small boundary. Before you say it, decide how you will respond if it is accepted, questioned, or ignored. Practice the words aloud and make your plan realistic.', question: 'What is one limit you are ready to practice this week?', practice: 'My words: ___  My follow-through: ___.'),
    (title: 'Your next chapter', lesson: 'Progress may look quiet: one pause, one honest no, one calm return to a conversation. Notice what changed, what felt hard, and what you want to keep practicing.', question: 'What did this book help you understand about yourself?', practice: 'Write a note to the version of you who is learning to choose herself.'),
  ];

  final _answer = TextEditingController();
  final _turn = ValueNotifier<double>(0);
  int _page = 0;
  bool _checking = true;
  bool _authorized = false;
  bool _preview = false;
  bool _loading = false;
  bool _saving = false;
  String? _error;
  bool _moving = false;
  double _dragDistance = 0;

  DocumentReference<Map<String, dynamic>>? _entry(int page) {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return null;
    return FirebaseFirestore.instance.collection('private_journals').doc(uid)
      .collection('entries').doc('growth_studio_boundaries_${page.toString().padLeft(2, '0')}');
  }

  @override
  void initState() {
    super.initState();
    _checkAccess();
  }

  Future<void> _checkAccess() async {
    try {
      final allowed = widget.membershipVerifier != null
          ? await widget.membershipVerifier!()
          : await currentUserHasVillagePlusAccess();
      if (!mounted) return;
      setState(() { _authorized = allowed; _checking = false; });
      if (allowed) await _load(0);
    } catch (_) {
      if (mounted) setState(() { _checking = false; _error = 'Membership could not be verified. Try again.'; });
    }
  }

  Future<void> _load(int page) async {
    if (page == 0) return;
    setState(() { _loading = true; _error = null; });
    try {
      final snapshot = await _entry(page)?.get();
      if (!mounted || _page != page) return;
      _answer.text = snapshot?.data()?['body'] as String? ?? '';
    } catch (_) {
      if (mounted) setState(() => _error = 'Your reflection could not be loaded. Try again.');
    } finally {
      if (mounted && _page == page) setState(() => _loading = false);
    }
  }

  Future<bool> _save() async {
    if (_preview || _page == 0 || _answer.text.trim().isEmpty) return true;
    final record = _entry(_page);
    if (record == null) { setState(() => _error = 'Sign in to save your reflection.'); return false; }
    setState(() { _saving = true; _error = null; });
    try {
      final current = await record.get();
      final now = FieldValue.serverTimestamp();
      await record.set({
        'title': 'Growth Studio Boundaries · ${pages[_page - 1].title}',
        'body': _answer.text.trim(),
        'entryType': 'guided',
        'createdAt': current.exists ? current.data()!['createdAt'] : now,
        'updatedAt': now,
      });
      return true;
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not save this reflection. Please try again.');
      return false;
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _flip(int direction) async {
    if (_moving || _loading || _saving || _page + direction < 0 || _page + direction > (_preview ? 2 : 14)) return;
    _moving = true;
    if (!await _save()) { _moving = false; return; }
    _turn.value = direction.toDouble();
    await Future<void>.delayed(const Duration(milliseconds: 220));
    if (!mounted) return;
    setState(() { _page += direction; _answer.clear(); });
    _turn.value = 0;
    _moving = false;
    if (!_preview) await _load(_page);
  }

  @override
  void dispose() {
    _answer.dispose(); _turn.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xFFE8ECE4),
    appBar: AppBar(
      backgroundColor: cream, foregroundColor: forest,
      title: const Text('Growth Studio · Boundaries', style: TextStyle(fontFamily: 'VillagePlusDisplay')),
    ),
    body: _checking ? const Center(child: CircularProgressIndicator())
      : !_authorized && !_preview ? Center(child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.lock_outline, size: 42, color: forest),
            const SizedBox(height: 14),
            Text(_error ?? 'This book is included with Village Plus.', textAlign: TextAlign.center),
            const SizedBox(height: 12),
            const SizedBox(height: 12),
            FilledButton.icon(
              key: const ValueKey('boundaries-preview-button'),
              onPressed: () => setState(() { _preview = true; _page = 0; _error = null; }),
              icon: const Icon(Icons.menu_book_outlined),
              label: const Text('Preview book'),
            ),
            if (widget.onMembership != null)
              FilledButton.icon(
                key: const ValueKey('boundaries-join-button'),
                onPressed: widget.onMembership,
                icon: const Icon(Icons.workspace_premium_outlined),
                label: const Text('Join Village Plus'),
              ),
            const SizedBox(height: 8),
            const Text('See the cover and first two pages. Reflections are available to Village Plus members.', textAlign: TextAlign.center),
            TextButton(onPressed: () { setState(() => _checking = true); _checkAccess(); }, child: const Text('Check membership again')),
          ])))
      : LayoutBuilder(builder: (context, constraints) {
          final width = math.min(constraints.maxWidth - 24, 660.0);
          return Center(child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 12),
            child: Column(children: [
              GestureDetector(
                key: const ValueKey('boundaries-book-page'),
                behavior: HitTestBehavior.translucent,
                onHorizontalDragStart: (_) => _dragDistance = 0,
                onHorizontalDragUpdate: (details) => _dragDistance += details.primaryDelta ?? 0,
                onHorizontalDragEnd: (details) {
                  final velocity = details.primaryVelocity ?? 0;
                  final travel = _dragDistance;
                  _dragDistance = 0;
                  if (travel.abs() > 45 || velocity.abs() > 180) {
                    _flip((travel.abs() > 45 ? travel : velocity) < 0 ? 1 : -1);
                  }
                },
                onTapUp: (details) {
                  final x = details.localPosition.dx;
                  if (x > width * .78) _flip(1);
                  if (x < width * .22) _flip(-1);
                },
                child: ValueListenableBuilder<double>(
                  valueListenable: _turn,
                  builder: (context, turn, child) => Transform(
                    alignment: turn > 0 ? Alignment.centerLeft : Alignment.centerRight,
                    transform: Matrix4.identity()..setEntry(3, 2, .0008)..rotateY(turn * -.25),
                    child: child,
                  ),
                  child: Container(
                    width: width,
                    constraints: const BoxConstraints(minHeight: 500),
                    decoration: BoxDecoration(
                      color: cream,
                      borderRadius: BorderRadius.circular(13),
                      border: Border.all(color: gold),
                      boxShadow: const [BoxShadow(color: Color(0x44354B3A), blurRadius: 26, offset: Offset(8, 16))],
                    ),
                    child: _page == 0 ? _cover() : _interior(),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text('${_page + 1} / 15', style: const TextStyle(color: forest, fontWeight: FontWeight.bold)),
              if (_preview) ...[
                const SizedBox(height: 8),
                const Text('Preview · First two pages', style: TextStyle(color: forest)),
                if (_page == 2) const Text('Join Village Plus to read the rest and save reflections.', textAlign: TextAlign.center, style: TextStyle(color: forest)),
              ],
              const SizedBox(height: 8),
              const Text('Swipe the page or tap an edge to turn it.', style: TextStyle(color: forest)),
            ]),
          ));
        }),
  );

  // Use the exact cover already shown on the Growth Studio shelf.
  Widget _cover() => Padding(
    padding: const EdgeInsets.fromLTRB(26, 34, 26, 30),
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const Icon(Icons.spa_outlined, color: gold, size: 35),
        const SizedBox(height: 18),
        const Text('GROWTH STUDIO · GUIDED PATHWAYS',
          textAlign: TextAlign.center,
          style: TextStyle(color: gold, fontSize: 10, letterSpacing: 1.5, fontWeight: FontWeight.bold)),
        const SizedBox(height: 16),
        const Text('Welcome to\nBoundaries',
          textAlign: TextAlign.center,
          style: TextStyle(fontFamily: 'VillagePlusDisplay', color: forest, fontSize: 37, height: 1.13)),
        const SizedBox(height: 18),
        Container(width: 90, height: 2, color: gold),
        const SizedBox(height: 22),
        const Text(
          'This is a quiet place to learn what your limits are, put them into words, and practice honoring them.',
          textAlign: TextAlign.center,
          style: TextStyle(color: Color(0xFF33483C), fontSize: 16, height: 1.55)),
        const SizedBox(height: 16),
        const Text(
          'Move through the book at your own pace. Each page offers a short lesson, a question to reflect on, and one small step to try.',
          textAlign: TextAlign.center,
          style: TextStyle(color: Color(0xFF596C5F), fontSize: 14, height: 1.5)),
        const SizedBox(height: 26),
        const Text('Your needs belong here.',
          textAlign: TextAlign.center,
          style: TextStyle(fontFamily: 'VillagePlusDisplay', color: forest, fontSize: 23)),
      ],
    ),
  );

  Widget _interior() {
    final item = pages[_page - 1];
    return Padding(padding: const EdgeInsets.fromLTRB(28, 27, 28, 25), child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          const Flexible(child: Text('GROWTH STUDIO · BOUNDARIES', style: TextStyle(color: gold, fontSize: 10, letterSpacing: 1.3))),
          Text('${_page + 1} / 15', style: const TextStyle(color: gold, fontSize: 11)),
        ]),
        const Divider(color: gold, height: 30),
        Text(item.title, style: const TextStyle(fontFamily: 'VillagePlusDisplay', color: forest, fontSize: 31, height: 1.12)),
        const SizedBox(height: 20),
        const Text('LEARN', style: TextStyle(color: gold, fontWeight: FontWeight.bold, letterSpacing: 1.5)),
        const SizedBox(height: 8),
        Text(item.lesson, style: const TextStyle(color: Color(0xFF26382F), height: 1.5, fontSize: 15)),
        const SizedBox(height: 20),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: const Color(0xFFF0EBDD), borderRadius: BorderRadius.circular(13),
            border: const Border(left: BorderSide(color: gold, width: 4))),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('PAUSE & REFLECT', style: TextStyle(color: forest, fontSize: 11, fontWeight: FontWeight.bold, letterSpacing: 1.2)),
            const SizedBox(height: 7), Text(item.question, style: const TextStyle(fontSize: 14)),
            const SizedBox(height: 10),
            if (_preview) const Text('Join Village Plus to write and save your reflection.')
            else if (_loading) const LinearProgressIndicator() else TextField(
              controller: _answer, maxLines: 3, maxLength: 20000,
              decoration: const InputDecoration(hintText: 'Write your thoughts here…',
                filled: true, fillColor: Colors.white, border: OutlineInputBorder(), counterText: ''),
            ),
            if (_saving) const LinearProgressIndicator(),
            if (!_preview) Align(alignment: Alignment.centerRight, child: TextButton.icon(
              onPressed: _saving || _loading ? null : _save,
              icon: const Icon(Icons.save_outlined, size: 18), label: const Text('Save reflection'),
            )),
          ]),
        ),
        const SizedBox(height: 16),
        Container(width: double.infinity, padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(color: const Color(0xFFE9F0E9), borderRadius: BorderRadius.circular(12)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('TRY THIS', style: TextStyle(color: forest, fontSize: 11, fontWeight: FontWeight.bold, letterSpacing: 1.2)),
            const SizedBox(height: 7), Text(item.practice, style: const TextStyle(fontSize: 14)),
          ])),
        if (_error != null) Padding(padding: const EdgeInsets.only(top: 10), child: Text(_error!, style: const TextStyle(color: Colors.red))),
      ],
    ));
  }
}
