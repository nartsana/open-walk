enum WalkStatus { idle, recording, paused }

/// State and timer of the current walk.
class WalkSession {
  WalkSession({DateTime Function()? now}) : _now = now ?? DateTime.now;

  final DateTime Function() _now;

  WalkStatus _status = WalkStatus.idle;
  Duration _accumulated = Duration.zero;
  DateTime? _resumedAt;

  WalkStatus get status => _status;

  /// Walking time without pauses.
  Duration get walkingTime {
    final since = _resumedAt;
    if (since == null) return _accumulated;
    final running = _now().difference(since);
    // The phone clock may be moved back during a walk.
    return running.isNegative ? _accumulated : _accumulated + running;
  }

  void start() {
    if (_status != WalkStatus.idle) return;
    _accumulated = Duration.zero;
    _resumedAt = _now();
    _status = WalkStatus.recording;
  }

  /// [at] is a moment in the past if the pause was noticed later.
  void pause({DateTime? at}) {
    if (_status != WalkStatus.recording) return;
    final late = at == null ? Duration.zero : _now().difference(at);
    final before = _accumulated;
    _accumulated = walkingTime;
    if (late > Duration.zero) {
      _accumulated -= late;
      if (_accumulated < before) _accumulated = before;
    }
    _resumedAt = null;
    _status = WalkStatus.paused;
  }

  void resume() {
    if (_status != WalkStatus.paused) return;
    _resumedAt = _now();
    _status = WalkStatus.recording;
  }

  void finish() {
    if (_status == WalkStatus.idle) return;
    _accumulated = Duration.zero;
    _resumedAt = null;
    _status = WalkStatus.idle;
  }

  /// Brings back a walk that was interrupted by a crash. It stays paused until
  /// the user decides what to do with it.
  void restore(Duration walkingTime) {
    if (_status != WalkStatus.idle) return;
    _accumulated = walkingTime;
    _status = WalkStatus.paused;
  }
}
