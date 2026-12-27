import 'distance_tracker.dart';

enum LocationAccess { granted, approximate, denied }

/// Text of the notification that Android shows while a walk is recorded.
typedef TrackingTexts = ({String title, String text});

/// Everything the recorder needs from the phone. Replaced by a fake in tests.
abstract interface class WalkSensors {
  /// With [ask] set to false only checks the permission.
  Future<bool> stepsAllowed({required bool ask});

  /// With [ask] set to false only checks the permission.
  Future<LocationAccess> location({required bool ask});

  Future<void> requestNotifications();
  Future<bool> isGpsOn();

  Stream<GeoFix> positions(TrackingTexts texts);

  /// Number of new steps.
  Stream<int> steps();

  Future<void> openAppSettings();
  Future<void> openGpsSettings();
}
