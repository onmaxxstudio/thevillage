import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../services/village_plus_access.dart';

/// The Growth Studio Finding Myself Again book. Each reflection is stored in the
/// signed-in member's existing private journal collection.
class FindingMyselfBookScreen extends StatefulWidget {
  const FindingMyselfBookScreen({super.key, this.membershipVerifier, this.onMembership});
  final Future<bool> Function()? membershipVerifier;
  final VoidCallback? onMembership;

  @override
  State<FindingMyselfBookScreen> createState() => _FindingMyselfBookScreenState();
}

typedef _BookPage = ({String title, String lesson, String question, String practice});

class _FindingMyselfBookScreenState extends State<FindingMyselfBookScreen> {
  static const forest = Color(0xFF173F35);
  static const cream = Color(0xFFFFFAF1);
  static const gold = Color(0xFFB79354);
  static const pages = <_BookPage>[
    (title: "A place to begin", lesson: "Finding yourself again does not require becoming who you used to be. It can mean noticing who you are today and choosing what feels true now.", question: "When do you feel most like yourself, even for a moment?", practice: "Write three words that describe the version of you you are getting to know."),
    (title: "Meet yourself without a role", lesson: "You may be many things to other people: a parent, partner, friend, worker, or caregiver. Those roles matter, and there is more to you than what you do for others.", question: "Who are you when nobody needs anything from you?", practice: "Name one quality you value in yourself apart from a role."),
    (title: "Notice what energizes you", lesson: "Small moments of interest can be clues. Pay attention to what draws your attention, makes you curious, or leaves you feeling more present.", question: "What activities give you energy rather than only using it?", practice: "Make a short list of five things you want more room for."),
    (title: "Listen to your needs", lesson: "Your needs may have changed. Rather than judging them, notice what helps you feel rested, connected, safe, and free to think clearly.", question: "Which need have you been setting aside lately?", practice: "Choose one kind way to respond to that need this week."),
    (title: "Remember what matters", lesson: "Values can guide you when an old plan no longer fits. Think about what you want your choices to stand for now, not what once sounded impressive.", question: "Which values feel most important in this season?", practice: "Choose two values and write one action for each."),
    (title: "Separate your voice from the noise", lesson: "Expectations from family, work, friends, and social media can be loud. Pause to ask whether a goal reflects your wishes or a role you feel pressured to play.", question: "Whose expectations are shaping a decision you are making?", practice: "Complete: “If I were free to choose, I might…”"),
    (title: "Make room for joy", lesson: "Joy does not have to be earned after every responsibility is finished. A few minutes spent doing something you enjoy can remind you that your life belongs to you too.", question: "What have you loved doing but stopped making time for?", practice: "Plan one small moment of enjoyment this week."),
    (title: "Get curious about change", lesson: "It is okay if you no longer want exactly what you wanted five years ago. Growth sometimes asks you to revise the story, not defend an old one.", question: "What part of you is changing, and how do you feel about it?", practice: "Write one belief you are ready to reconsider."),
    (title: "Practice saying what you want", lesson: "Knowing yourself includes naming preferences, even small ones. You can practice with low-stakes choices before having a larger conversation.", question: "Where do you automatically say “whatever you want” when you have a preference?", practice: "State one honest preference this week."),
    (title: "Care for your inner voice", lesson: "Notice how you talk to yourself when you make a mistake or need a break. A kinder voice can make it easier to learn and choose again.", question: "What do you say to yourself on hard days?", practice: "Rewrite one harsh thought as something both honest and kind."),
    (title: "Reconnect with people", lesson: "Connection can help you remember parts of yourself that have gone quiet. Choose relationships where you can be heard, not only useful.", question: "With whom do you feel able to be fully yourself?", practice: "Reach out to one person for a conversation you would enjoy."),
    (title: "Try a small experiment", lesson: "You do not need to know your whole purpose to explore an interest. A class, walk, playlist, conversation, or creative hour can give you new information.", question: "What is one thing you are curious to try without needing to be good at it?", practice: "Pick a low-pressure experiment for the next seven days."),
    (title: "See the progress you miss", lesson: "Finding yourself again may look like a clearer no, a new interest, a calmer morning, or one choice made for you. Notice the changes that are easy to overlook.", question: "What feels different about you compared with a few months ago?", practice: "Write down one quiet win from this season."),
    (title: "A promise to yourself", lesson: "You are allowed to keep discovering who you are. You can change your mind, ask for support, protect your time, and make room for joy along the way.", question: "What do you want to carry into your next chapter?", practice: "Write a promise that begins: “I will make room for…”"),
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
      .collection('entries').doc('growth_studio_finding_myself_again_${page.toString().padLeft(2, '0')}');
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
        'title': 'Growth Studio Finding Myself Again · ${pages[_page - 1].title}',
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
      title: const Text('Growth Studio · Finding Myself Again', style: TextStyle(fontFamily: 'VillagePlusDisplay')),
    ),
    body: _checking ? const Center(child: CircularProgressIndicator())
      : !_authorized && !_preview ? Center(child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.lock_outline, size: 42, color: forest),
            const SizedBox(height: 14),
            Text(_error ?? 'Finding Myself Again is included with Village Plus.', textAlign: TextAlign.center),
            const SizedBox(height: 12),
            const SizedBox(height: 12),
            FilledButton.icon(
              key: const ValueKey('finding-myself-preview-button'),
              onPressed: () => setState(() { _preview = true; _page = 0; _error = null; }),
              icon: const Icon(Icons.menu_book_outlined),
              label: const Text('Preview book'),
            ),
            if (widget.onMembership != null)
              FilledButton.icon(
                key: const ValueKey('finding-myself-join-button'),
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
                key: const ValueKey('finding-myself-book-page'),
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
        const Text('Finding Myself\nAgain',
          textAlign: TextAlign.center,
          style: TextStyle(fontFamily: 'VillagePlusDisplay', color: forest, fontSize: 37, height: 1.13)),
        const SizedBox(height: 18),
        Container(width: 90, height: 2, color: gold),
        const SizedBox(height: 22),
        const Text(
          'This is a place to reconnect with your needs, interests, values, and voice. You can begin with curiosity, without needing every answer today.',
          textAlign: TextAlign.center,
          style: TextStyle(color: Color(0xFF33483C), fontSize: 16, height: 1.55)),
        const SizedBox(height: 16),
        const Text(
          'Move through the book at your own pace. Each page offers a short lesson, a question to reflect on, and one small step to try.',
          textAlign: TextAlign.center,
          style: TextStyle(color: Color(0xFF596C5F), fontSize: 14, height: 1.5)),
        const SizedBox(height: 26),
        const Text('There is still more of you to discover.',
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
