import 'package:flutter_test/flutter_test.dart';
import 'package:ask_the_village/services/daily_village_question_service.dart';

void main() {
  test('server summary retains original document ID and publication time', () {
    final published = DateTime.utc(2026, 12, 30, 5);
    final question = VillageQuestionSummary.fromJson({
      'id': 'legacy-question-id',
      'question': 'What is on your mind?',
      'publishAtMillis': published.millisecondsSinceEpoch,
    });
    expect(question.id, 'legacy-question-id');
    expect(question.question, 'What is on your mind?');
    expect(question.publishAt, published);
  });

  group('Reset Village Question archive', () {
    final legacy = DateTime.utc(2026, 12, 26, 5);
    final first = DateTime.utc(2026, 12, 28, 5);
    final second = DateTime.utc(2026, 12, 30, 5);
    final third = DateTime.utc(2027, 1, 1, 5);
    List<DateTime> archive(List<DateTime> dates) =>
        DailyVillageQuestionService.pastArchiveEntries(dates, (date) => date);

    test('legacy publications do not appear in the new archive', () {
      expect(archive([]), isEmpty);
      expect(archive([legacy, legacy]), isEmpty);
      expect(archive([first, legacy]), isEmpty);
    });
    test('questions enter the archive only after the next publication', () {
      expect(archive([first]), isEmpty);
      expect(archive([second, first]), [first]);
      expect(archive([third, second, first, legacy]), [second, first]);
    });
    test('archive cutoff uses midnight Eastern', () {
      expect(DailyVillageQuestionService.archiveSeasonStart, first);
      expect(archive([second, first, first.subtract(const Duration(seconds: 1))]), [first]);
    });
    test('retains up to 60 past questions in newest-first order', () {
      final dates = List.generate(65, (i) =>
          first.add(Duration(days: 64 - i)));
      expect(archive(dates), dates.skip(1).take(60).toList());
    });
  });

  test('publication day uses Eastern time, including DST boundaries', () {
    expect(DailyVillageQuestionService.dateKey(DailyVillageQuestionService.easternCalendar(DateTime.utc(2026, 12, 28, 4, 59))), '2026-12-27');
    expect(DailyVillageQuestionService.dateKey(DailyVillageQuestionService.easternCalendar(DateTime.utc(2026, 12, 28, 5))), '2026-12-28');
    expect(DailyVillageQuestionService.dateKey(DailyVillageQuestionService.easternCalendar(DateTime.utc(2027, 7, 5, 4))), '2027-07-05');
  });
  test('weekday themes follow the publication day', () {
    expect(DailyVillageQuestionService.publicationTheme(DateTime(2026, 12, 28)), 'Mindful Monday');
    expect(DailyVillageQuestionService.publicationTheme(DateTime(2026, 12, 30)), 'Perspective Wednesday');
    expect(DailyVillageQuestionService.publicationTheme(DateTime(2027, 1, 1)), 'Open Conversation Friday');
    expect(DailyVillageQuestionService.publicationTheme(DateTime(2026, 12, 26)), 'The Village Question');
  });
  group('Daily Village Question date keys', () {
    test('formats single-digit month and day', () {
      expect(DailyVillageQuestionService.dateKey(DateTime(2026, 1, 5)), '2026-01-05');
    });

    test('uses the provided calendar day at year boundary', () {
      expect(DailyVillageQuestionService.dateKey(DateTime(2026, 12, 31)), '2026-12-31');
      expect(DailyVillageQuestionService.dateKey(DateTime(2027, 1, 1)), '2027-01-01');
    });

    test('supports leap day', () {
      expect(DailyVillageQuestionService.dateKey(DateTime(2028, 2, 29)), '2028-02-29');
    });
  });
}
