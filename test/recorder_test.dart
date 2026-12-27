import 'package:flutter_test/flutter_test.dart';
import 'package:open_walk/core/route.dart';
import 'package:open_walk/core/walk.dart';
import 'package:open_walk/core/walk_recorder.dart';
import 'package:open_walk/core/walk_sensors.dart';
import 'package:open_walk/core/walk_session.dart';
import 'package:open_walk/platform/walk_database.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'fakes.dart';

void main() {
  late DateTime now;
  late FakeSensors sensors;
  late WalkDatabase db;
  late WalkRecorder recorder;

  void wait(int seconds) => now = now.add(Duration(seconds: seconds));
  WalkRecorder create() =>
      WalkRecorder(sensors: sensors, repository: db, now: () => now);

  setUp(() async {
    sqfliteFfiInit();
    now = DateTime(2026, 1, 1, 12);
    sensors = FakeSensors();
    db = await WalkDatabase.open(
        factory: databaseFactoryFfiNoIsolate, path: inMemoryDatabasePath);
    recorder = create();
    await recorder.init();
  });
  tearDown(() async {
    recorder.dispose();
    await db.close();
  });

  Future<void> walk(double from, double to) async {
    sensors.gps.add(fixAt(from, now));
    wait(30);
    sensors.gps.add(fixAt(to, now));
    sensors.step(50);
    await pumpEventQueue();
  }

  test('records a walk with a pause and saves it', () async {
    await recorder.start();
    await walk(0, 40);
    expect(recorder.gpsStatus, GpsStatus.active);
    await recorder.pause();
    await walk(40, 80); // not counted
    await recorder.resume();
    await walk(200, 240);
    await recorder.finish();

    expect(recorder.status, WalkStatus.idle);
    final saved = (await db.finished()).single;
    expect(saved.meters, closeTo(80, 0.5));
    expect(saved.steps, 100);
    expect(saved.walkingTime.inSeconds, 60);
    expect(await db.unfinished(), isNull);
    final route = await db.route(saved.id!);
    expect(route.map((p) => p.startsSegment), [true, false, true, false]);
    expect(recorder.today.meters, closeTo(80, 0.5));
    expect(recorder.today.averageKmh, closeTo(4.8, 0.05));
  });

  test('restores an interrupted walk as paused', () async {
    final id = await db.create(Walk(startedAt: now));
    await db.save(
        Walk(
            id: id,
            startedAt: now,
            meters: 1500,
            steps: 2000,
            walkingTime: const Duration(minutes: 20)),
        [RoutePoint(fixAt(0, now), startsSegment: true)]);
    wait(3600);
    final other = create();
    await other.init();
    expect(other.status, WalkStatus.paused);
    expect(other.restored, isTrue);
    expect(other.walk.meters, 1500);
    expect(other.route, hasLength(1));
    expect(other.walk.time.inMinutes, 20);
    await other.finish();
    expect((await db.finished()).single.steps, 2000);
    other.dispose();
  });

  test('works without GPS and picks it up later', () async {
    sensors.access = LocationAccess.denied;
    await recorder.start();
    expect(recorder.gpsStatus, GpsStatus.denied);
    sensors.step(10);
    await pumpEventQueue();
    expect(recorder.walk.steps, 10);

    sensors.access = LocationAccess.granted;
    await recorder.onAppResumed();
    expect(recorder.gpsStatus, GpsStatus.searching);
  });

  test('yesterday does not count towards today; delete works', () async {
    await recorder.start();
    await walk(0, 40);
    await recorder.finish();
    now = now.add(const Duration(days: 1));
    await recorder.onAppResumed();
    expect(recorder.today.meters, 0);
    final saved = (await db.finished()).single;
    await recorder.delete(saved.id!);
    expect(await db.finished(), isEmpty);
  });
}
