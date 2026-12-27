import 'package:flutter/material.dart';

import '../core/daily_goal.dart';
import '../core/formatters.dart';
import '../core/settings_controller.dart';
import '../core/walk_announcer.dart';
import '../core/walk_options.dart';
import '../core/walk_recorder.dart';
import '../core/walk_sensors.dart';
import '../l10n/app_localizations.dart';
import '../platform/phone.dart';
import '../platform/updater.dart';
import 'confirm_dialog.dart';
import 'data_section.dart';
import 'help.dart';
import 'map_page.dart';
import 'update_panel.dart';
import 'voice_status.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage(
      {super.key,
      required this.settings,
      required this.recorder,
      required this.updater,
      required this.alerts});

  final SettingsController settings;
  final WalkRecorder recorder;
  final Updater updater;

  WalkSensors get sensors => recorder.sensors;
  final WalkAlerts alerts;

  static const _languages = {
    'ru': 'Русский',
    'en': 'English',
    'ar': 'العربية',
  };

  Future<void> _setAutoStart(BuildContext context, bool value) async {
    if (!value) return settings.setAutoStart(false);
    final l = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    void say(String text) =>
        messenger.showSnackBar(SnackBar(
            content: Text(text), duration: const Duration(seconds: 10)));

    if (await sensors.stepSensor() == StepSensor.none) {
      return say(l.autoStartUnsupported);
    }
    if (!context.mounted ||
        !await confirm(context,
            title: l.autoStart,
            text: l.autoStartExplanation,
            action: l.turnOn)) {
      return;
    }
    if (!await sensors.stepsAllowed(ask: true)) return say(l.stepsDenied);
    await sensors.requestNotifications();
    await sensors.location(ask: true);
    await settings.setAutoStart(true);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) {
        final goal = settings.goal;
        final options = settings.walkOptions;
        final voice = settings.voice;
        Widget voicePart(String label, String key, bool value) => FilterChip(
              label: Text(label),
              selected: value,
              onSelected: (v) => settings.setVoiceFlag(key, v),
            );
        String minutes(Duration d) => d.inSeconds < 60
            ? '${d.inSeconds} ${l.unitSec}'
            : '${d.inMinutes} ${l.unitMin}';
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            WithHelp(Help.goal, child: _Header(l.dailyGoal)),
            _Choice<GoalType>(
              label: l.goalType,
              value: goal.type,
              options: {
                GoalType.distance: l.goalDistance,
                GoalType.steps: l.goalSteps,
                GoalType.minutes: l.goalMinutes,
              },
              onChanged: settings.setGoalType,
            ),
            Row(
              children: [
                IconButton.filledTonal(
                  tooltip: l.decrease,
                  onPressed: goal.value > goal.type.min
                      ? () => settings.changeGoal(-1)
                      : null,
                  icon: const Icon(Icons.remove),
                ),
                Expanded(
                  child: Text(
                    formatGoalAmount(goal.type, goal.value, l),
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                ),
                IconButton.filledTonal(
                  tooltip: l.increase,
                  onPressed: goal.value < goal.type.max
                      ? () => settings.changeGoal(1)
                      : null,
                  icon: const Icon(Icons.add),
                ),
              ],
            ),
            const Divider(height: 32),
            _Header(l.recording),
            WithHelp(Help.autoPause, child: SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(l.autoPause),
              subtitle: Text(l.autoPauseText),
              value: options.autoPause,
              onChanged: settings.setAutoPause,
            )),
            if (options.autoPause)
              WithHelp(Help.pauseAfter, child: _Choice<Duration>(
                label: l.pauseAfter,
                value: options.pauseAfter,
                options: {
                  for (final s in const [30, 60, 120, 300])
                    Duration(seconds: s): minutes(Duration(seconds: s)),
                },
                onChanged: settings.setPauseAfter,
              )),
            WithHelp(Help.autoStart, child: SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(l.autoStart),
              subtitle: Text(l.autoStartText),
              value: options.autoStart,
              onChanged: (value) => _setAutoStart(context, value),
            )),
            if (options.autoStart)
              WithHelp(Help.startAfter, child: _Choice<Duration>(
                label: l.startAfter,
                value: options.startAfter,
                options: {
                  for (final m in const [1, 2, 3, 5])
                    Duration(minutes: m): minutes(Duration(minutes: m)),
                },
                onChanged: settings.setStartAfter,
              )),
            WithHelp(Help.gpsMode, child: _Choice<GpsMode>(
              label: l.gpsMode,
              value: options.gpsMode,
              options: {
                GpsMode.precise: l.gpsPrecise,
                GpsMode.balanced: l.gpsBalanced,
                GpsMode.economy: l.gpsEconomy,
              },
              onChanged: settings.setGpsMode,
            )),
            WithHelp(Help.background, child: ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(l.backgroundWork),
              subtitle: Text(l.backgroundWorkText),
              trailing: const Icon(Icons.open_in_new),
              onTap: sensors.openBatterySettings,
            )),
            const Divider(height: 32),
            _Header(l.voice),
            WithHelp(Help.voice, child: SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(l.voicePrompts),
              value: voice.enabled,
              onChanged: (v) => settings.setVoiceFlag('voice', v),
            )),
            if (voice.enabled) ...[
              WithHelp(Help.voiceEvery, child: _Choice<double>(
                label: l.voiceEvery,
                value: voice.everyKm,
                options: {
                  for (final km in const [0.5, 1.0, 2.0, 5.0])
                    km: formatGoalAmount(GoalType.distance, km, l),
                },
                onChanged: settings.setVoiceEveryKm,
              )),
              WithHelp(Help.voiceParts, child: Text('${l.voiceParts}:')),
              Wrap(
                spacing: 8,
                children: [
                  voicePart(l.walkTime, 'voice.time', voice.time),
                  voicePart(l.averageSpeed, 'voice.speed', voice.speed),
                  voicePart(l.remaining, 'voice.remaining', voice.remaining),
                ],
              ),
              const SizedBox(height: 8),
              WithHelp(
                Help.voiceLanguage,
                child: _Choice<String>(
                  label: l.voiceLanguage,
                  value: settings.voiceLocale?.languageCode ?? '',
                  options: {'': l.asApp, ..._languages},
                  onChanged: (code) => settings
                      .setVoiceLocale(code.isEmpty ? null : Locale(code)),
                ),
              ),
              VoiceStatusView(
                language: (settings.voiceLocale ??
                        Localizations.localeOf(context))
                    .languageCode,
                alerts: alerts,
              ),
            ],
            WithHelp(Help.returnReminder, child: SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(l.returnReminder),
              subtitle: Text(l.returnReminderText),
              value: voice.returnReminder,
              onChanged: (v) => settings.setVoiceFlag('returnReminder', v),
            )),
            const Divider(height: 32),
            WithHelp(Help.onlineMap, child: SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(l.onlineMap),
              subtitle: Text(l.onlineMapText),
              value: settings.onlineMap,
              onChanged: (v) => v
                  ? enableOnlineMap(context, settings)
                  : settings.setOnlineMap(false),
            )),
            const Divider(height: 32),
            WithHelp(Help.language, child: _Choice<String>(
              label: l.language,
              value: settings.locale?.languageCode ?? '',
              options: {
                '': l.asSystem,
                ..._languages,
              },
              onChanged: (code) =>
                  settings.setLocale(code.isEmpty ? null : Locale(code)),
            )),
            WithHelp(Help.theme, child: _Choice<ThemeMode>(
              label: l.theme,
              value: settings.themeMode,
              options: {
                ThemeMode.system: l.asSystem,
                ThemeMode.light: l.themeLight,
                ThemeMode.dark: l.themeDark,
              },
              onChanged: settings.setThemeMode,
            )),
            const Divider(height: 32),
            _Header(l.data),
            DataSection(recorder: recorder, settings: settings),
            const Divider(height: 32),
            _Header(l.privacy),
            Text(l.privacyText),
            const Divider(height: 32),
            FutureBuilder(
              future: Phone.version(),
              builder: (context, version) => ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text('${l.version} ${version.data ?? ''}'),
                subtitle: Text(l.downloadPage),
                trailing: const Icon(Icons.open_in_new),
                onTap: () => Phone.openUrl(Phone.downloadPage),
              ),
            ),
            WithHelp(Help.update, child: UpdatePanel(updater: updater, recorder: recorder)),
            WithHelp(Help.autoUpdate, child: SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(l.autoUpdate),
              subtitle: Text(l.autoUpdateText),
              value: settings.autoUpdate,
              onChanged: settings.setAutoUpdate,
            )),
          ],
        );
      },
    );
  }
}

class _Header extends StatelessWidget {
  const _Header(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(text, style: Theme.of(context).textTheme.titleMedium),
      );
}

class _Choice<T> extends StatelessWidget {
  const _Choice({
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
  });

  final String label;
  final T value;
  final Map<T, String> options;
  final void Function(T) onChanged;

  @override
  Widget build(BuildContext context) => Row(
        children: [
          Expanded(child: Text(label)),
          DropdownButton<T>(
            value: value,
            underline: const SizedBox.shrink(),
            items: [
              for (final e in options.entries)
                DropdownMenuItem<T>(value: e.key, child: Text(e.value)),
            ],
            onChanged: (v) {
              if (v != null) onChanged(v);
            },
          ),
        ],
      );
}
