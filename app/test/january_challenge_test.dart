import 'package:flutter_test/flutter_test.dart';
import 'package:ask_the_village/widgets/december_challenge_screen.dart';

void main() {
  test('January challenge has a distinct set of 20 activities and starts January 1', () {
    expect(januaryChallenge.length, 20);
    expect(januaryChallenge.map((d) => d.action).toSet().length, 20);
    expect(publishedChallengeMonth(DateTime(2026,12,31,23,59)), '2026-12');
    expect(publishedChallengeMonth(DateTime(2027,1,1)), '2027-01');
    expect(decemberChallenge.length, 20);
  });
}
