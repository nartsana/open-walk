import 'package:flutter_test/flutter_test.dart';
import 'package:open_walk/core/daily_goal.dart';
import 'package:open_walk/core/distance_tracker.dart';
import 'package:open_walk/core/route.dart';
import 'package:open_walk/core/walk.dart';
import 'package:open_walk/core/walk_announcer.dart';
import 'package:open_walk/core/walk_recorder.dart';
import 'package:open_walk/features/award_view.dart';
import 'package:open_walk/l10n/app_localizations.dart';
import 'package:flutter/widgets.dart' show Locale;

import 'fakes.dart';

void main() {
  final t0 = DateTime(2026, 1, 1, 12);
  List<RoutePoint> line(Iterable<int> places) => [
        for (final (i, p) in places.indexed)
          RoutePoint(fixAt(p.toDouble(), t0), startsSegment: i == 0),
      ];

  group('way back', () {
    test('follows the walked route', () {
      final route = line([for (var i = 0; i <= 100; i++) i * 10]);
      expect(distanceAlong(route, fixAt(1000, t0), fixAt(0, t0)),
          closeTo(1000, 20));
      // Halfway back over the same street only the rest is left.
      final back = line([
        for (var i = 0; i <= 100; i++) i * 10,
        for (var i = 99; i >= 50; i--) i * 10,
      ]);
      expect(
          distanceAlong(back, fixAt(500, t0), fixAt(0, t0)), closeTo(500, 20));
    });

    test('is unknown away from the route', () {
      final route = line([0, 10, 20]);
      expect(distanceAlong(route, fixAt(500, t0), fixAt(0, t0)), isNull);
    });

    test('is suggested when it is enough for the goal', () {
      bool time(GoalType type, double goal, double km) {
        final walk = Totals(km * 1000, (km * 1300).round(),
            Duration(minutes: (km * 12).round()));
        return isTimeToReturn(
            goal: DailyGoal(type, goal),
            today: walk,
            walk: walk,
            metersBack: km * 1000);
      }

      expect(time(GoalType.distance, 6, 2.9), isFalse);
      expect(time(GoalType.distance, 6, 3), isTrue);
      expect(time(GoalType.minutes, 60, 2), isFalse);
      expect(time(GoalType.minutes, 60, 2.6), isTrue);
      expect(time(GoalType.steps, 8000, 2.9), isFalse);
      expect(time(GoalType.steps, 8000, 3.2), isTrue);
      expect(time(GoalType.distance, 6, 6.5), isFalse);
    });
  });

  test('climb ignores GPS noise', () {
    RoutePoint at(int i, double altitude) => RoutePoint(
        GeoFix(
            latitude: 55 + i / 10000,
            longitude: 37,
            accuracy: 5,
            time: t0,
            altitude: altitude),
        startsSegment: i == 0);
    final flat = [for (var i = 0; i < 200; i++) at(i, 150 + (i.isEven ? 4 : -4))];
    expect(elevation(flat).up, 0);
    final hill = [
      for (var i = 0; i < 100; i++) at(i, 100.0 + i),
      for (var i = 100; i < 200; i++) at(i, 300.0 - i),
    ];
    expect(elevation(hill).up, closeTo(100, 15));
    expect(elevation(hill).down, closeTo(100, 15));
  });

  group('voice', () {
    late DateTime now;
    late FakeSensors sensors;
    late FakeAlerts alerts;
    late WalkRecorder recorder;
    late WalkAnnouncer announcer;
    var options = const VoiceOptions();
    var goal = DailyGoal(GoalType.distance, 6);
    var language = 'ru';
    String? voiceLanguage;
    var north = 0.0;

    setUp(() async {
      now = t0;
      north = 0;
      language = 'ru';
      voiceLanguage = null;
      options = const VoiceOptions();
      goal = DailyGoal(GoalType.distance, 6);
      sensors = FakeSensors();
      alerts = FakeAlerts();
      recorder = WalkRecorder(
          sensors: sensors, repository: MemoryRepository(), now: () => now);
      await recorder.init();
      announcer = WalkAnnouncer(
          recorder: recorder,
          alerts: alerts,
          options: () => options,
          goal: () => goal,
          texts: () => lookupAppLocalizations(Locale(language)),
          speechTexts: () =>
              lookupAppLocalizations(Locale(voiceLanguage ?? language)),
          awardName: awardName,
          now: () => now);
      await recorder.start();
    });
    tearDown(() {
      announcer.dispose();
      recorder.dispose();
    });

    Future<void> walk(double meters, {int direction = 1}) async {
      for (var m = 0.0; m < meters; m += 14) {
        now = now.add(const Duration(seconds: 10));
        north += 14 * direction;
        sensors.step(18, now);
        sensors.gps.add(fixAt(north, now));
        await pumpEventQueue(times: 3);
      }
    }

    test('speaks every kilometre with correct Russian endings', () async {
      await walk(1050);
      expect(alerts.spoken.single,
          startsWith('Пройдено 1 километр. Время 1'));
      expect(alerts.spoken.single, contains('Средняя скорость 5 километров в час'));
      expect(alerts.spoken.single, endsWith('До цели 5 километров'));
      await walk(1000);
      expect(alerts.spoken.last, startsWith('Пройдено 2 километра.'));
      final l = lookupAppLocalizations(const Locale('ru'));
      expect(l.sayKm(5.5, '5,5'), '5,5 километра');
      expect(l.sayKmh(5.2, '5,2'), '5,2 километра в час');
      expect(l.sayMinutes(21), '21 минута');
      expect(l.sayHours(2), '2 часа');
    });

    test('is silent when turned off, but still reminds', () async {
      options = const VoiceOptions(enabled: false);
      goal = DailyGoal(GoalType.distance, 1.5);
      await walk(700);
      expect(alerts.notified, isEmpty);
      await walk(150);
      expect(alerts.notified, ['Пора возвращаться']);
      await walk(800, direction: -1);
      expect(alerts.notified, ['Пора возвращаться', 'Цель выполнена']);
      expect(alerts.spoken, isEmpty);
    });

    test('tells about new awards once', () async {
      await walk(5100);
      await recorder.finish();
      await pumpEventQueue();
      expect(alerts.notified.last, 'Новая награда');
      expect(alerts.spoken.last,
          'Новая награда. Первая прогулка. 5 км за прогулку');
      final count = alerts.notified.length;
      await recorder.start();
      await walk(100);
      await recorder.finish();
      await pumpEventQueue();
      expect(alerts.notified, hasLength(count));
    });

    test('shows a notification when the phone has no voice', () async {
      alerts.hasVoice = false;
      language = 'ar';
      await walk(1050);
      expect(alerts.spoken, isEmpty);
      expect(alerts.notified, ['Open Walk']);
    });

    test('the voice may speak another language', () async {
      voiceLanguage = 'en';
      goal = DailyGoal(GoalType.distance, 0.5);
      await walk(550);
      expect(alerts.notified, contains('Цель выполнена'));
      expect(alerts.spoken, contains(startsWith('Goal reached.')));
    });

    test('says only what is chosen', () async {
      language = 'en';
      options = const VoiceOptions(everyKm: 0.5, time: false, speed: false);
      await walk(550);
      expect(alerts.spoken.single,
          'Distance: 0.5 kilometres. To your goal: 5.5 kilometres');
    });

    test('a wrong first point does not become the start', () async {
      await recorder.finish();
      north = 5000000;
      await recorder.start();
      sensors.gps.add(fixAt(north, now));
      north = 0;
      await walk(500);
      expect(recorder.metersBack, closeTo(500, 50));
    });

    test('own return point changes the way back', () async {
      await walk(1000);
      expect(recorder.metersBack, closeTo(1000, 20));
      recorder.setReturnPoint(55 + 800 / 111195.08, 37);
      expect(recorder.metersBack, closeTo(200, 20));
      expect(recorder.metersBackStraight, closeTo(200, 20));
      recorder.clearReturnPoint();
      expect(recorder.metersBack, closeTo(1000, 20));
    });
  });
}
