import 'dart:async';
import 'dart:ui';

import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart' as permissions;
import 'package:sensors_plus/sensors_plus.dart';

import '../core/distance_tracker.dart';
import '../core/step_detector.dart';
import '../core/walk_options.dart';
import '../core/walk_sensors.dart';
import 'notification_texts.dart';

class DeviceSensors implements WalkSensors {
  DeviceSensors({this.locale});

  /// The language chosen in the settings.
  final Locale? Function()? locale;

  static const _service = MethodChannel('open_walk/service');
  static const _gpsChannel = EventChannel('open_walk/gps');
  static const _stepChannel = EventChannel('open_walk/steps');

  @override
  Future<bool> stepsAllowed({required bool ask}) {
    const permission = permissions.Permission.activityRecognition;
    return ask ? permission.request().isGranted : permission.isGranted;
  }

  @override
  Future<void> requestNotifications() async {
    await permissions.Permission.notification.request();
  }

  @override
  Future<LocationAccess> location({required bool ask}) async {
    var permission = await Geolocator.checkPermission();
    if (ask && permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission != LocationPermission.whileInUse &&
        permission != LocationPermission.always) {
      return LocationAccess.denied;
    }
    final accuracy = await Geolocator.getLocationAccuracy();
    return accuracy == LocationAccuracyStatus.reduced
        ? LocationAccess.approximate
        : LocationAccess.granted;
  }

  @override
  Future<bool> isGpsOn() => Geolocator.isLocationServiceEnabled();

  @override
  Stream<GeoFix> positions(GpsMode mode) => _gpsChannel
          .receiveBroadcastStream(mode.interval.inMilliseconds)
          .map((event) {
        final [
          latitude as double,
          longitude as double,
          accuracy as double,
          time as int,
          speed as double,
          altitude as double,
        ] = event as List;
        return GeoFix(
          latitude: latitude,
          longitude: longitude,
          accuracy: accuracy,
          time: DateTime.fromMillisecondsSinceEpoch(time),
          speed: speed,
          altitude: altitude,
        );
      });

  // Not an async* function: cancelling one waits for its next event, so the
  // Pause button would hang while the user stands still.
  @override
  Stream<StepEvent> steps({Duration latency = Duration.zero}) {
    late final StreamController<StepEvent> controller;
    StreamSubscription<Object?>? source;

    void useAccelerometer() {
      source = _stepsByAccelerometer()
          .listen(controller.add, onError: controller.addError);
    }

    void useStepSensor() {
      int? last;
      source = _stepChannel
          .receiveBroadcastStream(latency.inMilliseconds)
          .listen(
        (event) {
          final [total as int, time as int] = event as List;
          // The first value is the number of steps since the phone was
          // turned on.
          final previous = last;
          last = total;
          if (previous != null && total > previous) {
            controller.add((
              count: total - previous,
              time: DateTime.fromMillisecondsSinceEpoch(time),
            ));
          }
        },
        // This phone has no step sensor.
        onError: (Object _) {
          source?.cancel();
          if (!controller.isClosed) useAccelerometer();
        },
      );
    }

    controller = StreamController<StepEvent>(
      onListen: useStepSensor,
      onCancel: () {
        source?.cancel();
        controller.close();
      },
    );
    return controller.stream;
  }

  Stream<StepEvent> _stepsByAccelerometer() {
    final detector = StepDetector();
    return accelerometerEventStream(
            samplingPeriod: const Duration(milliseconds: 20))
        .map((e) => (
              count: detector.add(
                  e.x, e.y, e.z, e.timestamp.microsecondsSinceEpoch / 1e6),
              time: e.timestamp,
            ))
        .where((event) => event.count > 0);
  }

  @override
  Future<void> openAppSettings() async {
    await permissions.openAppSettings();
  }

  @override
  Future<void> openGpsSettings() async {
    await Geolocator.openLocationSettings();
  }

  @override
  Future<void> openBatterySettings() =>
      _service.invokeMethod<void>('batterySettings');

  @override
  Future<StepSensor> stepSensor() async {
    final name = await _service.invokeMethod<String>('stepSensor');
    return StepSensor.values.asNameMap()[name] ?? StepSensor.none;
  }

  @override
  Future<bool> showBackgroundWork(BackgroundWork work,
      {required bool keepAwake}) async {
    final texts = notificationTexts(work, locale?.call());
    final shown = await _service.invokeMethod<bool>('show', {
      'title': texts.title,
      'text': texts.text,
      'wakeLock': keepAwake,
    });
    return shown ?? false;
  }

  @override
  Future<void> hideBackgroundWork() => _service.invokeMethod<void>('hide');
}
