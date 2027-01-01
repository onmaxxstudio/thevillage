import 'dart:async';
import 'monthly_gathering_schedule.dart';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Reminds registered members while the website is open.
class GatheringReminder extends StatefulWidget {
  const GatheringReminder({super.key, required this.child});
  final Widget child;

  @override
  State<GatheringReminder> createState() => _GatheringReminderState();
}

class _GatheringReminderState extends State<GatheringReminder> {
  Timer? timer;
  bool? attending;
  bool ready = false;
  final shown = <String>{};
  late final String _preferencePrefix;
  static final start = MonthlyGatheringSchedule.start;

  @override
  void initState() {
    super.initState();
    final uid = FirebaseAuth.instance.currentUser?.uid ?? 'guest';
    _preferencePrefix =
        'gathering_reminder_${uid}_${MonthlyGatheringSchedule.eventId}_${start.millisecondsSinceEpoch}_';
    _restoreShown();
    timer = Timer.periodic(const Duration(minutes: 1), (_) => _check());
  }

  Future<void> _restoreShown() async {
    try {
      final prefs = SharedPreferencesAsync();
      for (final key in ['day', 'hour']) {
        if (await prefs.getBool('$_preferencePrefix$key') == true) {
          shown.add(key);
        }
      }
    } catch (_) {
      // The in-memory guard still prevents repeats until the next app restart.
    }
    if (!mounted) return;
    ready = true;
    _check();
  }

  void _check() {
    if (!mounted || !ready || attending != true) return;
    final now = DateTime.now().toUtc();
    for (final (key, at, message) in [
      ('day', start.subtract(const Duration(days: 1)),
       'The Monthly Gathering is January 2 at 11 a.m. Eastern.'),
      ('hour', start.subtract(const Duration(hours: 1)),
       'The Monthly Gathering begins soon, at 11 a.m. Eastern.'),
    ]) {
      final end = key == 'day' ? start.subtract(const Duration(hours: 1)) : start;
      if (!now.isBefore(at) && now.isBefore(end) && shown.add(key)) {
        _saveAndShow(key, message);
      }
    }
  }

  Future<void> _saveAndShow(String key, String message) async {
    try {
      await SharedPreferencesAsync().setBool('$_preferencePrefix$key', true);
    } catch (_) {
      // Keep the session guard even if local persistence is temporarily unavailable.
    }
    if (!mounted) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          SnackBar(
            content: Text(message),
            duration: const Duration(seconds: 12),
          ),
        );
      }
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return widget.child;
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance.collection('users').doc(user.uid)
        .collection('gatheringRsvps').doc(MonthlyGatheringSchedule.eventId).snapshots(),
      builder: (context, snapshot) {
        attending = snapshot.data?.data()?['attending'] == true;
        if (attending == true) {
          WidgetsBinding.instance.addPostFrameCallback((_) => _check());
        }
        return widget.child;
      },
    );
  }
}
