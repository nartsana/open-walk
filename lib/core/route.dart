import 'daily_goal.dart';
import 'distance_tracker.dart';
import 'walk.dart';

/// A point of the route. A new segment begins after every pause.
class RoutePoint {
  const RoutePoint(this.fix, {required this.startsSegment});

  final GeoFix fix;
  final bool startsSegment;
}

/// Length of the way from [from] to [to] along the walked route, or null if one
/// of them is not on the route. Loops are cut where the route meets itself at
/// the ends only, so the real way back may be shorter.
double? distanceAlong(List<RoutePoint> route, GeoFix from, GeoFix to) {
  const nearby = 40.0;
  var length = 0.0;
  // Places on the route near both ends, and how far they are from the ends.
  final fromAt = <(double, double)>[];
  final toAt = <(double, double)>[];
  for (var i = 0; i < route.length; i++) {
    final fix = route[i].fix;
    if (i > 0) length += distanceBetween(route[i - 1].fix, fix);
    final toFrom = distanceBetween(fix, from);
    final toTo = distanceBetween(fix, to);
    if (toFrom <= nearby) fromAt.add((length, toFrom));
    if (toTo <= nearby) toAt.add((length, toTo));
  }
  double? best;
  for (final (a, gapA) in fromAt) {
    for (final (b, gapB) in toAt) {
      final distance = (a - b).abs() + gapA + gapB;
      if (best == null || distance < best) best = distance;
    }
  }
  return best;
}

/// True when going back now would be just enough to reach the goal.
bool isTimeToReturn(
    {required DailyGoal goal,
    required Totals today,
    required Totals walk,
    required double metersBack}) {
  if (metersBack < 200) return false;
  final left = goal.remaining(
      distanceKm: today.km, steps: today.steps, time: today.time);
  if (left <= 0) return false;
  if (goal.type == GoalType.distance) return left * 1000 <= metersBack;
  // How many steps or minutes the way back takes at the pace of this walk.
  if (walk.meters < 200) return false;
  final perMeter = goal.type == GoalType.steps
      ? walk.steps / walk.meters
      : walk.time.inSeconds / 60 / walk.meters;
  return left <= metersBack * perMeter;
}

/// Climb and descent in metres. GPS height jumps by several metres, so small
/// changes are ignored and the result is approximate.
({double up, double down}) elevation(List<RoutePoint> route) {
  const threshold = 8.0;
  var up = 0.0, down = 0.0;
  double? smooth;
  // The last turning point and the furthest height reached after it.
  var from = 0.0, to = 0.0;

  void count() {
    final change = to - from;
    if (change >= threshold) up += change;
    if (change <= -threshold) down -= change;
  }

  for (final point in route) {
    final altitude = point.fix.altitude;
    if (altitude == 0) continue; // unknown
    if (smooth == null || point.startsSegment) {
      count();
      smooth = from = to = altitude;
      continue;
    }
    smooth += (altitude - smooth) * 0.2;
    final rising = to >= from;
    if (rising ? smooth >= to : smooth <= to) {
      to = smooth;
    } else if ((smooth - to).abs() >= threshold ||
        (to - from).abs() < threshold && (smooth - from).abs() > (to - from).abs()) {
      count();
      if ((to - from).abs() >= threshold) from = to;
      to = smooth;
    }
  }
  count();
  return (up: up, down: down);
}

/// Rough estimate for a person of 70 kg: 0.7 kcal per kilogram and kilometre.
double estimateCalories(double meters) => meters / 1000 * 70 * 0.7;
