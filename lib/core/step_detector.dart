import 'dart:math';

/// Counts steps by the swaying of the phone. Used only on phones without a
/// built-in step sensor, and is less accurate than that sensor.
class StepDetector {
  static const _threshold = 1.0; // m/s²
  static const _minInterval = 0.3; // seconds
  static const _maxInterval = 1.5;

  /// Steps are counted only after this many in a row, so that picking up the
  /// phone or a single shake does not count.
  static const stepsToConfirm = 8;

  double? _lastTime;
  double _gravity = 9.81;
  double _signal = 0;
  double _lastStep = double.negativeInfinity;
  bool _armed = true;
  int _streak = 0;

  /// Takes acceleration in m/s² and time in seconds. Returns how many new
  /// steps to add.
  int add(double x, double y, double z, double time) {
    final magnitude = sqrt(x * x + y * y + z * z);
    final last = _lastTime;
    _lastTime = time;
    if (last == null) {
      _gravity = magnitude;
      return 0;
    }
    final dt = time - last;
    if (dt <= 0) return 0;
    _gravity += (magnitude - _gravity) * dt / (1 + dt);
    _signal += (magnitude - _gravity - _signal) * dt / (0.06 + dt);

    if (_signal < 0) _armed = true;
    if (!_armed || _signal < _threshold) return 0;

    final interval = time - _lastStep;
    if (interval < _minInterval) return 0;
    _armed = false;
    _lastStep = time;
    _streak = interval <= _maxInterval ? _streak + 1 : 1;
    if (_streak < stepsToConfirm) return 0;
    return _streak == stepsToConfirm ? stepsToConfirm : 1;
  }
}
