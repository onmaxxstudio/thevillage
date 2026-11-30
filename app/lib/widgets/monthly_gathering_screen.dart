import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_functions/firebase_functions.dart';
import 'package:flutter/material.dart';

class MonthlyGatheringScreen extends StatefulWidget {
  const MonthlyGatheringScreen({super.key});

  @override
  State<MonthlyGatheringScreen> createState() => _MonthlyGatheringScreenState();
}

class _MonthlyGatheringScreenState extends State<MonthlyGatheringScreen> {
  bool _busy = false;
  bool _attending = false;
  String? _message;

  Future<void> _rsvp() async {
    setState(() { _busy = true; _message = null; });
    try {
      if (FirebaseAuth.instance.currentUser == null) {
        throw Exception('Sign in to reserve your spot.');
      }
      await FirebaseFunctions.instanceFor(region: 'us-east1')
          .httpsCallable('rsvpMonthlyGathering').call();
      if (mounted) setState(() {
        _attending = true;
        _message = 'You’re attending! We’ll email you one day and one hour before the gathering.';
      });
    } catch (_) {
      if (mounted) setState(() => _message = 'Could not reserve your spot. Check your Village Plus membership and try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xFFFFFAF1),
    appBar: AppBar(title: const Text('The Monthly Gathering'),
      backgroundColor: const Color(0xFFFFFAF1)),
    body: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 720),
      child: ListView(padding: const EdgeInsets.all(24), children: [
        const Text('VILLAGE PLUS EXCLUSIVE', style: TextStyle(color: Color(0xFF9A712B),
          fontWeight: FontWeight.bold, letterSpacing: 1.3)),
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
        const Text('What to expect', style: TextStyle(fontSize: 23, fontWeight: FontWeight.bold,
          color: Color(0xFF003B23))),
        const SizedBox(height: 8),
        const Text('A short teaching on guilt and boundaries, a private reflection, optional conversation about holiday expectations, and one clear boundary to take home.'),
        const SizedBox(height: 24),
        FilledButton(onPressed: _busy || _attending ? null : _rsvp,
          style: FilledButton.styleFrom(backgroundColor: const Color(0xFF003B23),
            padding: const EdgeInsets.all(16)),
          child: Text(_busy ? 'Reserving…' : _attending ? 'You’re attending' : 'I’m Attending')),
        if (_message != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(_message!)),
      ]))),
  );
}
