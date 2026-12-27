import 'package:flutter_test/flutter_test.dart';
import 'package:open_walk/core/walk_options.dart';
import 'package:open_walk/core/walk_recorder.dart';
import 'package:open_walk/core/walk_sensors.dart';
import 'package:open_walk/core/walk_session.dart';

import 'fakes.dart';

void main() {
  late DateTime now;
  late FakeSensors sensors;
  late MemoryRepository repository;
  late WalkOptions options;
  late WalkRecorder recorder;
  var north = 0.0;

  setUp(() async {
    now = DateTime(2026, 1, 1, 12);
    north = 0;
    sensors = FakeSensors();
    repository = MemoryRepository();
    options = const WalkOptions();
    recorder = WalkRecorder(
        sensors: sensors,
        repository: repository,
        options: () => options,
        now: () => now);
    await recorder.init();
  });
  tearDown(() => recorder.dispose());

  /// Simulates [seconds] of movement in steps of five seconds.
  Future<void> live(int seconds,
      {double speed = 0, int stepsPer5s = 0, double? reported}) async {
    for (var t = 0; t < seconds; t += 5) {
      now = now.add(const Duration(seconds: 5));
      north += speed * 5;
      if (stepsPer5s > 0) sensors.step(stepsPer5s, now);
      sensors.gps.add(fixAt(north, now, speed: reported ?? speed));
      await pumpEventQueue();
      await recorder.tick();
      await pumpEventQueue();
    }
  }

  Future<void> walk(int seconds) => live(seconds, speed: 1.4, stepsPer5s: 9);

  test('pauses when standing, does not count that time, resumes on steps',
      () async {
    await recorder.start();
    await walk(300);
    await live(120);
    expect(recorder.status, WalkStatus.paused);
    expect(recorder.autoPause, AutoPauseReason.still);
    expect(recorder.gpsStatus, GpsStatus.off);
    expect(recorder.walk.time.inSeconds, closeTo(300, 5));
    expect(sensors.work, BackgroundWork.autoPaused);
    expect(sensors.keepAwake, isFalse);

    sensors.step(3); // a couple of steps on the spot
    await pumpEventQueue();
    expect(recorder.status, WalkStatus.paused);

    await walk(300);
    expect(recorder.status, WalkStatus.recording);
    expect(recorder.walk.time.inSeconds, closeTo(600, 15));
    expect(recorder.walk.meters, closeTo(840, 40));
  });

  test('does not pause when turned off or paused by the user', () async {
    options = const WalkOptions(autoPause: false);
    await recorder.start();
    await live(600);
    expect(recorder.status, WalkStatus.recording);
    await recorder.pause();
    expect(sensors.work, isNull);
    await walk(60);
    expect(recorder.status, WalkStatus.paused);
  });

  test('does not pause without steps while GPS shows walking', () async {
    await recorder.start();
    await live(600, speed: 1.3);
    expect(recorder.status, WalkStatus.recording);
    expect(recorder.walk.meters, closeTo(780, 30));
  });

  for (final speed in [5.0, 15.0]) {
    test('takes a ride at $speed m/s for a vehicle', () async {
      await recorder.start();
      await walk(300);
      final before = recorder.walk.meters;
      await live(300, speed: speed);
      expect(recorder.autoPause, AutoPauseReason.vehicle);
      expect(recorder.walk.meters, closeTo(before, 1));
      expect(recorder.walk.time.inSeconds, closeTo(300, 10));
      await walk(300);
      expect(recorder.status, WalkStatus.recording);
      expect(recorder.walk.meters, closeTo(840, 40));
    });
  }

  test('a wrong speed from GPS does not turn walking into a ride', () async {
    await recorder.start();
    await live(300, speed: 1.4, reported: 5);
    expect(recorder.status, WalkStatus.recording);
    expect(recorder.walk.meters, closeTo(420, 20));
  });

  test('running is not a vehicle', () async {
    await recorder.start();
    await live(300, speed: 3.5, stepsPer5s: 14);
    expect(recorder.status, WalkStatus.recording);
    expect(recorder.walk.meters, closeTo(1050, 30));
  });

  test('tracks nothing between walks by default', () async {
    await recorder.onAppResumed();
    await walk(600);
    expect(recorder.status, WalkStatus.idle);
    expect(recorder.waiting, isFalse);
    expect(sensors.work, isNull);
    expect(sensors.modes, isEmpty);
    expect(sensors.stepEvents.hasListener, isFalse);
  });

  group('automatic start', () {
    setUp(() async {
      options = const WalkOptions(autoStart: true);
      await recorder.onAppResumed();
    });

    test('starts after two minutes of walking, ends after a long stop',
        () async {
      expect(sensors.work, BackgroundWork.waiting);
      await walk(60);
      await live(60);
      await walk(90);
      expect(recorder.status, WalkStatus.idle);
      expect(sensors.modes, isEmpty, reason: 'GPS must be off');
      await walk(60);
      expect(recorder.status, WalkStatus.recording);
      expect(recorder.walk.steps, greaterThan(200));

      await walk(300);
      await live(700);
      expect(recorder.status, WalkStatus.idle);
      expect(recorder.waiting, isTrue);
      final saved = (await repository.finished()).single;
      expect(saved.meters, closeTo(450, 60));
      expect(now.difference(saved.endedAt!).inMinutes, greaterThan(9));
    });

    test('after the user finished, waits for a stop first', () async {
      await walk(300);
      await recorder.finish();
      await walk(300);
      expect(recorder.status, WalkStatus.idle);
      await live(120);
      await walk(200);
      expect(recorder.status, WalkStatus.recording);
    });

    test('stops tracking at once when turned off', () async {
      options = const WalkOptions();
      await recorder.onOptionsChanged();
      expect(recorder.waiting, isFalse);
      expect(sensors.work, isNull);
      expect(sensors.stepEvents.hasListener, isFalse);
    });

    test('understands steps reported at once by a sleeping phone', () async {
      sensors.step(1, now);
      now = now.add(const Duration(minutes: 4));
      sensors.step(420, now);
      await pumpEventQueue();
      expect(recorder.status, WalkStatus.recording);
    });
  });

  test('changes the GPS mode during a walk', () async {
    await recorder.start();
    options = const WalkOptions(gpsMode: GpsMode.economy);
    await recorder.onOptionsChanged();
    expect(sensors.modes, [GpsMode.balanced, GpsMode.economy]);
  });
}
