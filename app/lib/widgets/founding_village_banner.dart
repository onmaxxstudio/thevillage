import 'dart:async';
import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import '../services/founding_village_promotion.dart';
import '../services/daily_village_question_service.dart';

/// Keeps the campaign UI current without changing subscription claims.
class FoundingVillageStatus extends StatefulWidget {
  const FoundingVillageStatus({super.key, required this.builder});
  final Widget Function(BuildContext, DateTime?) builder;

  @override
  State<FoundingVillageStatus> createState() => _FoundingVillageStatusState();
}

class _FoundingVillageStatusState extends State<FoundingVillageStatus>
    with WidgetsBindingObserver {
  DateTime? _end;
  Timer? _timer;
  bool _refreshing = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (Firebase.apps.isNotEmpty) {
      _refresh();
      _timer = Timer.periodic(const Duration(seconds: 30), (_) => _refresh());
    }
  }

  Future<void> _refresh() async {
    if (_refreshing) return;
    _refreshing = true;
    final end = await activeFoundingVillageEnd();
    _refreshing = false;
    if (mounted && end != _end) setState(() => _end = end);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(
    context, _end != null && DateTime.now().isBefore(_end!) ? _end : null,
  );
}

String foundingVillageThrough(BuildContext context, DateTime end) {
  final lastDay = DailyVillageQuestionService.easternCalendar(
    end.subtract(const Duration(milliseconds: 1)),
  );
  return MaterialLocalizations.of(context).formatMediumDate(lastDay);
}

class FoundingVillageBanner extends StatelessWidget {
  const FoundingVillageBanner({super.key, required this.end, this.onExplore});
  final DateTime end;
  final VoidCallback? onExplore;

  @override
  Widget build(BuildContext context) {
    const gold = Color(0xFFE8C575);
    const green = Color(0xFF073C24);
    const cream = Color(0xFFFFFAF1);
    return Container(
      key: const ValueKey('founding-village-banner'),
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: green, borderRadius: BorderRadius.circular(22),
        border: Border.all(color: gold),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('THE FOUNDING VILLAGE', style: TextStyle(
            color: gold, fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 1)),
          const SizedBox(height: 8),
          const Text('Free access to Village Plus for 3 months', style: TextStyle(
            color: cream, fontFamily: 'VillagePlusDisplay', fontSize: 26, fontWeight: FontWeight.bold)),
          const SizedBox(height: 6),
          Text('Complimentary access through ${foundingVillageThrough(context, end)}.',
            style: const TextStyle(color: cream, fontSize: 15)),
          const SizedBox(height: 6),
          const Text('No credit card. No automatic charges for promotional access.',
            style: TextStyle(color: cream, fontSize: 13)),
          if (onExplore != null) ...[
            const SizedBox(height: 12),
            FilledButton(
              onPressed: onExplore,
              style: FilledButton.styleFrom(backgroundColor: cream, foregroundColor: green),
              child: const Text('Explore Village Plus'),
            ),
          ],
        ],
      ),
    );
  }
}
