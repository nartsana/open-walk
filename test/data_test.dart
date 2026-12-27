import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:open_walk/core/daily_goal.dart';
import 'package:open_walk/core/diary.dart';
import 'package:open_walk/core/exports.dart';
import 'package:open_walk/core/route.dart';
import 'package:open_walk/core/walk.dart';
import 'package:open_walk/platform/walk_database.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'fakes.dart';

void main() {
  final start = DateTime(2026, 5, 1, 9, 30);
  final factory = databaseFactoryFfiNoIsolate;
  setUpAll(sqfliteFfiInit);

  final route = [
    RoutePoint(fixAt(0, start), startsSegment: true),
    RoutePoint(fixAt(20, start), startsSegment: false),
    RoutePoint(fixAt(500, start), startsSegment: true),
    RoutePoint(fixAt(520, start), startsSegment: false),
  ];
  const diary = Diary(feelingAfter: 5, energy: 3, note: 'Парк, "озеро"\nтепло');
  Walk walk({int? id}) => Walk(
      id: id,
      startedAt: start,
      endedAt: start.add(const Duration(hours: 1)),
      walkingTime: const Duration(minutes: 50),
      meters: 4321.5,
      steps: 6000,
      maxSpeed: 1.9,
      goal: DailyGoal(GoalType.steps, 7000),
      diary: diary);

  Future<WalkDatabase> memory() =>
      WalkDatabase.open(factory: factory, path: inMemoryDatabasePath);

  test('backup restores everything and adds nothing twice', () async {
    final db = await memory();
    final walks = decodeBackup(encodeBackup([(walk: walk(), route: route)]));
    expect(await db.addAll(walks), 1);
    expect(await db.addAll(walks), 0);
    final saved = (await db.finished()).single;
    expect(saved.meters, 4321.5);
    expect(saved.goal!.value, 7000);
    expect(saved.diary.note, diary.note);
    expect(saved.diary.feelingAfter, 5);
    expect(saved.diary.mood, isNull);
    final restored = await db.route(saved.id!);
    expect(restored.map((p) => p.startsSegment), [true, false, true, false]);
    expect(restored[2].fix.latitude, route[2].fix.latitude);
    await db.deleteAll();
    expect(await db.finished(), isEmpty);
    await db.close();
  });

  test('a wrong file is refused as a whole', () {
    for (final text in [
      '',
      'hello',
      '[]',
      '{"app":"other","format":1,"walks":[]}',
      '{"app":"open-walk","format":2,"walks":[]}',
      '{"app":"open-walk","format":1,"walks":[{"started_at":"x"}]}',
    ]) {
      expect(() => decodeBackup(text), throwsFormatException, reason: text);
    }
  });

  test('saving a walk does not erase its diary', () async {
    final db = await memory();
    final id = await db.create(walk());
    await db.saveDiary(id, diary);
    await db.save(walk(id: id), []);
    expect((await db.finished()).single.diary.energy, 3);
    await db.close();
  });

  test('CSV quotes text, GPX has segments', () {
    final csv = walksToCsv([walk()], List.filled(15, 'h'));
    expect(csv, contains('2026-05-01,09:30,10:30,4.322,6000,50.0,5.19,6.84'));
    expect(csv, contains('"Парк, ""озеро""\nтепло"'));
    final gpx = walkToGpx(walk(), route);
    expect('<trkseg>'.allMatches(gpx), hasLength(2));
    expect('</trkseg>'.allMatches(gpx), hasLength(2));
    expect('<trkpt'.allMatches(gpx), hasLength(4));
  });

  // The structure of the database in versions 0.2, 0.3 and in 0.4.
  for (final version in [1, 2]) {
    test('walks survive an update from database version $version', () async {
      final folder = await Directory.systemTemp.createTemp('open_walk');
      final path = '${folder.path}/walks.db';
      final old = await factory.openDatabase(path,
          options: OpenDatabaseOptions(
            version: version,
            onCreate: (db, _) async {
              await db.execute('''CREATE TABLE walks (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                started_at INTEGER NOT NULL, ended_at INTEGER,
                walking_ms INTEGER NOT NULL, meters REAL NOT NULL,
                steps INTEGER NOT NULL, max_speed REAL NOT NULL)''');
              await db.execute('''CREATE TABLE points (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                walk_id INTEGER NOT NULL REFERENCES walks(id) ON DELETE CASCADE,
                time INTEGER NOT NULL, latitude REAL NOT NULL,
                longitude REAL NOT NULL, altitude REAL NOT NULL,
                accuracy REAL NOT NULL
                ${version == 2 ? ', segment INTEGER NOT NULL DEFAULT 0' : ''})''');
            },
          ));
      await old.insert('walks', {
        'started_at': start.millisecondsSinceEpoch,
        'ended_at': start.millisecondsSinceEpoch + 1000,
        'walking_ms': 600000,
        'meters': 800.0,
        'steps': 1000,
        'max_speed': 1.5,
      });
      await old.insert('points', {
        'walk_id': 1,
        'time': 1,
        'latitude': 55.0,
        'longitude': 37.0,
        'altitude': 100.0,
        'accuracy': 5.0,
      });
      await old.close();

      final db = await WalkDatabase.open(factory: factory, path: path);
      final saved = (await db.finished()).single;
      expect(saved.meters, 800);
      expect(saved.goal, isNull);
      expect(await db.route(saved.id!), hasLength(1));
      await db.saveDiary(saved.id!, diary);
      expect((await db.finished()).single.diary.note, diary.note);
      await db.close();
      await folder.delete(recursive: true);
    });
  }
}
