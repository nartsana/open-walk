import 'dart:async';

import 'package:open_walk/core/diary.dart';
import 'package:open_walk/core/distance_tracker.dart';
import 'package:open_walk/core/route.dart';
import 'package:open_walk/core/walk.dart';
import 'package:open_walk/core/walk_announcer.dart';
import 'package:open_walk/core/walk_options.dart';
import 'package:open_walk/core/walk_sensors.dart';
import 'package:open_walk/platform/updater.dart';

class FakeSensors implements WalkSensors {
  final gps = StreamController<GeoFix>.broadcast();
  final stepEvents = StreamController<StepEvent>.broadcast();
  final modes = <GpsMode>[];
  BackgroundWork? work;
  bool keepAwake = false;
  StepSensor sensor = StepSensor.wakeUp;

  void step(int count, [DateTime? time]) =>
      stepEvents.add((count: count, time: time ?? DateTime.now()));
  LocationAccess access = LocationAccess.granted;
  bool stepsGranted = true;
  bool gpsOn = true;

  @override
  Future<bool> stepsAllowed({required bool ask}) async => stepsGranted;
  @override
  Future<LocationAccess> location({required bool ask}) async => access;
  @override
  Future<void> requestNotifications() async {}
  @override
  Future<bool> isGpsOn() async => gpsOn;
  @override
  Stream<GeoFix> positions(GpsMode mode) {
    modes.add(mode);
    return gps.stream;
  }
  @override
  Stream<StepEvent> steps({Duration latency = Duration.zero}) => stepEvents.stream;
  @override
  Future<StepSensor> stepSensor() async => sensor;
  @override
  Future<bool> showBackgroundWork(BackgroundWork work,
      {required bool keepAwake}) async {
    this.work = work;
    this.keepAwake = keepAwake;
    return true;
  }

  @override
  Future<void> hideBackgroundWork() async => work = null;
  @override
  Future<void> openBatterySettings() async {}
  @override
  Future<void> openAppSettings() async {}
  @override
  Future<void> openGpsSettings() async {}
}

class MemoryRepository implements WalkRepository {
  final walks = <int, Walk>{};
  final routes = <int, List<RoutePoint>>{};

  @override
  Future<int> create(Walk walk) async {
    final id = walks.length + 1;
    await _put(id, walk);
    return id;
  }

  @override
  Future<void> save(Walk walk, List<RoutePoint> newPoints) async {
    await _put(walk.id!, walk);
    (routes[walk.id!] ??= []).addAll(newPoints);
  }

  Future<void> _put(int id, Walk w) async => walks[id] = Walk(
      id: id,
      startedAt: w.startedAt,
      endedAt: w.endedAt,
      walkingTime: w.walkingTime,
      meters: w.meters,
      steps: w.steps,
      maxSpeed: w.maxSpeed,
      goal: w.goal,
      diary: w.diary);

  @override
  Future<void> saveDiary(int walkId, Diary diary) async {}

  @override
  Future<int> addAll(List<WalkWithRoute> walks) async => 0;

  @override
  Future<void> deleteAll() async => walks.clear();

  @override
  Future<void> delete(int id) async => walks.remove(id);

  @override
  Future<List<RoutePoint>> route(int walkId) async =>
      [...?routes[walkId]];

  @override
  Future<Walk?> unfinished() async =>
      walks.values.where((w) => w.endedAt == null).firstOrNull;

  @override
  Future<List<Walk>> finished({DateTime? since}) async => walks.values
      .where((w) =>
          w.endedAt != null && (since == null || !w.startedAt.isBefore(since)))
      .toList();
}

class FakeInstaller implements UpdateInstaller {
  InstalledApp? app;
  final installed_ = <String>[];
  String? answer = 'cancelled';

  @override
  Future<InstalledApp?> installed() async => app;

  @override
  Future<String?> install(String path) async {
    installed_.add(path);
    return answer;
  }
}

class FakeAlerts implements WalkAlerts {
  final spoken = <String>[];
  bool hasVoice = true;
  final notified = <String>[];

  @override
  Future<bool> speak(String text) async {
    if (hasVoice) spoken.add(text);
    return hasVoice;
  }

  @override
  Future<void> notify(String title, String text) async => notified.add(title);
}

/// A point [north] metres to the north of a fixed place.
GeoFix fixAt(double north, DateTime time,
        {double accuracy = 5, double speed = 1.4}) =>
    GeoFix(
      latitude: 55 + north / 111195.08,
      longitude: 37,
      accuracy: accuracy,
      time: time,
      speed: speed,
    );
