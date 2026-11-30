import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

class MonthlyGatheringScreen extends StatefulWidget {
  const MonthlyGatheringScreen({super.key});

  @override
  State<MonthlyGatheringScreen> createState() => _MonthlyGatheringScreenState();
}

class _MonthlyGatheringScreenState extends State<MonthlyGatheringScreen> {
  bool busy = false;
  String? error;
  final eventStart = DateTime.utc(2026, 12, 18, 22);

  Future<void> rsvp() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) { setState(() => error = 'Sign in to attend.'); return; }
    setState(() { busy = true; error = null; });
    try {
      final claims = await user.getIdTokenResult(true);
      if (claims.claims?['villagePlus'] != true) {
        setState(() => error = 'Village Plus membership is required to attend.');
        return;
      }
      await FirebaseFirestore.instance.collection('users').doc(user.uid)
        .collection('gatheringRsvps').doc('2026-12-18').set({
          'attending': true,
          'updatedAt': FieldValue.serverTimestamp(),
        });
    } catch (_) {
      if (mounted) setState(() => error = 'RSVP could not be saved. Please try again.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = Firebase.apps.isEmpty ? null : FirebaseAuth.instance.currentUser;
    return Scaffold(
    backgroundColor: const Color(0xFFFFFAF1),
    appBar: AppBar(title: const Text('The Monthly Gathering'),
      backgroundColor: const Color(0xFFFFFAF1)),
    body: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 720),
      child: ListView(padding: const EdgeInsets.all(24), children: [
        const Text('VILLAGE PLUS EXCLUSIVE', style: TextStyle(
          color: Color(0xFF9A712B), fontWeight: FontWeight.bold, letterSpacing: 1.3)),
        const SizedBox(height: 12),
        const Text('Choosing Yourself Without Guilt', style: TextStyle(
          fontFamily: 'VillagePlusDisplay', fontSize: 34, color: Color(0xFF003B23))),
        const Text('Connect. Learn. Grow together.', style: TextStyle(fontSize: 18)),
        const SizedBox(height: 20),
        const Text('December 18, 2026 · 5:00 p.m. Eastern Time',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
        const SizedBox(height: 16),
        const Text('Join us for a guided conversation about honoring your needs while staying connected to your people. We’ll connect December’s Choosing Yourself challenge with the boundary practices in Monthly Focus.'),
        const SizedBox(height: 20),
        const Text('What to expect', style: TextStyle(fontSize: 23,
          fontWeight: FontWeight.bold, color: Color(0xFF003B23))),
        const SizedBox(height: 8),
        const Text('A short teaching on guilt and boundaries, a private reflection, optional conversation about holiday expectations, and one clear boundary to take home.'),
        const SizedBox(height: 24),
        if (user != null) StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
          stream: FirebaseFirestore.instance.collection('users').doc(user.uid)
            .collection('gatheringRsvps').doc('2026-12-18').snapshots(),
          builder: (context, snapshot) {
            final attending = snapshot.data?.data()?['attending'] == true;
            return FilledButton(onPressed: busy || attending || DateTime.now().isAfter(eventStart) ? null : rsvp,
              style: FilledButton.styleFrom(backgroundColor: const Color(0xFF003B23)),
              child: Text(attending ? 'You’re attending' : busy ? 'Saving…' : 'I’m Attending'));
          },
        ) else FilledButton(onPressed: null, child: const Text('Sign in to attend')),
        if (error != null) Text(error!),
        const SizedBox(height: 8),
        const Text('We’ll show reminders in Ask the Village one day and one hour before the event while the app is open.'),
      ]))),
  );
  }
}
