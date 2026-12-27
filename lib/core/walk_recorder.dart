import 'dart:async';

import 'package:flutter/foundation.dart';

import 'auto_start_detector.dart';
import 'daily_goal.dart';
import 'distance_tracker.dart';
import 'route.dart';
import 'walk.dart';
import 'walk_options.dart';
import 'walk_sensors.dart';
import 'walk_session.dart';

enum GpsStatus { off, searching, active, approximate, denied, disabled }

enum AutoPauseReason { still, vehicle }

/// Records a walk: connects the timer, GPS, steps and storage.
class WalkRecorder extends ChangeNotifier {
  WalkRecorder({
    required this.sensors,
    required this.repository,
    WalkOptions Function()? options,
    this.goal,
    DateTime Function()? now,
  })  : _options = options ?? (() => const WalkOptions()),
        _now = now ?? DateTime.now,
        _session = WalkSession(now: now);

  static const _tickInterval = Duration(seconds: 5);

  /// This many steps within [_resumeWindow] end an automatic pause.
  static const _stepsToResume = 8;
  static const _resumeWindow = Duration(seconds: 20);

  /// Faster movement (9 km/h) without steps is a vehicle: runners do step.
  static const _vehicleSpeed = 2.5;
  static const _vehicleWithoutSteps = Duration(seconds: 20);
  static const _vehicleConfirm = Duration(seconds: 5);

  /// A walk that began by itself also ends by itself after such a stop.
  static const _autoFinishAfter = Duration(minutes: 10);

  /// Without a wake-up step sensor waiting for steps uses the battery.
  static const _maxAwakePause = Duration(minutes: 30);

  final WalkSensors sensors;
  final WalkRepository repository;
  final WalkOptions Function() _options;

  /// The current daily goal, stored with every walk.
  final DailyGoal Function()? goal;

  /// Called with the id of every finished walk.
  void Function(int walkId)? onFinished;
  final DateTime Function() _now;
  final WalkSession _session;

  DistanceTracker _tracker = DistanceTracker();
  int _steps = 0;
  int? _walkId;
  DateTime? _startedAt;
  Totals _finishedToday = Totals.zero;
  List<RoutePoint> _newPoints = [];
  List<RoutePoint> _route = [];

  StreamSubscription<GeoFix>? _gps;
  StreamSubscription<StepEvent>? _stepEvents;
  Timer? _timer;
  int _ticks = 0;
  Future<void> _queue = Future.value();
  Future<void> _lastSave = Future.value();
  GpsMode? _gpsMode;
  StepSensor _stepSensor = StepSensor.none;

  late DateTime _lastStep;
  late DateTime _lastMove;
  GeoFix? _fastSince;
  bool _inVehicle = false;
  bool _startedByItself = false;
  List<StepEvent> _stepsInPause = [];

  AutoStartDetector? _detector;
  DateTime? _finishedByUserAt;

  GpsStatus gpsStatus = GpsStatus.off;
  bool stepsDenied = false;

  /// Not null while the walk is paused automatically.
  AutoPauseReason? autoPause;

  /// True until the user resumes or finishes a walk interrupted by a crash.
  bool restored = false;

  /// True while the app is waiting for a walk to begin by itself.
  bool get waiting => _detector != null;

  int? get walkId => _walkId;

  /// The route of the current walk.
  List<RoutePoint> get route => _route;

  /// The last accurate GPS point of the current walk.
  GeoFix? position;

  /// The place to return to, if it is not the beginning of the walk.
  GeoFix? returnPoint;

  void setReturnPoint(double latitude, double longitude) {
    returnPoint = GeoFix(
        latitude: latitude, longitude: longitude, accuracy: 0, time: _now());
    notifyListeners();
  }

  void clearReturnPoint() {
    returnPoint = null;
    notifyListeners();
  }

  GeoFix? get _here => position ?? _route.lastOrNull?.fix;
  GeoFix? get _destination => returnPoint ?? _route.firstOrNull?.fix;

