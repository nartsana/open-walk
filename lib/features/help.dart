import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';

/// Explanations of all the functions of the app.
enum Help {
  distance,
  time,
  steps,
  averageSpeed,
  remaining,
  currentSpeed,
  maxSpeed,
  buttons,
  map,
  wayBack,
  returnPoint,
  history,
  pace,
  climb,
  calories,
  diary,
  gpx,
  streak,
  period,
  chart,
  records,
  awards,
  goal,
  autoPause,
  pauseAfter,
  autoStart,
  startAfter,
  gpsMode,
  background,
  voice,
  voiceLanguage,
  voiceEvery,
  voiceParts,
  returnReminder,
  onlineMap,
  language,
  theme,
  csv,
  backup,
  restore,
  deleteAll,
  update,
  autoUpdate;

  static const home = [
    buttons,
    distance,
    time,
    steps,
    averageSpeed,
    remaining,
    currentSpeed,
    maxSpeed,
  ];

  static const mapPage = [
    map,
    wayBack,
    returnPoint,
    onlineMap,
  ];

  static const historyPage = [
    history,
  ];

  static const walkPage = [
    distance,
    time,
    steps,
    averageSpeed,
    pace,
    maxSpeed,
    climb,
    calories,
    diary,
    gpx,
  ];

  static const stats = [
    streak,
    period,
    chart,
    records,
    awards,
  ];

  static const settings = [
    goal,
    autoPause,
    pauseAfter,
    autoStart,
    startAfter,
    gpsMode,
    background,
    voice,
    voiceLanguage,
    voiceEvery,
    voiceParts,
    returnReminder,
    onlineMap,
    language,
    theme,
    csv,
    backup,
    restore,
    deleteAll,
    update,
    autoUpdate,
  ];

  String title(AppLocalizations l) => switch (this) {
        distance => l.distance,
        time => l.walkTime,
        steps => l.steps,
        averageSpeed => l.averageSpeed,
        remaining => l.remaining,
        currentSpeed => l.currentSpeed,
        maxSpeed => l.maxSpeed,
        buttons => l.recording,
        map => l.navMap,
        wayBack => l.toStart,
        returnPoint => l.returnPoint,
        history => l.navHistory,
        pace => l.pace,
        climb => l.climbAndDescent,
        calories => l.calories,
        diary => l.diary,
        gpx => l.exportGpx,
        streak => l.streak,
        period => l.period,
        chart => l.chart,
        records => l.records,
        awards => l.awards,
        goal => l.dailyGoal,
        autoPause => l.autoPause,
        pauseAfter => l.pauseAfter,
        autoStart => l.autoStart,
        startAfter => l.startAfter,
        gpsMode => l.gpsMode,
        background => l.backgroundWork,
        voice => l.voicePrompts,
        voiceLanguage => l.voiceLanguage,
        voiceEvery => l.voiceEvery,
        voiceParts => l.voiceParts,
        returnReminder => l.returnReminder,
        onlineMap => l.onlineMap,
        language => l.language,
        theme => l.theme,
        csv => l.exportCsv,
        backup => l.backup,
        restore => l.restoreBackup,
        deleteAll => l.deleteAll,
        update => l.updateCheck,
        autoUpdate => l.autoUpdate,
      };

  String text(AppLocalizations l) => switch (this) {
        distance => l.helpDistance,
        time => l.helpTime,
        steps => l.helpSteps,
        averageSpeed => l.helpAverageSpeed,
        remaining => l.helpRemaining,
        currentSpeed => l.helpCurrentSpeed,
        maxSpeed => l.helpMaxSpeed,
        buttons => l.helpButtons,
        map => l.helpMap,
        wayBack => l.helpWayBack,
        returnPoint => l.helpReturnPoint,
        history => l.helpHistory,
        pace => l.helpPace,
        climb => l.helpClimb,
        calories => l.helpCalories,
        diary => l.helpDiary,
        gpx => l.helpGpx,
        streak => l.helpStreak,
        period => l.helpPeriod,
        chart => l.helpChart,
        records => l.helpRecords,
        awards => l.helpAwards,
        goal => l.helpGoal,
        autoPause => l.helpAutoPause,
        pauseAfter => l.helpPauseAfter,
        autoStart => l.helpAutoStart,
        startAfter => l.helpStartAfter,
        gpsMode => l.helpGpsMode,
        background => l.helpBackground,
        voice => l.helpVoice,
        voiceLanguage => l.helpVoiceLanguage,
        voiceEvery => l.helpVoiceEvery,
        voiceParts => l.helpVoiceParts,
        returnReminder => l.helpReturnReminder,
        onlineMap => l.helpOnlineMap,
        language => l.helpLanguage,
        theme => l.helpTheme,
        csv => l.helpCsv,
        backup => l.helpBackup,
        restore => l.helpRestore,
        deleteAll => l.helpDeleteAll,
        update => l.helpUpdate,
        autoUpdate => l.helpAutoUpdate,
      };
}

Future<void> showHelp(BuildContext context, Help help) {
  final l = AppLocalizations.of(context);
  return showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      scrollable: true,
      icon: const Icon(Icons.help_outline),
      title: Text(help.title(l)),
      content: Text(help.text(l)),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context), child: Text(l.gotIt)),
      ],
    ),
  );
}

class HelpButton extends StatelessWidget {
  const HelpButton(this.help, {super.key});

  final Help help;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return IconButton(
      tooltip: '${l.help} ${help.title(l)}',
      icon: const Icon(Icons.help_outline, size: 20),
      color: Theme.of(context).colorScheme.outline,
      onPressed: () => showHelp(context, help),
    );
  }
}

/// Puts a question mark after [child].
class WithHelp extends StatelessWidget {
  const WithHelp(this.help, {super.key, required this.child});

  final Help help;
  final Widget child;

  @override
  Widget build(BuildContext context) =>
      Row(children: [Expanded(child: child), HelpButton(help)]);
}

/// All explanations of one section on one page.
class HelpPage extends StatelessWidget {
  const HelpPage({super.key, required this.topics});

  final List<Help> topics;

  static Widget button(BuildContext context, List<Help> topics) => IconButton(
        tooltip: AppLocalizations.of(context).helpPage,
        icon: const Icon(Icons.help_outline),
        onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => HelpPage(topics: topics))),
      );

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l.helpPage)),
      body: SafeArea(
        child: ListView(
          children: [
            for (final topic in topics)
              ListTile(
                title: Text(topic.title(l),
                    style: Theme.of(context).textTheme.titleMedium),
                subtitle: Text(topic.text(l)),
              ),
          ],
        ),
      ),
    );
  }
}
