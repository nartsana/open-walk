import 'dart:async';

import 'package:open_walk/core/distance_tracker.dart';
import 'package:open_walk/core/walk.dart';
import 'package:open_walk/core/walk_sensors.dart';

class FakeSensors implements WalkSensors {
  final gps = StreamController<GeoFix>.broadcast();
  final stepEvents = StreamController<int>.broadcast();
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
  Stream<GeoFix> positions(TrackingTexts texts) => gps.stream;
  @override
  Stream<int> steps() => stepEvents.stream;
  @override
  Future<void> openAppSettings() async {}
  @override
  Future<void> openGpsSettings() async {}
}

class MemoryRepository implements WalkRepository {
  final walks = <int, Walk>{};
  final points = <GeoFix>[];

  @override
  Future<int> create(Walk walk) async {
    final id = walks.length + 1;
    await _put(id, walk);
    return id;
  }

  @override
  Future<void> save(Walk walk, List<GeoFix> newPoints) async {
    await _put(walk.id!, walk);
    points.addAll(newPoints);
  }

  Future<void> _put(int id, Walk w) async => walks[id] = Walk(
      id: id,
      startedAt: w.startedAt,
      endedAt: w.endedAt,
      walkingTime: w.walkingTime,
      meters: w.meters,
      steps: w.steps,
      maxSpeed: w.maxSpeed);

  @override
  Future<void> delete(int id) async => walks.remove(id);

  @override
  Future<Walk?> unfinished() async =>
      walks.values.where((w) => w.endedAt == null).firstOrNull;

  @override
  Future<List<Walk>> finished({DateTime? since}) async => walks.values
      .where((w) =>
          w.endedAt != null && (since == null || !w.startedAt.isBefore(since)))
      .toList();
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
