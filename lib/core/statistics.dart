import 'daily_goal.dart';
import 'walk.dart';

DateTime dayOf(DateTime time) => DateTime(time.year, time.month, time.day);

/// Not a Duration of 24 hours: some days are shorter or longer.
DateTime addDays(DateTime day, int count) =>
    DateTime(day.year, day.month, day.day + count);

class DayStats {
  const DayStats(this.day, this.totals, this.goal);

  final DateTime day;
  final Totals totals;

  /// The goal that was set on that day.
  final DailyGoal goal;

  bool get goalMet =>
      goal.remaining(
          distanceKm: totals.km, steps: totals.steps, time: totals.time) ==
      0;
}

/// All statistics are calculated from the list of finished walks.
class Statistics {
  Statistics(Iterable<Walk> walks, {required this.goal, required DateTime now})
      : today = dayOf(now),
        walks = walks.toList()
          ..sort((a, b) => a.startedAt.compareTo(b.startedAt)) {
    for (final walk in this.walks) {
      final day = dayOf(walk.startedAt);
      days[day] = DayStats(
          day,
          (days[day]?.totals ?? Totals.zero) + walk.totals,
          day == today ? goal : walk.goal ?? goal);
    }
  }

  /// Oldest first.
  final List<Walk> walks;
  final DailyGoal goal;
  final DateTime today;
  final days = <DateTime, DayStats>{};

  bool _met(DateTime day) => days[day]?.goalMet ?? false;

  /// From [from] up to but not including [to].
  Totals between(DateTime from, DateTime to) => walks
      .where((w) => !w.startedAt.isBefore(from) && w.startedAt.isBefore(to))
      .fold(Totals.zero, (sum, w) => sum + w.totals);

  int walksBetween(DateTime from, DateTime to) => walks
      .where((w) => !w.startedAt.isBefore(from) && w.startedAt.isBefore(to))
      .length;

  int goalsBetween(DateTime from, DateTime to) => days.values
      .where((d) => d.goalMet && !d.day.isBefore(from) && d.day.isBefore(to))
      .length;

  /// Days in a row with the goal completed. Today does not break the streak
  /// until it is over.
  int get streak {
    var day = _met(today) ? today : addDays(today, -1);
    var count = 0;
    while (_met(day)) {
      count++;
      day = addDays(day, -1);
    }
    return count;
  }

  int get bestStreak {
    var best = 0;
    for (final day in days.keys) {
      if (!_met(day) || _met(addDays(day, -1))) continue;
      var length = 0;
      for (var d = day; _met(d); d = addDays(d, 1)) {
        length++;
      }
      if (length > best) best = length;
    }
    return best;
  }

  static T? _best<T>(Iterable<T> items, num Function(T) value) {
    T? best;
    for (final item in items) {
      if (value(item) > 0 && (best == null || value(item) > value(best))) {
        best = item;
      }
    }
    return best;
  }

  Walk? get longestWalk => _best(walks, (w) => w.meters);
  Walk? get longestTime => _best(walks, (w) => w.walkingTime.inSeconds);

  /// Very short walks are not compared: their speed is not reliable.
  Walk? get fastestWalk => _best(
      walks.where((w) => w.meters >= 1000 && w.walkingTime.inMinutes >= 8),
      (w) => w.totals.averageKmh ?? 0);

  DayStats? get bestStepsDay => _best(days.values, (d) => d.totals.steps);
  DayStats? get bestDistanceDay => _best(days.values, (d) => d.totals.meters);

