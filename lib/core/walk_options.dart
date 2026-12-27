/// How often GPS is asked for a new point.
enum GpsMode {
  precise(Duration(seconds: 1)),
  balanced(Duration(seconds: 3)),
  economy(Duration(seconds: 10));

  const GpsMode(this.interval);

  final Duration interval;
}

/// Settings that affect the recording.
class WalkOptions {
  const WalkOptions({
    this.autoPause = true,
    this.pauseAfter = const Duration(minutes: 1),
    this.autoStart = false,
    this.startAfter = const Duration(minutes: 2),
    this.gpsMode = GpsMode.balanced,
  });

  final bool autoPause;
  final Duration pauseAfter;
  final bool autoStart;
  final Duration startAfter;
  final GpsMode gpsMode;
}
