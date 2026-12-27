import 'package:flutter_test/flutter_test.dart';
import 'package:open_walk/core/daily_goal.dart';
import 'package:open_walk/core/statistics.dart';
import 'package:open_walk/core/walk.dart';

void main() {
  final today = DateTime(2026, 12, 27, 15);
  final goal = DailyGoal(GoalType.distance, 6);
  var id = 0;
  Walk walk(int daysAgo, double km, {DailyGoal? own, int steps = 0}) => Walk(
      id: ++id,
      startedAt: DateTime(2026, 12, 27 - daysAgo, 10, id % 60),
      endedAt: DateTime(2026, 12, 27 - daysAgo, 12),
      meters: km * 1000,
      steps: steps,
      walkingTime: Duration(minutes: (km * 12).round()),
      goal: own);
  Statistics stats(List<Walk> walks) =>
      Statistics(walks, goal: goal, now: today);
  setUp(() => id = 0);

  test('streak: today does not break it until the day is over', () {
    expect(stats([walk(1, 6), walk(2, 7), walk(3, 6)]).streak, 3);
    expect(stats([walk(0, 1), walk(1, 6), walk(2, 7)]).streak, 2);
    expect(stats([walk(0, 6), walk(1, 6)]).streak, 2);
    expect(stats([walk(0, 6), walk(2, 6)]).streak, 1);
    expect(stats([walk(2, 6), walk(3, 6)]).streak, 0);
    expect(stats([]).streak, 0);
  });

  test('several walks of a day are added up', () {
    final s = stats([walk(0, 2.5), walk(0, 3.5), walk(1, 5)]);
    expect(s.streak, 1);
    expect(s.days, hasLength(2));
  });

  test('past days are judged by the goal of that time', () {
    final small = DailyGoal(GoalType.distance, 3);
    final s = stats([walk(1, 3, own: small), walk(2, 3)]);
    expect(s.streak, 1);
    expect(s.bestStreak, 1);
  });

  test('best streak and records', () {
    final s = stats([
      for (final d in [10, 11, 12, 13]) walk(d, 6),
      walk(1, 6),
      walk(5, 12.5, steps: 16000),
    ]);
    expect(s.bestStreak, 4);
    expect(s.longestWalk!.meters, 12500);
    expect(s.bestStepsDay!.totals.steps, 16000);
    expect(s.fastestWalk!.totals.averageKmh, closeTo(5, 0.1));
  });

  test('streak across the change to summer time and the new year', () {
    final walks = [
      for (final d in [DateTime(2025, 12, 31), DateTime(2026), DateTime(2026, 1, 2)])
        Walk(id: ++id, startedAt: d, endedAt: d, meters: 7000)
    ];
    expect(stats(walks).bestStreak, 3);
  });

  test('awards point to the walk that earned them', () {
    final s = stats([
      walk(3, 6),
      walk(2, 6, steps: 9000),
      walk(1, 6),
      walk(1, 1, steps: 10000),
    ]);
    Walk? by(AwardKind kind, int value) => s.awards.entries
        .where((e) => e.key.kind == kind && e.key.value == value)
        .firstOrNull
        ?.value;
    expect(by(AwardKind.walks, 1)!.id, 1);
    expect(by(AwardKind.walkKm, 5)!.id, 1);
    expect(by(AwardKind.totalKm, 10)!.id, 2);
    expect(by(AwardKind.streak, 3)!.id, 3);
    expect(by(AwardKind.daySteps, 10000)!.id, 4);
    expect(by(AwardKind.walkKm, 10), isNull);
  });

  group('periods', () {
    test('week begins according to the language', () {
      expect(StatsPeriod.around(PeriodKind.week, today, 1).from,
          DateTime(2026, 12, 21));
      expect(StatsPeriod.around(PeriodKind.week, today, 0).from,
          DateTime(2026, 12, 27));
      expect(StatsPeriod.around(PeriodKind.week, today, 6).from,
          DateTime(2026, 12, 26));
    });

    test('have the right parts', () {
      expect(StatsPeriod.around(PeriodKind.day, today, 1).parts, isEmpty);
      expect(StatsPeriod.around(PeriodKind.week, today, 1).parts, hasLength(7));
      final month = StatsPeriod.around(PeriodKind.month, today, 1);
      expect(month.parts, hasLength(31));
      expect(month.shift(-1, 1).parts, hasLength(30));
      expect(month.shift(1, 1).from, DateTime(2027));
      expect(
          StatsPeriod.around(PeriodKind.year, today, 1).parts, hasLength(12));
      final custom = StatsPeriod(
          PeriodKind.custom, DateTime(2026, 1, 15), DateTime(2026, 3, 10));
      expect(custom.parts.map((p) => p.from),
          [DateTime(2026, 1, 15), DateTime(2026, 2), DateTime(2026, 3)]);
      expect(custom.parts.last.to, DateTime(2026, 3, 10));
    });

    test('totals', () {
      final s = stats([walk(0, 6), walk(1, 2), walk(10, 5)]);
      final week = StatsPeriod.around(PeriodKind.week, today, 1);
      expect(s.between(week.from, week.to).km, closeTo(8, 0.001));
      expect(s.walksBetween(week.from, week.to), 2);
      expect(s.goalsBetween(week.from, week.to), 1);
    });
  });
}
