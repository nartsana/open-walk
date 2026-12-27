import 'package:intl/intl.dart';

import '../l10n/app_localizations.dart';
import 'daily_goal.dart';

String formatDuration(Duration d) {
  String two(int n) => n.toString().padLeft(2, '0');
  final tail = '${two(d.inMinutes % 60)}:${two(d.inSeconds % 60)}';
  return d.inHours > 0 ? '${d.inHours}:$tail' : tail;
}

String formatDecimal(double value, String locale, {int digits = 2}) =>
    (NumberFormat.decimalPattern(locale)
          ..minimumFractionDigits = digits
          ..maximumFractionDigits = digits)
        .format(value);

String formatInteger(num value, String locale) =>
    NumberFormat.decimalPattern(locale).format(value.round());

/// Amount in the units of the goal, for example "5.5 km" or "3,000 steps".
String formatGoalAmount(GoalType type, double value, AppLocalizations l) =>
    switch (type) {
      GoalType.distance =>
        '${formatDecimal(value, l.localeName, digits: 1)} ${l.unitKm}',
      GoalType.steps => '${formatInteger(value, l.localeName)} ${l.unitSteps}',
      GoalType.minutes =>
        '${formatInteger(value.ceil(), l.localeName)} ${l.unitMin}',
    };
