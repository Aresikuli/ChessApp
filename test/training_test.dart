import 'package:flutter_test/flutter_test.dart';
import 'package:quiet_chess/domain/training.dart';

void main() {
  test('Glicko-2 published three-opponent example (tau 0.5)', () {
    final next = const Rating(1500, 200, .06).update([
      (rating: 1400.0, rd: 30.0, score: 1.0),
      (rating: 1550.0, rd: 100.0, score: 0.0),
      (rating: 1700.0, rd: 300.0, score: 0.0),
    ]);
    expect(next.value, closeTo(1464.06, .02));
    expect(next.rd, closeTo(151.52, .02));
    expect(next.sigma, closeTo(.059996, .000001));
  });
  test('skill estimate moves with evidence and uncertainty contracts', () {
    const r = Rating();
    final win = r.update([(rating: 1200.0, rd: 60.0, score: 1.0)]);
    final loss = r.update([(rating: 1200.0, rd: 60.0, score: 0.0)]);
    expect(win.value, greaterThan(r.value));
    expect(loss.value, lessThan(r.value));
    expect(loss.rd, lessThan(r.rd));
    expect(r.update([]).rd, greaterThan(r.rd));
  });
  final now = DateTime.utc(2026, 1, 1);
  test(
    'SM-2 successful recalls grow intervals, a lapse resets repetitions',
    () {
      var r = Review(now);
      for (final days in [1, 6, 15, 38]) {
        final last = r.due;
        r = r.grade(4, last);
        expect(r.days, days);
        expect(r.due.difference(last).inDays, days);
      }
      expect(r.mastered, isTrue);
      r = r.grade(2, r.due);
      expect(r.reps, 0);
      expect(r.mastered, isFalse);
      for (int i = 0; i < 8; i++) {
        r = r.grade(0, now);
      }
      expect(r.ease, 1.3);
      expect(r.due, now.add(const Duration(minutes: 10)));
    },
  );
  test(
    'target near 75%, then prioritize overdue items and exclude early reviews',
    () {
      final pool = [
        for (final n in [500, 1005, 1350])
          Drill('$n', Skill.tactics, '', n, '', [], '', ''),
      ];
      final p = Progress({}, {}, []);
      expect(p.recommend(pool, now)?.level, 1005);
      p.reviews['500'] = Review(now);
      expect(p.recommend(pool, now)?.level, 500);
      p.reviews['500'] = Review(now.add(const Duration(hours: 1)));
      p.ratings[Skill.tactics] = const Rating(1550);
      expect(p.recommend(pool, now)?.level, 1350);
    },
  );
}
