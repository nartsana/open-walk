import 'package:flutter/foundation.dart';

enum WalkStatus { idle, recording, paused }

/// State of the current walk. Contains no GPS or sensor code: in stage 2 the
/// sources of distance and steps will feed this class.
class WalkSession extends ChangeNotifier {
  WalkSession({DateTime Function()? now}) : _now = now ?? DateTime.now;

  final DateTime Function() _now;

  WalkStatus _status = WalkStatus.idle;
  Duration _accumulated = Duration.zero;
  DateTime? _resumedAt;

  WalkStatus get status => _status;

  double get distanceKm => 0;
  int get steps => 0;

  /// Walking time without pauses.
  Duration get walkingTime {
    final since = _resumedAt;
    if (since == null) return _accumulated;
    final running = _now().difference(since);
    // The phone clock may be moved back during a walk.
    return running.isNegative ? _accumulated : _accumulated + running;
  }

  /// Average speed in km/h, or null while there is nothing to calculate from.
  double? get averageSpeedKmh {
    final seconds = walkingTime.inSeconds;
    if (seconds == 0 || distanceKm == 0) return null;
    return distanceKm / (seconds / Duration.secondsPerHour);
  }

  void start() {
    if (_status != WalkStatus.idle) return;
    _accumulated = Duration.zero;
    _resumedAt = _now();
    _setStatus(WalkStatus.recording);
  }

  void pause() {
    if (_status != WalkStatus.recording) return;
    _accumulated = walkingTime;
    _resumedAt = null;
    _setStatus(WalkStatus.paused);
  }

  void resume() {
    if (_status != WalkStatus.paused) return;
    _resumedAt = _now();
    _setStatus(WalkStatus.recording);
  }

  void finish() {
    if (_status == WalkStatus.idle) return;
    _accumulated = Duration.zero;
    _resumedAt = null;
    _setStatus(WalkStatus.idle);
  }

  void _setStatus(WalkStatus value) {
    _status = value;
    notifyListeners();
  }
}
