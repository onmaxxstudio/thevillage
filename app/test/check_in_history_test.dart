import 'package:flutter_test/flutter_test.dart';
import '../lib/services/check_in_service.dart';

void main() {
  MoodCheckIn entry(int day, String mood) =>
      MoodCheckIn(mood: mood, createdAt: DateTime(2026, 12, day, 12));

  test('recent previews show only the newest three without changing history', () {
    final history = [entry(10, 'Good'), entry(16, 'Okay'), entry(12, 'Good'),
      entry(15, 'Great'), entry(14, 'Good')];
    expect(recentCheckInPreview(history).map((e) => e.createdAt.day), [16, 15, 14]);
    expect(history.length, 5);
    expect(recentCheckInPreview([]), isEmpty);
  });

  test('keeps device history when cloud is empty', () {
    final result = mergeCheckInHistory([entry(14, 'Good'), entry(15, 'Great')], [], []);
    expect(result.map((e) => e.mood), ['Great', 'Good']);
  });

  test('pending edits take precedence over cloud and device on the same day', () {
    final result = mergeCheckInHistory(
      [entry(14, 'Good'), entry(15, 'Okay')],
      [entry(15, 'Low')],
      [entry(15, 'Great')],
    );
    expect(result.map((e) => e.mood), ['Great', 'Good']);
  });

  test('cloud replaces an older synced device entry', () {
    final result = mergeCheckInHistory([entry(15, 'Okay')], [entry(15, 'Good')], []);
    expect(result.single.mood, 'Good');
  });
}