  /// Awards that have been earned, with the walk that completed each of them.
  Map<Award, Walk> get awards {
    final earned = <Award, Walk>{};
    void check(AwardKind kind, num value, Walk walk) {
      for (final award in Award.all) {
        if (award.kind == kind && value >= award.value) {
          earned.putIfAbsent(award, () => walk);
        }
      }
    }

    var meters = 0.0;
    var count = 0;
    final dayTotals = <DateTime, Totals>{};
    final streaks = <DateTime, int>{};
    for (final walk in walks) {
      final day = dayOf(walk.startedAt);
      final total = (dayTotals[day] ?? Totals.zero) + walk.totals;
      dayTotals[day] = total;
      check(AwardKind.walks, ++count, walk);
      check(AwardKind.totalKm, (meters += walk.meters) / 1000, walk);
      check(AwardKind.walkKm, walk.totals.km, walk);
      check(AwardKind.daySteps, total.steps, walk);
      if (DayStats(day, total, days[day]!.goal).goalMet) {
        final streak = (streaks[addDays(day, -1)] ?? 0) + 1;
        streaks[day] = streak;
        check(AwardKind.streak, streak, walk);
      }
    }
    return earned;
  }
}

enum AwardKind { walks, totalKm, walkKm, daySteps, streak }

class Award {
  const Award._(this.kind, this.value);

  final AwardKind kind;
  final int value;

  static const all = [
    Award._(AwardKind.walks, 1),
    Award._(AwardKind.walks, 10),
    Award._(AwardKind.walks, 50),
    Award._(AwardKind.walks, 100),
    Award._(AwardKind.totalKm, 10),
    Award._(AwardKind.totalKm, 50),
    Award._(AwardKind.totalKm, 100),
    Award._(AwardKind.totalKm, 500),
    Award._(AwardKind.totalKm, 1000),
    Award._(AwardKind.walkKm, 5),
    Award._(AwardKind.walkKm, 10),
    Award._(AwardKind.walkKm, 20),
    Award._(AwardKind.daySteps, 10000),
    Award._(AwardKind.daySteps, 20000),
    Award._(AwardKind.streak, 3),
    Award._(AwardKind.streak, 7),
    Award._(AwardKind.streak, 30),
    Award._(AwardKind.streak, 100),
  ];
}

enum PeriodKind { day, week, month, year, custom }

/// From [from] up to but not including [to].
class StatsPeriod {
  const StatsPeriod(this.kind, this.from, this.to);

  final PeriodKind kind;
  final DateTime from;
  final DateTime to;

  /// [firstWeekday] is 0 for Sunday, 1 for Monday, 6 for Saturday.
  factory StatsPeriod.around(PeriodKind kind, DateTime date, int firstWeekday) {
    final day = dayOf(date);
    switch (kind) {
      case PeriodKind.week:
        final from = addDays(day, -((day.weekday % 7 - firstWeekday + 7) % 7));
        return StatsPeriod(kind, from, addDays(from, 7));
      case PeriodKind.month:
        return StatsPeriod(kind, DateTime(day.year, day.month),
            DateTime(day.year, day.month + 1));
      case PeriodKind.year:
        return StatsPeriod(kind, DateTime(day.year), DateTime(day.year + 1));
      case PeriodKind.day:
      case PeriodKind.custom:
        return StatsPeriod(kind, day, addDays(day, 1));
    }
  }

  /// The neighbouring period: [direction] is 1 or -1.
  StatsPeriod shift(int direction, int firstWeekday) => StatsPeriod.around(
      kind, direction > 0 ? to : addDays(from, -1), firstWeekday);

  /// Parts of the period, one for each bar of the chart.
  List<StatsPeriod> get parts {
    final days = to.difference(from).inHours / 24;
    if (kind == PeriodKind.day || days < 1.5) return const [];
    final part = days <= 32
        ? PeriodKind.day
        : days <= 800
            ? PeriodKind.month
            : PeriodKind.year;
    final result = <StatsPeriod>[];
    var p = StatsPeriod.around(part, from, 1);
    while (p.from.isBefore(to)) {
      // The first and the last month of a custom period may be incomplete.
      result.add(StatsPeriod(
          part,
          p.from.isBefore(from) ? from : p.from,
          p.to.isAfter(to) ? to : p.to));
      p = p.shift(1, 1);
    }
    return result;
  }
}
