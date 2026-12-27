import 'dart:async';

import 'package:flutter/foundation.dart';

import 'distance_tracker.dart';
import 'walk.dart';
import 'walk_sensors.dart';
import 'walk_session.dart';

enum GpsStatus { off, searching, active, approximate, denied, disabled }

/// Records a walk: connects the timer, GPS, steps and storage.
class WalkRecorder extends ChangeNotifier {
  WalkRecorder({
    required this.sensors,
    required this.repository,
    DateTime Function()? now,
  })  : _now = now ?? DateTime.now,
        _session = WalkSession(now: now);

  static const _saveInterval = Duration(seconds: 10);

  final WalkSensors sensors;
  final WalkRepository repository;
  final DateTime Function() _now;
  final WalkSession _session;

  DistanceTracker _tracker = DistanceTracker();
  int _steps = 0;
  int? _walkId;
  DateTime? _startedAt;
  Totals _finishedToday = Totals.zero;
  List<GeoFix> _newPoints = [];

  StreamSubscription<GeoFix>? _gps;
  StreamSubscription<int>? _stepEvents;
  Timer? _saveTimer;
  TrackingTexts? _texts;
  bool _busy = false;
  Future<void> _lastSave = Future.value();

  GpsStatus gpsStatus = GpsStatus.off;
  bool stepsDenied = false;

  /// True until the user resumes or finishes a walk interrupted by a crash.
  bool restored = false;

  WalkStatus get status => _session.status;

  Totals get walk => Totals(_tracker.meters, _steps, _session.walkingTime);

  /// Finished walks of today plus the current one.
  Totals get today => _finishedToday + walk;

  double? get currentSpeedKmh {
    final speed = _tracker.currentSpeed(_now());
    return speed == null ? null : speed * 3.6;
  }

  double get maxSpeedKmh => _tracker.maxSpeed * 3.6;

  Future<void> init() async {
    final walk = await repository.unfinished();
    if (walk != null) {
      _walkId = walk.id;
      _startedAt = walk.startedAt;
      _tracker = DistanceTracker(meters: walk.meters, maxSpeed: walk.maxSpeed);
      _steps = walk.steps;
      _session.restore(walk.walkingTime);
      restored = true;
    }
    await _loadToday();
  }

  Future<void> start(TrackingTexts texts) => _guard(() async {
        if (status != WalkStatus.idle) return;
        _texts = texts;
        _tracker = DistanceTracker();
        _steps = 0;
        _newPoints = [];
        _startedAt = _now();
        _session.start();
        notifyListeners();
        _walkId = await repository.create(Walk(startedAt: _startedAt!));
        await _startSensors();
      });

  Future<void> resume(TrackingTexts texts) => _guard(() async {
        if (status != WalkStatus.paused) return;
        _texts = texts;
        restored = false;
        _session.resume();
        notifyListeners();
        await _startSensors();
      });

  Future<void> pause() => _guard(() async {
        if (status != WalkStatus.recording) return;
        _session.pause();
        notifyListeners();
        await _stopSensors();
        await _save();
        notifyListeners();
      });

  Future<void> finish() => _guard(() async {
        if (status == WalkStatus.idle) return;
        _session.pause();
        await _stopSensors();
        await _save(endedAt: _now());
        _session.finish();
        _tracker = DistanceTracker();
        _steps = 0;
        _walkId = null;
        restored = false;
        await _loadToday();
        notifyListeners();
      });

  Future<void> delete(int walkId) async {
    await repository.delete(walkId);
    await _loadToday();
    notifyListeners();
  }

  /// The user may have changed permissions or turned GPS on in the settings,
  /// or a new day may have begun.
  Future<void> onAppResumed() => _guard(() async {
        await _loadToday();
        if (status == WalkStatus.recording) {
          if (stepsDenied) await _startSteps(ask: false);
          if (gpsStatus != GpsStatus.active &&
              gpsStatus != GpsStatus.searching) {
            await _startGps(ask: false);
          }
        }
        notifyListeners();
      });

  /// Ignores a second tap while the previous command is still running.
  Future<void> _guard(Future<void> Function() action) async {
    if (_busy) return;
    _busy = true;
    try {
      await action();
    } finally {
      _busy = false;
    }
  }

  Future<void> _startSensors() async {
    _saveTimer = Timer.periodic(_saveInterval, (_) => _save());
    // Android shows one permission request at a time.
    await _startSteps(ask: true);
    await sensors.requestNotifications();
    await _startGps(ask: true);
    notifyListeners();
  }

  Future<void> _startSteps({required bool ask}) async {
    stepsDenied = !await sensors.stepsAllowed(ask: ask);
    if (stepsDenied) return;
    _stepEvents = sensors.steps().listen(
      (count) {
        _steps += count;
        notifyListeners();
      },
      onError: (Object e) => debugPrint('Steps: $e'),
    );
  }

  Future<void> _startGps({required bool ask}) async {
    await _gps?.cancel();
    _gps = null;
    final access = await sensors.location(ask: ask);
    if (access != LocationAccess.granted) {
      gpsStatus = access == LocationAccess.denied
          ? GpsStatus.denied
          : GpsStatus.approximate;
      return;
    }
    if (!await sensors.isGpsOn()) {
      gpsStatus = GpsStatus.disabled;
      return;
    }
    gpsStatus = GpsStatus.searching;
    _gps = sensors.positions(_texts!).listen(
      (fix) {
        if (_tracker.add(fix)) _newPoints.add(fix);
        gpsStatus = fix.accuracy <= DistanceTracker.maxAccuracy
            ? GpsStatus.active
            : GpsStatus.searching;
        notifyListeners();
      },
      onError: (Object e) {
        debugPrint('GPS: $e');
        gpsStatus = GpsStatus.disabled;
        notifyListeners();
      },
    );
  }

  Future<void> _stopSensors() async {
    _saveTimer?.cancel();
    await _gps?.cancel();
    await _stepEvents?.cancel();
    _gps = null;
    _stepEvents = null;
    _tracker.breakTrack();
    gpsStatus = GpsStatus.off;
  }

  /// Saves run strictly one after another.
  Future<void> _save({DateTime? endedAt}) {
    final id = _walkId;
    if (id == null) return Future.value();
    final points = _newPoints;
    _newPoints = [];
    final walk = Walk(
      id: id,
      startedAt: _startedAt!,
      endedAt: endedAt,
      walkingTime: _session.walkingTime,
      meters: _tracker.meters,
      steps: _steps,
      maxSpeed: _tracker.maxSpeed,
    );
    final previous = _lastSave.catchError((Object _) {});
    return _lastSave = previous.then((_) => repository.save(walk, points));
  }

  Future<void> _loadToday() async {
    final now = _now();
    final walks = await repository.finished(
        since: DateTime(now.year, now.month, now.day));
    _finishedToday = walks.fold(Totals.zero, (sum, w) => sum + w.totals);
  }

  @override
  void dispose() {
    _saveTimer?.cancel();
    _gps?.cancel();
    _stepEvents?.cancel();
    super.dispose();
  }
}
