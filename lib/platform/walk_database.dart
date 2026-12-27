import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../core/daily_goal.dart';
import '../core/diary.dart';
import '../core/distance_tracker.dart';
import '../core/route.dart';
import '../core/walk.dart';

/// Walks in an SQLite file inside the private folder of the app.
class WalkDatabase implements WalkRepository {
  WalkDatabase._(this._db);

  final Database _db;

  static const _version3 = [
    'goal_type TEXT',
    'goal_value REAL',
    'feeling_before INTEGER',
    'feeling_after INTEGER',
    'energy INTEGER',
    'mood INTEGER',
    'fatigue INTEGER',
    'note TEXT',
  ];

  static Future<WalkDatabase> open(
      {DatabaseFactory? factory, String? path}) async {
    final db = await (factory ?? databaseFactory).openDatabase(
      path ?? p.join(await getDatabasesPath(), 'walks.db'),
      options: OpenDatabaseOptions(
        version: 3,
        onUpgrade: (db, old, _) async {
          if (old < 2) {
            await db.execute('ALTER TABLE points '
                'ADD COLUMN segment INTEGER NOT NULL DEFAULT 0');
          }
          if (old < 3) {
            for (final column in _version3) {
              await db.execute('ALTER TABLE walks ADD COLUMN $column');
            }
          }
        },
        onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
        onCreate: (db, _) async {
          await db.execute('''
            CREATE TABLE walks (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              started_at INTEGER NOT NULL,
              ended_at INTEGER,
              walking_ms INTEGER NOT NULL,
              meters REAL NOT NULL,
              steps INTEGER NOT NULL,
              max_speed REAL NOT NULL,
              ${_version3.join(',\n')}
            )''');
          await db.execute('''
            CREATE TABLE points (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              walk_id INTEGER NOT NULL REFERENCES walks(id) ON DELETE CASCADE,
              time INTEGER NOT NULL,
              latitude REAL NOT NULL,
              longitude REAL NOT NULL,
              altitude REAL NOT NULL,
              accuracy REAL NOT NULL,
              segment INTEGER NOT NULL DEFAULT 0
            )''');
          await db.execute('CREATE INDEX points_walk ON points(walk_id)');
          await db.execute('CREATE INDEX walks_start ON walks(started_at)');
        },
      ),
    );
    return WalkDatabase._(db);
  }

  Future<void> close() => _db.close();

  @override
  Future<int> create(Walk walk) => _db.insert('walks', _toRow(walk));

  @override
  Future<void> save(Walk walk, List<RoutePoint> newPoints) =>
      _db.transaction((txn) async {
        await txn.update('walks', _toRow(walk),
            where: 'id = ?', whereArgs: [walk.id]);
        await _addPoints(txn, walk.id!, newPoints);
      });

  static Future<void> _addPoints(
      Transaction txn, int walkId, List<RoutePoint> points) async {
    final batch = txn.batch();
    for (final RoutePoint(fix: point, :startsSegment) in points) {
          batch.insert('points', {
            'walk_id': walkId,
            'time': point.time.millisecondsSinceEpoch,
            'latitude': point.latitude,
            'longitude': point.longitude,
            'altitude': point.altitude,
            'accuracy': point.accuracy,
            'segment': startsSegment ? 1 : 0,
          });
        }
    await batch.commit(noResult: true);
  }

  @override
  Future<void> saveDiary(int walkId, Diary diary) => _db.update(
      'walks', diary.toMap(),
      where: 'id = ?', whereArgs: [walkId]);

  @override
  Future<int> addAll(List<WalkWithRoute> walks) =>
      _db.transaction((txn) async {
        var added = 0;
        for (final (:walk, :route) in walks) {
          final same = await txn.query('walks',
              columns: ['id'],
              where: 'started_at = ?',
              whereArgs: [walk.startedAt.millisecondsSinceEpoch],
              limit: 1);
          if (same.isNotEmpty) continue;
          final id = await txn
              .insert('walks', {..._toRow(walk), ...walk.diary.toMap()});
          await _addPoints(txn, id, route);
          added++;
        }
        return added;
      });

  @override
  Future<void> deleteAll() => _db.transaction((txn) async {
        await txn.delete('points');
        await txn.delete('walks');
      });

  @override
  Future<void> delete(int id) =>
      _db.delete('walks', where: 'id = ?', whereArgs: [id]);

  @override
  Future<List<RoutePoint>> route(int walkId) async {
    final rows = await _db.query('points',
        where: 'walk_id = ?', whereArgs: [walkId], orderBy: 'id');
    double number(Object? value) => (value as num).toDouble();
    return [
      for (final row in rows)
        RoutePoint(
          GeoFix(
            latitude: number(row['latitude']),
            longitude: number(row['longitude']),
            altitude: number(row['altitude']),
            accuracy: number(row['accuracy']),
            time: DateTime.fromMillisecondsSinceEpoch(row['time'] as int),
          ),
          startsSegment: row['segment'] == 1,
        ),
    ];
  }

  @override
  Future<Walk?> unfinished() async {
    final rows = await _db.query('walks',
        where: 'ended_at IS NULL', orderBy: 'started_at DESC', limit: 1);
    return rows.isEmpty ? null : _fromRow(rows.first);
  }

  @override
  Future<List<Walk>> finished({DateTime? since}) async {
    final rows = await _db.query('walks',
        where: 'ended_at IS NOT NULL AND started_at >= ?',
        whereArgs: [since?.millisecondsSinceEpoch ?? 0],
        orderBy: 'started_at DESC');
    return rows.map(_fromRow).toList();
  }

  static Map<String, Object?> _toRow(Walk walk) => {
        'started_at': walk.startedAt.millisecondsSinceEpoch,
        'ended_at': walk.endedAt?.millisecondsSinceEpoch,
        'walking_ms': walk.walkingTime.inMilliseconds,
        'meters': walk.meters,
        'steps': walk.steps,
        'max_speed': walk.maxSpeed,
        'goal_type': walk.goal?.type.name,
        'goal_value': walk.goal?.value,
      };

  static Walk _fromRow(Map<String, Object?> row) {
    final ended = row['ended_at'] as int?;
    return Walk(
      id: row['id'] as int,
      startedAt: DateTime.fromMillisecondsSinceEpoch(row['started_at'] as int),
      endedAt:
          ended == null ? null : DateTime.fromMillisecondsSinceEpoch(ended),
      walkingTime: Duration(milliseconds: row['walking_ms'] as int),
      meters: (row['meters'] as num).toDouble(),
      steps: row['steps'] as int,
      maxSpeed: (row['max_speed'] as num).toDouble(),
      goal: DailyGoal.stored(row['goal_type'], row['goal_value']),
      diary: Diary.fromMap(row),
    );
  }
}
