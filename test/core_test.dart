import 'package:flutter_test/flutter_test.dart';
import 'package:open_walk/core/daily_goal.dart';
import 'package:open_walk/core/formatters.dart';
import 'package:open_walk/core/walk_session.dart';

void main() {
  group('WalkSession', () {
    late DateTime now;
    late WalkSession session;
    void wait(int seconds) => now = now.add(Duration(seconds: seconds));

    setUp(() {
      now = DateTime(2026, 1, 1, 12);
      session = WalkSession(now: () => now);
    });

    test('does not count pauses as walking time', () {
      session.start();
      wait(60);
      session.pause();
      wait(300);
      expect(session.walkingTime.inSeconds, 60);
      session.resume();
      wait(30);
      expect(session.walkingTime.inSeconds, 90);
    });

    test('ignores commands that do not fit the state', () {
      session.pause();
      session.resume();
      expect(session.status, WalkStatus.idle);
      session.start();
      wait(10);
      session.start();
      expect(session.walkingTime.inSeconds, 10);
    });

    test('finish resets the walk', () {
      session.start();
      wait(10);
      session.finish();
      expect(session.status, WalkStatus.idle);
      expect(session.walkingTime, Duration.zero);
    });

    test('time never becomes negative when the clock moves back', () {
      session.start();
      wait(-3600);
      expect(session.walkingTime, Duration.zero);
    });
  });

  group('DailyGoal', () {
    test('counts progress and the remainder', () {
      final goal = DailyGoal(GoalType.distance, 6);
      expect(
          goal.progress(distanceKm: 1.5, steps: 0, time: Duration.zero), 0.25);
      expect(
          goal.remaining(distanceKm: 1.5, steps: 0, time: Duration.zero), 4.5);
      expect(goal.progress(distanceKm: 9, steps: 0, time: Duration.zero), 1);
      expect(goal.remaining(distanceKm: 9, steps: 0, time: Duration.zero), 0);
    });

    test('keeps the value within limits', () {
      expect(DailyGoal(GoalType.minutes, 0).value, 5);
      expect(DailyGoal(GoalType.distance, 999).value, 100);
    });
  });

  test('formats time and numbers', () {
    expect(formatDuration(const Duration(seconds: 65)), '01:05');
    expect(formatDuration(const Duration(seconds: 3661)), '1:01:01');
    expect(formatDecimal(1.5, 'en'), '1.50');
    expect(formatDecimal(1.5, 'ru'), '1,50');
  });
}
