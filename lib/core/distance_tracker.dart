import 'dart:math';

/// One GPS measurement. Distances are in metres, speed is in metres a second.
class GeoFix {
  const GeoFix({
    required this.latitude,
    required this.longitude,
    required this.accuracy,
    required this.time,
    this.speed = 0,
    this.altitude = 0,
  });

  final double latitude;
  final double longitude;
  final double accuracy;
  final DateTime time;

  /// Zero also means "unknown".
  final double speed;
  final double altitude;
}

double distanceBetween(GeoFix a, GeoFix b) {
  const earthRadius = 6371008.8;
  double rad(double degrees) => degrees * pi / 180;
  final dLat = rad(b.latitude - a.latitude);
  final dLon = rad(b.longitude - a.longitude);
  final h = pow(sin(dLat / 2), 2) +
      cos(rad(a.latitude)) * cos(rad(b.latitude)) * pow(sin(dLon / 2), 2);
  return 2 * earthRadius * asin(min(1, sqrt(h)));
}

/// Turns raw GPS measurements into a walked distance, filtering out inaccurate
/// points, sudden jumps and drift while the phone lies still.
class DistanceTracker {
  DistanceTracker({this.meters = 0, this.maxSpeed = 0})
      : _confirmedMeters = meters,
        _confirmedMaxSpeed = maxSpeed;

  /// Less accurate points are ignored.
  static const maxAccuracy = 25.0;

  /// Shorter moves are treated as drift.
  static const minMove = 8.0;

  /// The same, when GPS says that the phone is not moving.
  static const minMoveWhenStill = 20.0;

  /// Faster than a sprint (29 km/h): a GPS jump or a vehicle.
  static const maxHumanSpeed = 8.0;

  double meters;
  double maxSpeed;

  double _confirmedMeters;
  double _confirmedMaxSpeed;

  /// Speed between the last two counted points. Unlike the speed reported by
  /// GPS, it cannot be wrong on some phones only.
  double lastLegSpeed = 0;

  /// The beginning of the last counted leg.
  GeoFix? legStart;

  /// Whether that leg is not connected with the previous one.
  bool startsSegment = true;

  bool _connected = false;
  GeoFix? _anchor;
  int _jumps = 0;
  final List<double> _speeds = [];
  DateTime? _lastFix;

  /// Returns true if the way from [legStart] to this point has been counted.
  /// A first point alone proves nothing: GPS often begins with a wrong one.
  bool add(GeoFix fix) {
    if (fix.accuracy > maxAccuracy) return false;
    _addSpeed(fix);

    final anchor = _anchor;
    if (anchor == null) {
      _anchor = fix;
      _connected = false;
      return false;
    }
    final seconds = fix.time.difference(anchor.time).inMilliseconds / 1000;
    if (seconds <= 0) return false;

    final moved = distanceBetween(anchor, fix);
    final threshold = [
      fix.speed < 0.3 ? minMoveWhenStill : minMove,
      anchor.accuracy,
      fix.accuracy,
    ].reduce(max);
    if (moved < threshold) {
      _jumps = 0;
      return false;
    }
    if (moved / seconds > maxHumanSpeed) {
      // A single jump is ignored. If the new place is confirmed, continue from
      // it, but do not count the way there.
      if (++_jumps < 3) return false;
      _jumps = 0;
      _anchor = fix;
      _connected = false;
      return false;
    }
    _jumps = 0;
    meters += moved;
    lastLegSpeed = moved / seconds;
    legStart = anchor;
    startsSegment = !_connected;
    _connected = true;
    _anchor = fix;
    return true;
  }

  /// Smoothed speed, or null if there were no recent GPS points.
  double? currentSpeed(DateTime now) {
    final last = _lastFix;
    if (last == null || now.difference(last).inSeconds.abs() > 25) return null;
    return _averageSpeed;
  }

  /// Call when it is certain that the user is walking.
  void confirm() {
    _confirmedMeters = meters;
    _confirmedMaxSpeed = maxSpeed;
  }

  /// Takes back everything since the last [confirm].
  void rollBack() {
    meters = _confirmedMeters;
    maxSpeed = _confirmedMaxSpeed;
  }

  /// Call on pause: the way made during a pause must not be counted.
  void breakTrack() {
    _anchor = null;
    _jumps = 0;
    _speeds.clear();
    _lastFix = null;
  }

  double get _averageSpeed =>
      _speeds.reduce((a, b) => a + b) / _speeds.length;

  void _addSpeed(GeoFix fix) {
    if (fix.speed.isNaN || fix.speed < 0 || fix.speed > maxHumanSpeed) return;
    _lastFix = fix.time;
    _speeds.add(fix.speed);
    if (_speeds.length > 5) _speeds.removeAt(0);
    if (_speeds.length == 5) maxSpeed = max(maxSpeed, _averageSpeed);
  }
}
