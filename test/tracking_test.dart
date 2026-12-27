import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:open_walk/core/distance_tracker.dart';
import 'package:open_walk/core/step_detector.dart';

import 'fakes.dart';

void main() {
  final start = DateTime(2026, 1, 1, 12);
  DateTime at(num seconds) =>
      start.add(Duration(milliseconds: (seconds * 1000).round()));

  group('DistanceTracker', () {
    test('measures a straight kilometre with GPS noise', () {
      final random = Random(1);
      final tracker = DistanceTracker();
      for (var t = 0.0; t * 1.4 <= 1000; t += 2) {
        tracker.add(fixAt(t * 1.4 + random.nextDouble() * 4 - 2, at(t)));
      }
      expect(tracker.meters, closeTo(1000, 30));
    });

    test('does not add distance while the phone lies still', () {
      final random = Random(2);
      final tracker = DistanceTracker();
      for (var t = 0; t < 3600; t += 2) {
        tracker.add(
            fixAt(random.nextDouble() * 16 - 8, at(t), speed: 0, accuracy: 8));
      }
      expect(tracker.meters, 0);
    });

    test('ignores inaccurate points and a single jump', () {
      final tracker = DistanceTracker();
      tracker.add(fixAt(0, at(0)));
      expect(tracker.add(fixAt(60, at(30), accuracy: 60)), isFalse);
      expect(tracker.add(fixAt(900, at(32))), isFalse);
      tracker.add(fixAt(50, at(36)));
      expect(tracker.meters, closeTo(50, 0.5));
    });

    test('does not count a car ride', () {
      final tracker = DistanceTracker();
      for (var t = 0; t < 600; t += 2) {
        tracker.add(fixAt(t * 15.0, at(t), speed: 15));
      }
      expect(tracker.meters, 0);
      expect(tracker.maxSpeed, 0);
    });

    test('does not count the way made during a pause', () {
      final tracker = DistanceTracker();
      tracker.add(fixAt(0, at(0)));
      tracker.add(fixAt(20, at(15)));
      tracker.breakTrack();
      tracker.add(fixAt(500, at(600)));
      tracker.add(fixAt(520, at(615)));
      expect(tracker.meters, closeTo(40, 0.5));
    });

    test('forgets the current speed when GPS is lost', () {
      final tracker = DistanceTracker();
      tracker.add(fixAt(0, at(0), speed: 1.5));
      expect(tracker.currentSpeed(at(2)), 1.5);
      expect(tracker.currentSpeed(at(60)), isNull);
    });
  });

  group('StepDetector', () {
    int count(double seconds, double Function(double t) z) {
      final detector = StepDetector();
      var steps = 0;
      for (var i = 0; i < seconds * 50; i++) {
        steps += detector.add(0, 0, z(i / 50), i / 50);
      }
      return steps;
    }

    test('counts 1.8 steps a second for a minute', () {
      final steps = count(60, (t) => 9.81 + 3 * sin(2 * pi * 1.8 * t));
      expect(steps, closeTo(108, 4));
    });

    test('ignores a still phone and a short shake', () {
      final random = Random(3);
      expect(count(60, (t) => 9.81 + random.nextDouble() * 0.4), 0);
      expect(
          count(20,
              (t) => t < 2 ? 9.81 + 6 * sin(2 * pi * 2 * t) : 9.81),
          0);
    });
  });
}
