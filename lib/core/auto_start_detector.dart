import 'walk_sensors.dart';

/// Decides by steps alone that a walk has begun. GPS stays off meanwhile.
class AutoStartDetector {
  AutoStartDetector({DateTime? restAfter})
      : _last = restAfter,
        _needsRest = restAfter != null;

  /// Longer gaps between steps break the walk.
  static const maxGap = Duration(seconds: 20);

  /// Slower than this is wandering around the house, not a walk.
  static const minStepsPerMinute = 60;

  /// After the user has finished a walk a new one may begin only after a stop.
  static const rest = Duration(minutes: 1);

  DateTime? _start;
  DateTime? _last;
  bool _needsRest;

  /// Steps since the beginning of the current uninterrupted movement.
  int steps = 0;

  /// Returns true when the movement has lasted for [startAfter].
  bool add(StepEvent event, Duration startAfter) {
    final last = _last;
    final gap = last == null ? null : event.time.difference(last);
    if (gap != null && gap.isNegative) return false;
    _last = event.time;

    // A sleeping phone may report many steps at once after a long gap.
    final continuous = gap != null &&
        (gap <= maxGap ||
            event.count * 60 >= gap.inSeconds * minStepsPerMinute);
    if (_needsRest) {
      if (continuous || gap == null || gap < rest) return false;
      _needsRest = false;
    }
    if (!continuous || _start == null) {
      _start = event.time;
      steps = event.count;
      return false;
    }
    steps += event.count;
    final duration = event.time.difference(_start!);
    return duration >= startAfter &&
        steps * 60 >= duration.inSeconds * minStepsPerMinute;
  }
}
