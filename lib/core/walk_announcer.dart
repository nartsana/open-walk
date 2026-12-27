import '../l10n/app_localizations.dart';
import 'daily_goal.dart';
import 'formatters.dart';
import 'route.dart';
import 'statistics.dart';
import 'walk_recorder.dart';
import 'walk_session.dart';

/// What is said aloud during a walk.
class VoiceOptions {
  const VoiceOptions({
    this.enabled = true,
    this.everyKm = 1,
    this.time = true,
    this.speed = true,
    this.remaining = true,
    this.returnReminder = true,
  });

  final bool enabled;
  final double everyKm;
  final bool time;
  final bool speed;
  final bool remaining;

  /// Works as a notification even when the voice is off.
  final bool returnReminder;
}

abstract interface class WalkAlerts {
  /// Returns false if the phone has no voice for the current language.
  Future<bool> speak(String text);
  Future<void> notify(String title, String text);
}

/// Speaks every kilometre and tells about the goal and the time to go back.
class WalkAnnouncer {
  WalkAnnouncer({
    required this.recorder,
    required this.alerts,
    required this.options,
    required this.goal,
    required this.texts,
    required this.speechTexts,
    required this.awardName,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now {
    recorder.onFinished = _tellAboutAwards;
    recorder.addListener(_check);
  }

  final WalkRecorder recorder;
  final WalkAlerts alerts;
  final VoiceOptions Function() options;
  final DailyGoal Function() goal;
  final AppLocalizations Function() texts;

  /// The voice may speak another language than the app.
  final AppLocalizations Function() speechTexts;

  final String Function(Award, AppLocalizations) awardName;
  final DateTime Function() _now;

  int? _walkId;
  double _everyKm = 1;
  int _lastMark = 0;
  bool _goalTold = false;
  bool _returnTold = false;

  void dispose() => recorder.removeListener(_check);

  Future<void> _tellAboutAwards(int walkId) async {
    final walks = await recorder.repository.finished();
    final awards = Statistics(walks, goal: goal(), now: _now()).awards;
    final earned = [
      for (final MapEntry(key: award, value: walk) in awards.entries)
        if (walk.id == walkId) award,
    ];
    if (earned.isEmpty) return;
    _tell((l) =>
        (l.newAward, earned.map((a) => awardName(a, l)).join('. ')));
  }

  void _check() {
    if (recorder.status != WalkStatus.recording) return;
    final id = recorder.walkId;
    if (id == null) return;
    final now = options();
    final km = recorder.walk.km;
    final done = _isGoalDone();
    if (id != _walkId || now.everyKm != _everyKm) {
      if (id != _walkId) {
        _goalTold = done;
        _returnTold = false;
      }
      _walkId = id;
      _everyKm = now.everyKm;
      _lastMark = km ~/ _everyKm;
      return;
    }

    final mark = km ~/ _everyKm;
    if (mark > _lastMark) {
      _lastMark = mark;
      if (now.enabled) _speakSummary(mark * _everyKm);
    }
    if (done && !_goalTold) {
      _goalTold = true;
      _tell((l) => (l.goalReached, l.goalReachedText));
    }
    if (now.returnReminder && !_returnTold && !done && shouldReturn(goal())) {
      _returnTold = true;
      _tell((l) => (l.timeToReturn, l.timeToReturnText));
    }
  }

  bool shouldReturn(DailyGoal goal) {
    final back = recorder.metersBack ?? recorder.metersBackStraight;
    return back != null &&
        isTimeToReturn(
            goal: goal,
            today: recorder.today,
            walk: recorder.walk,
            metersBack: back);
  }

  /// If the phone has no suitable voice, the same is shown as a notification:
  /// silence would look like a fault.
  Future<void> _speakSummary(double km) async {
    final written = summary(km, texts());
    if (await alerts.speak(summary(km, speechTexts()))) return;
    await alerts.notify(texts().appTitle, written);
  }

  void _tell((String, String) Function(AppLocalizations) message) {
    final (title, text) = message(texts());
    alerts.notify(title, text);
    if (!options().enabled) return;
    final (spokenTitle, spokenText) = message(speechTexts());
    alerts.speak('$spokenTitle. $spokenText');
  }

  bool _isGoalDone() =>
      goal().remaining(
          distanceKm: recorder.today.km,
          steps: recorder.today.steps,
          time: recorder.today.time) ==
      0;

  String summary(double km, AppLocalizations l) {
    final now = options();
    final walk = recorder.walk;
    final speed = walk.averageKmh;
    final target = goal();
    final left = target.remaining(
        distanceKm: recorder.today.km,
        steps: recorder.today.steps,
        time: recorder.today.time);
    return [
      l.sayDistance(_km(km, l)),
      if (now.time) l.sayTime(_duration(walk.time, l)),
      if (now.speed && speed != null) l.saySpeed(_kmh(speed, l)),
      if (now.remaining && left > 0)
        l.sayRemaining(switch (target.type) {
          GoalType.distance => _km(left, l),
          GoalType.steps => l.saySteps(left.ceil(), '${left.ceil()}'),
          GoalType.minutes => _duration(Duration(minutes: left.ceil()), l),
        }),
    ].join('. ');
  }

  /// One decimal place, but "3" instead of "3.0".
  (num, String) _number(double value, AppLocalizations l) {
    final rounded = (value * 10).round() / 10;
    final whole = rounded == rounded.roundToDouble();
    return (
      whole ? rounded.round() : rounded,
      formatDecimal(rounded, l.localeName, digits: whole ? 0 : 1)
    );
  }

  String _km(double value, AppLocalizations l) {
    final (number, text) = _number(value, l);
    return l.sayKm(number, text);
  }

  String _kmh(double value, AppLocalizations l) {
    final (number, text) = _number(value, l);
    return l.sayKmh(number, text);
  }

  String _duration(Duration d, AppLocalizations l) {
    final minutes = d.inMinutes % 60;
    return [
      if (d.inHours > 0) l.sayHours(d.inHours),
      if (minutes > 0 || d.inHours == 0) l.sayMinutes(minutes),
    ].join(' ');
  }
}
