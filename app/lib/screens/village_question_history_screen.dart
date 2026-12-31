import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import '../services/daily_village_question_service.dart';
import 'daily_village_question_screen.dart';

class VillageQuestionHistoryScreen extends StatefulWidget {
  const VillageQuestionHistoryScreen({super.key, required this.saved});
  final bool saved;
  @override
  State<VillageQuestionHistoryScreen> createState() => _VillageQuestionHistoryScreenState();
}

class _VillageQuestionHistoryScreenState extends State<VillageQuestionHistoryScreen> {
  late final service = DailyVillageQuestionService();
  late final Stream<List<_HistoryEntry>> entries = widget.saved
      ? service.watchSavedPerspectives().map((snapshot) => snapshot.docs
          .map((doc) => _HistoryEntry(doc.id, doc.data())).toList())
      : service.watchArchive().map((questions) =>
          DailyVillageQuestionService.pastArchiveEntries(questions, (q) => q.publishAt)
              .map((q) => _HistoryEntry(q.id, {
                'question': q.question,
                'publishAt': Timestamp.fromDate(q.publishAt),
              })).toList());

  @override
  Widget build(BuildContext context) {
    final saved = widget.saved;
    return Scaffold(
      backgroundColor: const Color(0xFFFFFAF1),
      appBar: AppBar(title: Text(saved ? 'Saved Perspectives' : 'Past Village Questions'),
        backgroundColor: const Color(0xFFFFFAF1)),
      body: StreamBuilder<List<_HistoryEntry>>(
        stream: entries,
        builder: (context, snapshot) {
          if (snapshot.hasError) return const Center(child: Text('Unable to load history. Please try again.'));
          if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
          final docs = snapshot.data!;
          if (docs.isEmpty) return Center(child: Text(saved ? 'No saved perspectives yet.' : 'Past questions will appear here.'));
          return ListView.builder(
            padding: const EdgeInsets.all(16), itemCount: docs.length,
            itemBuilder: (context, index) {
              final doc = docs[index];
              final data = doc.data();
              final date = saved ? (data['date'] as String? ?? '') : doc.id;
              final published = data['publishAt'];
              final savedAt = data['savedAt'];
              final label = !saved && published is Timestamp
                  ? DailyVillageQuestionService.dateKey(
                      DailyVillageQuestionService.easternCalendar(published.toDate()))
                  : saved && savedAt is Timestamp
                      ? 'Saved ${DailyVillageQuestionService.dateKey(DailyVillageQuestionService.easternCalendar(savedAt.toDate()))}'
                      : date;
              return Card(child: ListTile(
                title: Text(saved ? (data['body'] as String? ?? '') : (data['question'] as String? ?? '')),
                subtitle: Text(label),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                  builder: (_) => DailyVillageQuestionScreen(dateKey: date))),
              ));
            },
          );
        },
      ),
    );
  }
}

class _HistoryEntry {
  const _HistoryEntry(this.id, this.fields);
  final String id;
  final Map<String, dynamic> fields;
  Map<String, dynamic> data() => fields;
}
