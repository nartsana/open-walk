import 'daily_goal.dart';
import 'diary.dart';
import 'route.dart';

/// A stored walk. [endedAt] is null while the walk is not finished.
class Walk {
  const Walk({
    this.id,
    required this.startedAt,
    this.endedAt,
    this.walkingTime = Duration.zero,
    this.meters = 0,
    this.steps = 0,
    this.maxSpeed = 0,
    this.goal,
    this.diary = const Diary(),
  });

  final int? id;
  final DateTime startedAt;
  final DateTime? endedAt;
  final Duration walkingTime;
  final double meters;
  final int steps;

  /// Metres a second.
  final double maxSpeed;

  /// The daily goal at the time of the walk. Unknown for the oldest walks.
  final DailyGoal? goal;
  final Diary diary;

  Totals get totals => Totals(meters, steps, walkingTime);
}

class Totals {
  const Totals(this.meters, this.steps, this.time);

  static const zero = Totals(0, 0, Duration.zero);

  final double meters;
  final int steps;
  final Duration time;

  double get km => meters / 1000;

  /// Average speed in km/h, or null while there is nothing to calculate from.
  double? get averageKmh =>
      meters == 0 || time.inSeconds == 0 ? null : meters / time.inSeconds * 3.6;

  Totals operator +(Totals other) =>
      Totals(meters + other.meters, steps + other.steps, time + other.time);
}

typedef WalkWithRoute = ({Walk walk, List<RoutePoint> route});

abstract interface class WalkRepository {
  /// Returns the id of the new walk.
  Future<int> create(Walk walk);

  /// Saves the walk together with the new points of its route. The diary is
  /// saved separately and stays as it is.
  Future<void> save(Walk walk, List<RoutePoint> newPoints);

  Future<void> saveDiary(int walkId, Diary diary);

  /// Adds walks from a backup, except those that are already here. Returns how
  /// many were added.
  Future<int> addAll(List<WalkWithRoute> walks);

  Future<void> delete(int id);

  Future<void> deleteAll();

  Future<List<RoutePoint>> route(int walkId);

  Future<Walk?> unfinished();

  /// Newest first.
  Future<List<Walk>> finished({DateTime? since});
}
