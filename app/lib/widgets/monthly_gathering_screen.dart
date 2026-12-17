import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/village_plus_access.dart';
import 'monthly_gathering_schedule.dart';
import 'village_plus_join_button.dart';

class MonthlyGatheringScreen extends StatefulWidget {
  const MonthlyGatheringScreen({super.key});

  @override
  State<MonthlyGatheringScreen> createState() => _MonthlyGatheringScreenState();
}

class _MonthlyGatheringScreenState extends State<MonthlyGatheringScreen> {
  late Future<bool> _membership;

  @override
  void initState() {
    super.initState();
    _membership = _checkMembership();
  }

  Future<bool> _checkMembership() async =>
      Firebase.apps.isNotEmpty && await currentUserHasVillagePlusAccess();

  void _refreshMembership() {
    setState(() => _membership = _checkMembership());
  }

  bool busy = false;
  String? error;
  final eventStart = MonthlyGatheringSchedule.start;

  Future<void> rsvp() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) { setState(() => error = 'Sign in to attend.'); return; }
    setState(() { busy = true; error = null; });
    try {
      if (!await currentUserHasVillagePlusAccess()) {
        if (mounted) {
          setState(() {
            error = 'Village Plus membership is required to attend.';
            _membership = Future.value(false);
          });
        }
        return;
      }
      await FirebaseFirestore.instance.collection('users').doc(user.uid)
        .collection('gatheringRsvps').doc(MonthlyGatheringSchedule.eventId).set({
          'attending': true,
          'updatedAt': FieldValue.serverTimestamp(),
        });
    } catch (_) {
      if (mounted) setState(() => error = 'RSVP could not be saved. Please try again.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> join() async {
    setState(() { busy = true; error = null; });
    try {
      final doc = await FirebaseFirestore.instance.collection('gathering_links')
          .doc(MonthlyGatheringSchedule.eventId).get();
      final url = Uri.tryParse(doc.data()?['meetUrl'] as String? ?? '');
      if (url == null || url.scheme != 'https' || url.host != 'meet.google.com' ||
          !await launchUrl(url, mode: LaunchMode.externalApplication)) {
        throw Exception('Unavailable');
      }
    } catch (_) {
      if (mounted) setState(() => error = 'Could not open the gathering. Check your membership and RSVP.');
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
        const Text(MonthlyGatheringSchedule.dateLabel,
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
        const Text('Optional Q&A afterward · Hosted by Onmaxx LLC'),
        const SizedBox(height: 16),
        const Text('Join us for a guided conversation about honoring your needs while staying connected to your people. We’ll explore how to honor your needs and practice healthy boundaries in the new year.'),
        const SizedBox(height: 20),
        const Text('What to expect', style: TextStyle(fontSize: 23,
          fontWeight: FontWeight.bold, color: Color(0xFF003B23))),
        const SizedBox(height: 8),
        const Text('A short teaching on guilt and boundaries, a private reflection, optional conversation about everyday expectations, and one clear boundary to take home.'),
        const SizedBox(height: 24),
        FutureBuilder<bool>(
          future: _membership,
          builder: (context, membership) {
            if (membership.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (membership.hasError) {
              return Center(child: TextButton(
                onPressed: _refreshMembership,
                child: const Text('Retry membership check'),
              ));
            }
            if (membership.data != true || user == null) {
              return Center(child: VillagePlusJoinButton(onReturn: _refreshMembership));
            }
            return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
                stream: FirebaseFirestore.instance.collection('users').doc(user.uid)
                  .collection('gatheringRsvps').doc(MonthlyGatheringSchedule.eventId).snapshots(),
                builder: (context, snapshot) {
                  final attending = snapshot.data?.data()?['attending'] == true;
                  return Column(children: [
                    FilledButton(onPressed: busy || attending || DateTime.now().isAfter(eventStart) ? null : rsvp,
                      style: FilledButton.styleFrom(backgroundColor: const Color(0xFF003B23)),
                      child: Text(attending ? 'You’re attending' : busy ? 'Saving…' : 'I’m Attending')),
                    if (attending) FilledButton(onPressed: busy ? null : join,
                      child: const Text('Join Google Meet')),
                  ]);
                },
            );
          },
        ),
        if (error != null) Text(error!),
        const SizedBox(height: 8),
        const Text('We’ll show reminders in Ask the Village one day and one hour before the event while the app is open.'),
      ]))),
  );
  }
}
