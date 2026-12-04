import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../services/village_plus_access.dart';

/// The Growth Studio Starting Over book. Each reflection is stored in the
/// signed-in member's existing private journal collection.
class StartingOverBookScreen extends StatefulWidget {
  const StartingOverBookScreen({super.key, this.membershipVerifier, this.onMembership});
  final Future<bool> Function()? membershipVerifier;
  final VoidCallback? onMembership;

  @override
  State<StartingOverBookScreen> createState() => _StartingOverBookScreenState();
}

typedef _BookPage = ({String title, String lesson, String question, String practice});

class _StartingOverBookScreenState extends State<StartingOverBookScreen> {
  static const forest = Color(0xFF173F35);
  static const cream = Color(0xFFFFFAF1);
  static const gold = Color(0xFFB79354);
  static const pages = <_BookPage>[
    (title: "Beginning again", lesson: "Starting over can follow a move, a loss, a relationship change, a career shift, or a decision you made for yourself. You do not need a perfect plan to take the first step.", question: "What has changed in your life, and what are you carrying into this chapter?", practice: "Name one thing you can do today without knowing the whole path."),
    (title: "Give the ending a name", lesson: "An ending may bring relief and grief at the same time. Naming what ended helps you understand what you miss and what you are ready to leave behind.", question: "What are you grieving, even if you also know this change is right?", practice: "Write one honest sentence beginning: “I am letting go of…”"),
    (title: "You are more than this change", lesson: "A new season can make familiar roles feel uncertain. Your values, strengths, and lived experience still belong to you even when circumstances change.", question: "Which part of yourself do you want to carry forward?", practice: "List three strengths that have helped you through change before."),
    (title: "Make space for mixed feelings", lesson: "You can feel hopeful, afraid, tired, and curious in the same week. Feelings do not have to agree before you move forward.", question: "What feelings are showing up together right now?", practice: "Write: “I can feel ___ and still choose ___.”"),
    (title: "Notice what you need", lesson: "Before setting big goals, consider the basics: rest, safety, food, money, connection, and breathing room. Small supports can make a new start sustainable.", question: "Which need has been easiest to overlook?", practice: "Choose one supportive action that fits this week."),
    (title: "Choose your own pace", lesson: "There is no universal schedule for rebuilding. Comparison can make meaningful progress feel invisible. A pace you can sustain is more useful than a dramatic restart.", question: "Where are you pressuring yourself to be further along?", practice: "Set one small goal for the next seven days."),
    (title: "What still fits?", lesson: "Not everything from the previous chapter needs to go. Keep the routines, relationships, skills, and joys that support the person you are becoming.", question: "What is worth keeping, even as other things change?", practice: "Choose one familiar thing that brings you steadiness."),
    (title: "Release an old expectation", lesson: "Sometimes starting over means questioning a plan that once made sense. Changing direction is not proof that your earlier hopes were foolish.", question: "Which expectation no longer fits your life?", practice: "Write a new expectation that leaves room to grow."),
    (title: "Build a little stability", lesson: "A simple anchor can help during uncertain times: a morning check-in, a weekly budget review, or a call with someone you trust. Start with one.", question: "What small routine would make your days feel steadier?", practice: "Try one five-minute anchor on three days this week."),
    (title: "Ask for support", lesson: "You do not have to tell everyone your story. Choosing one trustworthy person or useful resource can make the next step feel less lonely.", question: "Who helps you feel heard without rushing your choices?", practice: "Draft a specific request for the kind of support you need."),
    (title: "Try without demanding certainty", lesson: "A new direction can be explored before it becomes a lifetime decision. A small experiment gives you information and a chance to adjust.", question: "What are you curious about but afraid to try?", practice: "Design one low-pressure experiment you can complete this month."),
    (title: "Meet setbacks with kindness", lesson: "A difficult day does not erase your progress. Notice what happened, what you need, and what the next manageable step could be.", question: "How do you speak to yourself when a plan does not work?", practice: "Rewrite one harsh thought in a kinder, more useful way."),
    (title: "Recognize what is changing", lesson: "Growth may look like speaking honestly, resting when needed, making a call, or trying again. You are allowed to count quiet progress.", question: "What have you handled differently than you would have before?", practice: "Record one small win from this week."),
    (title: "A note to your future self", lesson: "You can begin again more than once. Let this book be a starting point, not a deadline. Keep what helps and return whenever you need a reminder.", question: "What would you like your future self to remember about this moment?", practice: "Write a note that begins: “I hope you remember…”"),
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
      .collection('entries').doc('growth_studio_starting_over_${page.toString().padLeft(2, '0')}');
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
        'title': 'Growth Studio Starting Over · ${pages[_page - 1].title}',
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
      title: const Text('Growth Studio · Starting Over', style: TextStyle(fontFamily: 'VillagePlusDisplay')),
    ),
    body: _checking ? const Center(child: CircularProgressIndicator())
      : !_authorized && !_preview ? Center(child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.lock_outline, size: 42, color: forest),
            const SizedBox(height: 14),
            Text(_error ?? 'Starting Over is included with Village Plus.', textAlign: TextAlign.center),
            const SizedBox(height: 12),
            const SizedBox(height: 12),
            FilledButton.icon(
              key: const ValueKey('starting-over-preview-button'),
              onPressed: () => setState(() { _preview = true; _page = 0; _error = null; }),
              icon: const Icon(Icons.menu_book_outlined),
              label: const Text('Preview book'),
            ),
            if (widget.onMembership != null)
              FilledButton.icon(
                key: const ValueKey('starting-over-join-button'),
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
                key: const ValueKey('starting-over-book-page'),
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
        const Text('Welcome to\nStarting Over',
          textAlign: TextAlign.center,
          style: TextStyle(fontFamily: 'VillagePlusDisplay', color: forest, fontSize: 37, height: 1.13)),
        const SizedBox(height: 18),
        Container(width: 90, height: 2, color: gold),
        const SizedBox(height: 22),
        const Text(
          'This is a gentle place to make sense of change, reconnect with yourself, and take the next step at your own pace.',
          textAlign: TextAlign.center,
          style: TextStyle(color: Color(0xFF33483C), fontSize: 16, height: 1.55)),
        const SizedBox(height: 16),
        const Text(
          'Move through the book at your own pace. Each page offers a short lesson, a question to reflect on, and one small step to try.',
          textAlign: TextAlign.center,
          style: TextStyle(color: Color(0xFF596C5F), fontSize: 14, height: 1.5)),
        const SizedBox(height: 26),
        const Text('You can begin again from here.',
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
          const Flexible(child: Text('GROWTH STUDIO · STARTING OVER', style: TextStyle(color: gold, fontSize: 10, letterSpacing: 1.3))),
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
