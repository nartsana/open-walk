import 'distance_tracker.dart';
import 'walk_options.dart';

enum LocationAccess { granted, approximate, denied }

/// [wakeUp] is able to report steps while the phone sleeps.
enum StepSensor { none, normal, wakeUp }

/// What the app is doing, for the permanent notification.
enum BackgroundWork { recording, autoPaused, waiting }

typedef StepEvent = ({int count, DateTime time});

/// Everything the recorder needs from the phone. Replaced by a fake in tests.
abstract interface class WalkSensors {
  /// With [ask] set to false only checks the permission.
  Future<bool> stepsAllowed({required bool ask});

  /// With [ask] set to false only checks the permission.
  Future<LocationAccess> location({required bool ask});
  Future<void> requestNotifications();
  Future<bool> isGpsOn();
  Future<StepSensor> stepSensor();

  Stream<GeoFix> positions(GpsMode mode);

  /// New steps. Events may be held back for [latency] to save the battery.
  Stream<StepEvent> steps({Duration latency = Duration.zero});

  /// Shows the notification that lets the app work with the screen off.
  /// [keepAwake] does not let the processor sleep.
  Future<bool> showBackgroundWork(BackgroundWork work,
      {required bool keepAwake});
  Future<void> hideBackgroundWork();

  Future<void> openAppSettings();
  Future<void> openGpsSettings();
  Future<void> openBatterySettings();
}
