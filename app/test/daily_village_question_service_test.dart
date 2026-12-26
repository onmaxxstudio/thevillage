import 'package:flutter_test/flutter_test.dart';
import 'package:ask_the_village/services/daily_village_question_service.dart';

void main() {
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
