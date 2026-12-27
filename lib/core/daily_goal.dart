enum GoalType {
  distance(defaultValue: 6, step: 0.5, min: 0.5, max: 100),
  steps(defaultValue: 8000, step: 500, min: 500, max: 100000),
  minutes(defaultValue: 60, step: 5, min: 5, max: 1440);

  const GoalType({
    required this.defaultValue,
    required this.step,
    required this.min,
    required this.max,
  });

  final double defaultValue;
  final double step;
  final double min;
  final double max;
}

/// Daily goal in kilometres, steps or minutes, depending on [type].
class DailyGoal {
  DailyGoal(this.type, double value)
      : value = value.clamp(type.min, type.max).toDouble();

  /// Null if nothing valid was stored.
  static DailyGoal? stored(Object? type, Object? value) {
    final known = GoalType.values.asNameMap()[type];
    return known == null || value is! num
        ? null
        : DailyGoal(known, value.toDouble());
  }

  final GoalType type;
  final double value;

  double _done(double distanceKm, int steps, Duration time) => switch (type) {
        GoalType.distance => distanceKm,
        GoalType.steps => steps.toDouble(),
        GoalType.minutes => time.inSeconds / 60,
      };

  /// From 0 to 1.
  double progress(
          {required double distanceKm,
          required int steps,
          required Duration time}) =>
      (_done(distanceKm, steps, time) / value).clamp(0, 1).toDouble();

  /// What is left, in the units of the goal. Never negative.
  double remaining(
      {required double distanceKm,
      required int steps,
      required Duration time}) {
    final left = value - _done(distanceKm, steps, time);
    return left > 0 ? left : 0;
  }
}