  /// The way back along the walked route, or null if it is not known.
  double? get metersBack {
    final from = _here, to = _destination;
    return from == null || to == null ? null : distanceAlong(_route, from, to);
  }

  /// In a straight line: the real way is longer.
  double? get metersBackStraight {
    final from = _here, to = _destination;
    return from == null || to == null ? null : distanceBetween(from, to);
  }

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
      _route = await repository.route(walk.id!);
    }
    await _loadToday();
  }

  // Commands of the user.

  Future<void> start() => _enqueue(() => _begin(byItself: false));

  Future<void> resume() => _enqueue(() async {
        if (status != WalkStatus.paused) return;
        restored = false;
        autoPause = null;
        _session.resume();
        notifyListeners();
        await _startSensors(ask: true);
      });

  Future<void> pause() => _enqueue(() async {
        if (status != WalkStatus.recording) return;
        _session.pause();
        notifyListeners();
        await _stopSensors();
        await sensors.hideBackgroundWork();
        await _save();
        notifyListeners();
      });

  Future<void> finish() => _enqueue(() => _end(byItself: false));

  Future<void> delete(int walkId) async {
    await repository.delete(walkId);
    await _loadToday();
    notifyListeners();
  }

  /// Returns how many walks were added from a backup.
  Future<int> import(List<WalkWithRoute> walks) async {
    final added = await repository.addAll(walks);
    await _loadToday();
    notifyListeners();
    return added;
  }

  /// Deletes all finished walks. Must not be called during a walk.
  Future<void> deleteAll() => _enqueue(() async {
        if (status != WalkStatus.idle) return;
        await repository.deleteAll();
        await _loadToday();
        notifyListeners();
      });

  /// The user may have changed permissions or turned GPS on in the settings,
  /// or a new day may have begun.
  Future<void> onAppResumed() => _enqueue(() async {
        await _loadToday();
        if (status == WalkStatus.recording) {
          if (stepsDenied) await _startSteps(ask: false);
          if (gpsStatus != GpsStatus.active &&
              gpsStatus != GpsStatus.searching) {
            await _startGps(ask: false);
          }
        }
        await _updateWaiting();
        notifyListeners();
      });

  Future<void> onOptionsChanged() => _enqueue(() async {
        if (status == WalkStatus.recording &&
            _gps != null &&
            _gpsMode != _options().gpsMode) {
          await _startGps(ask: false);
        }
        await _updateWaiting();
        notifyListeners();
      });

  /// Commands run strictly one after another. Each checks the state itself, so
  /// a double tap does no harm.
  Future<void> _enqueue(Future<void> Function() action) {
    final result = _queue.then((_) => action());
    _queue = result.catchError((Object e) => debugPrint('Recorder: $e'));
    return result;
  }

  Future<void> _begin({required bool byItself, int steps = 0}) async {
    if (status != WalkStatus.idle) return;
    await _stopWaiting();
    _tracker = DistanceTracker();
    _steps = steps;
    _newPoints = [];
    _clearRoute();
    _startedByItself = byItself;
    _startedAt = _now();
    _session.start();
    notifyListeners();
    _walkId = await repository.create(Walk(startedAt: _startedAt!));
    await _startSensors(ask: !byItself);
  }

  Future<void> _end({required bool byItself}) async {
    if (status == WalkStatus.idle) return;
    final endedAt = byItself ? _lastMove : _now();
    _session.pause();
    autoPause = null;
    await _stopSensors();
    await _save(endedAt: endedAt);
    _session.finish();
    _tracker = DistanceTracker();
    _steps = 0;
    _clearRoute();
    final id = _walkId;
    _walkId = null;
    restored = false;
    _finishedByUserAt = byItself ? null : _now();
    await _loadToday();
    await _updateWaiting();
    if (!waiting) await sensors.hideBackgroundWork();
    notifyListeners();
    if (id != null) onFinished?.call(id);
  }

  void _clearRoute() {
    _route = [];
    position = null;
    returnPoint = null;
  }

  // Sensors of the current walk.

  Future<void> _startSensors({required bool ask}) async {
    _stepSensor = await sensors.stepSensor();
    // Android shows one permission request at a time.
    await _startSteps(ask: ask);
    if (ask) await sensors.requestNotifications();
    await _startGps(ask: ask);
    // The user may have been reading the requests for a while.
    _lastStep = _lastMove = _now();
    _timer?.cancel();
    _timer = Timer.periodic(_tickInterval, (_) => tick());
    notifyListeners();
  }

  Future<void> _startSteps({required bool ask}) async {
    await _stepEvents?.cancel();
    _stepEvents = null;
    _lastStep = _lastMove = _now();
    stepsDenied = !await sensors.stepsAllowed(ask: ask);
    if (stepsDenied) return;
    _stepEvents = sensors.steps().listen(
          _onSteps,
          onError: (Object e) => debugPrint('Steps: $e'),
        );
  }

  Future<void> _startGps({required bool ask}) async {
    await _gps?.cancel();
    _gps = null;
    _fastSince = null;
    _inVehicle = false;
    final access = await sensors.location(ask: ask);
    // Only now it is known which permissions the notification may rely on.
    await sensors.showBackgroundWork(BackgroundWork.recording, keepAwake: true);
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
    _gpsMode = _options().gpsMode;
    _gps = sensors.positions(_gpsMode!).listen(
      _onFix,
      onError: (Object e) {
        debugPrint('GPS: $e');
        gpsStatus = GpsStatus.disabled;
        notifyListeners();
      },
    );
  }

  Future<void> _stopGps() async {
    await _gps?.cancel();
    _gps = null;
    _tracker.breakTrack();
    gpsStatus = GpsStatus.off;
  }

  Future<void> _stopSensors() async {
    _timer?.cancel();
    _timer = null;
    await _stopGps();
    await _stepEvents?.cancel();
    _stepEvents = null;
    _stepsInPause = [];
  }

  void _onSteps(StepEvent event) {
    if (autoPause != null) {
      final now = _now();
      _stepsInPause = [
        for (final e in _stepsInPause)
          if (now.difference(e.time) <= _resumeWindow) e,
        (count: event.count, time: now),
      ];
      final steps = _stepsInPause.fold(0, (sum, e) => sum + e.count);
      if (steps >= _stepsToResume) {
        _stepsInPause = [];
        _enqueue(() => _resumeByItself(steps));
      }
      return;
    }
    if (status != WalkStatus.recording) return;
    _steps += event.count;
    _lastStep = _lastMove = _now();
    _tracker.confirm();
    notifyListeners();
  }

  void _onFix(GeoFix fix) {
    if (status != WalkStatus.recording) return;
    final accurate = fix.accuracy <= DistanceTracker.maxAccuracy;
    if (accurate) position = fix;
    gpsStatus = accurate ? GpsStatus.active : GpsStatus.searching;
    final now = _now();
    final looksLikeVehicle = accurate &&
        !stepsDenied &&
        fix.speed > _vehicleSpeed &&
        now.difference(_lastStep) >= _vehicleWithoutSteps;
    if (!looksLikeVehicle) {
      _fastSince = null;
      _inVehicle = false;
    } else if (!_inVehicle && _confirmsVehicle(fix)) {
      _inVehicle = true;
      // Take back the distance made since the last sign of walking.
      _tracker.rollBack();
      _tracker.breakTrack();
      bool isRide(RoutePoint p) => p.fix.time.isAfter(_lastMove);
      _newPoints.removeWhere(isRide);
      _route.removeWhere(isRide);
      if (_autoPauseEnabled) {
        _enqueue(() => _pauseByItself(AutoPauseReason.vehicle));
      }
    }
    if (!_inVehicle) {
      final before = _tracker.meters;
      if (_tracker.add(fix)) {
        final points = [
          if (_tracker.startsSegment)
            RoutePoint(_tracker.legStart!, startsSegment: true),
          RoutePoint(fix, startsSegment: false),
        ];
        _newPoints.addAll(points);
        _route.addAll(points);
      }
      // Steps are not felt, for example, when the phone is in a pram.
      if (_tracker.meters > before && _tracker.lastLegSpeed <= _vehicleSpeed) {
        _lastMove = now;
        _tracker.confirm();
      }
    }
    notifyListeners();
  }

  /// Some phones report a wrong speed, so the real movement is checked too.
  bool _confirmsVehicle(GeoFix fix) {
    final since = _fastSince ??= fix;
    final time = fix.time.difference(since.time);
    if (time < _vehicleConfirm) return false;
    final speed = distanceBetween(since, fix) / time.inMilliseconds * 1000;
    if (speed > _vehicleSpeed * 0.8) return true;
    _fastSince = fix;
    return false;
  }

  // Automatic pause.

  /// Without steps the app would not notice the end of the pause.
  bool get _autoPauseEnabled =>
      !stepsDenied && (_options().autoPause || _startedByItself);

  bool get _standsStill =>
      _autoPauseEnabled &&
      _now().difference(_lastMove) >= _options().pauseAfter;

  @visibleForTesting
  Future<void> tick() async {
    if (status == WalkStatus.recording) {
      if (_standsStill) {
        return _enqueue(() async {
          if (_standsStill) await _pauseByItself(AutoPauseReason.still);
        });
      }
      _ticks++;
      if (_ticks.isEven) return _save();
      return;
    }
    if (autoPause == null) return;
    final still = _now().difference(_lastMove);
    if (_startedByItself && still >= _autoFinishAfter) {
      return _enqueue(() async {
        if (autoPause != null) await _end(byItself: true);
      });
    }
    if (_stepSensor != StepSensor.wakeUp && still >= _maxAwakePause) {
      return _enqueue(() async {
        if (autoPause == null) return;
        autoPause = null;
        await _stopSensors();
        await sensors.hideBackgroundWork();
        notifyListeners();
      });
    }
  }

  Future<void> _pauseByItself(AutoPauseReason reason) async {
    if (status != WalkStatus.recording) return;
    // The time spent standing before the pause is not walking time either.
    _session.pause(at: _lastMove);
    autoPause = reason;
    _stepsInPause = [];
    notifyListeners();
    await _stopGps();
    await sensors.showBackgroundWork(BackgroundWork.autoPaused,
        keepAwake: _stepSensor != StepSensor.wakeUp);
    await _save();
    notifyListeners();
  }

  Future<void> _resumeByItself(int steps) async {
    if (autoPause == null) return;
    autoPause = null;
    _steps += steps;
    _session.resume();
    _lastStep = _lastMove = _now();
    notifyListeners();
    await _startGps(ask: false);
    notifyListeners();
  }

  // Automatic start.

  Future<void> _updateWaiting() async {
    final wanted = _options().autoStart &&
        status == WalkStatus.idle &&
        await sensors.stepSensor() != StepSensor.none &&
        await sensors.stepsAllowed(ask: false);
    if (!wanted) {
      if (waiting) {
        await _stopWaiting();
        await sensors.hideBackgroundWork();
      }
      return;
    }
    // Repeated on every opening of the app: Android could have removed it.
    final shown = await sensors.showBackgroundWork(BackgroundWork.waiting,
        keepAwake: false);
    if (!shown) return _stopWaiting();
    if (waiting) return;
    _detector = AutoStartDetector(restAfter: _finishedByUserAt);
    _stepEvents = sensors.steps(latency: const Duration(seconds: 30)).listen(
      (event) {
        final detector = _detector;
        if (detector == null || !detector.add(event, _options().startAfter)) {
          return;
        }
        _detector = null;
        _enqueue(() => _begin(byItself: true, steps: detector.steps));
      },
      onError: (Object e) => debugPrint('Waiting: $e'),
    );
  }

  Future<void> _stopWaiting() async {
    _detector = null;
    await _stepEvents?.cancel();
    _stepEvents = null;
  }

  // Storage.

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
      goal: goal?.call(),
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
    _timer?.cancel();
    _gps?.cancel();
    _stepEvents?.cancel();
    super.dispose();
  }
}
