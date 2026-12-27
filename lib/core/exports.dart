import 'dart:convert';

import 'daily_goal.dart';
import 'diary.dart';
import 'distance_tracker.dart';
import 'route.dart';
import 'walk.dart';

/// A table for Excel and similar programs. [header] has 15 names.
String walksToCsv(List<Walk> walks, List<String> header) {
  String cell(Object? value) {
    final text = '${value ?? ''}';
    return text.contains(RegExp('[",\r\n]'))
        ? '"${text.replaceAll('"', '""')}"'
        : text;
  }

  String two(int n) => n.toString().padLeft(2, '0');
  String date(DateTime d) => '${d.year}-${two(d.month)}-${two(d.day)}';
  String time(DateTime? d) =>
      d == null ? '' : '${two(d.hour)}:${two(d.minute)}';

  final rows = [
    header,
    for (final w in walks)
      [
        date(w.startedAt),
        time(w.startedAt),
        time(w.endedAt),
        (w.meters / 1000).toStringAsFixed(3),
        w.steps,
        (w.walkingTime.inSeconds / 60).toStringAsFixed(1),
        w.totals.averageKmh?.toStringAsFixed(2),
        (w.maxSpeed * 3.6).toStringAsFixed(2),
        // Without a stored goal nothing is known about that day.
        w.goal == null ? null : '${w.goal!.value} ${w.goal!.type.name}',
        for (final key in Diary.markKeys) w.diary.toMap()[key],
        w.diary.note,
      ],
  ];
  // The mark at the beginning tells Excel that the text is in Unicode.
  return '\uFEFF${rows.map((r) => r.map(cell).join(',')).join('\r\n')}\r\n';
}

/// A route for maps and other sport programs.
String walkToGpx(Walk walk, List<RoutePoint> route) {
  final out = StringBuffer('''
<?xml version="1.0" encoding="UTF-8"?>
<gpx version="1.1" creator="Open Walk" xmlns="http://www.topografix.com/GPX/1/1">
  <trk>
    <name>${walk.startedAt.toIso8601String().substring(0, 16)}</name>
''');
  for (final (i, point) in route.indexed) {
    if (i == 0 || point.startsSegment) {
      if (i > 0) out.writeln('    </trkseg>');
      out.writeln('    <trkseg>');
    }
    final fix = point.fix;
    out
      ..write('      <trkpt lat="${fix.latitude.toStringAsFixed(7)}" '
          'lon="${fix.longitude.toStringAsFixed(7)}">')
      ..write(fix.altitude == 0
          ? ''
          : '<ele>${fix.altitude.toStringAsFixed(1)}</ele>')
      ..writeln('<time>${fix.time.toUtc().toIso8601String()}</time></trkpt>');
  }
  if (route.isNotEmpty) out.writeln('    </trkseg>');
  out.write('  </trk>\n</gpx>\n');
  return out.toString();
}

const _format = 1;

String encodeBackup(List<WalkWithRoute> walks) => jsonEncode({
      'app': 'open-walk',
      'format': _format,
      'walks': [
        for (final (:walk, :route) in walks)
          {
            'started_at': walk.startedAt.millisecondsSinceEpoch,
            'ended_at': walk.endedAt?.millisecondsSinceEpoch,
            'walking_ms': walk.walkingTime.inMilliseconds,
            'meters': walk.meters,
            'steps': walk.steps,
            'max_speed': walk.maxSpeed,
            'goal_type': walk.goal?.type.name,
            'goal_value': walk.goal?.value,
            ...walk.diary.toMap(),
            'points': [
              for (final RoutePoint(:fix, :startsSegment) in route)
                [
                  fix.time.millisecondsSinceEpoch,
                  fix.latitude,
                  fix.longitude,
                  fix.altitude,
                  fix.accuracy,
                  startsSegment ? 1 : 0,
                ],
            ],
          },
      ],
    });

/// Throws [FormatException] if the file is damaged or is not a backup.
List<WalkWithRoute> decodeBackup(String text) {
  try {
    final data = jsonDecode(text) as Map<String, dynamic>;
    if (data['app'] != 'open-walk' || (data['format'] as int) > _format) {
      throw const FormatException('Not a backup of this app');
    }
    double number(Object? value) {
      final result = (value as num).toDouble();
      if (!result.isFinite) throw const FormatException('Bad number');
      return result;
    }

    DateTime time(Object? value) =>
        DateTime.fromMillisecondsSinceEpoch(value as int);

    return [
      for (final w in (data['walks'] as List).cast<Map<String, dynamic>>())
        (
          walk: Walk(
            startedAt: time(w['started_at']),
            endedAt: time(w['ended_at']),
            walkingTime: Duration(milliseconds: w['walking_ms'] as int),
            meters: number(w['meters']),
            steps: w['steps'] as int,
            maxSpeed: number(w['max_speed']),
            goal: DailyGoal.stored(w['goal_type'], w['goal_value']),
            diary: Diary.fromMap(w),
          ),
          route: [
            for (final p in (w['points'] as List).cast<List<dynamic>>())
              RoutePoint(
                GeoFix(
                  time: time(p[0]),
                  latitude: number(p[1]),
                  longitude: number(p[2]),
                  altitude: number(p[3]),
                  accuracy: number(p[4]),
                ),
                startsSegment: p[5] == 1,
              ),
          ],
        ),
    ];
  } on FormatException {
    rethrow;
  } catch (e) {
    // Wrong types or missing fields.
    throw FormatException('Damaged backup: $e');
  }
}
