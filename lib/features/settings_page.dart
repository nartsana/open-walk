import 'package:flutter/material.dart';

import '../core/daily_goal.dart';
import '../core/formatters.dart';
import '../core/settings_controller.dart';
import '../core/walk_options.dart';
import '../core/walk_sensors.dart';
import '../l10n/app_localizations.dart';
import 'confirm_dialog.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage(
      {super.key, required this.settings, required this.sensors});

  final SettingsController settings;
  final WalkSensors sensors;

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
        String minutes(Duration d) => d.inSeconds < 60
            ? '${d.inSeconds} ${l.unitSec}'
            : '${d.inMinutes} ${l.unitMin}';
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _Header(l.dailyGoal),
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
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(l.autoPause),
              subtitle: Text(l.autoPauseText),
              value: options.autoPause,
              onChanged: settings.setAutoPause,
            ),
            if (options.autoPause)
              _Choice<Duration>(
                label: l.pauseAfter,
                value: options.pauseAfter,
                options: {
                  for (final s in const [30, 60, 120, 300])
                    Duration(seconds: s): minutes(Duration(seconds: s)),
                },
                onChanged: settings.setPauseAfter,
              ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(l.autoStart),
              subtitle: Text(l.autoStartText),
              value: options.autoStart,
              onChanged: (value) => _setAutoStart(context, value),
            ),
            if (options.autoStart)
              _Choice<Duration>(
                label: l.startAfter,
                value: options.startAfter,
                options: {
                  for (final m in const [1, 2, 3, 5])
                    Duration(minutes: m): minutes(Duration(minutes: m)),
                },
                onChanged: settings.setStartAfter,
              ),
            _Choice<GpsMode>(
              label: l.gpsMode,
              value: options.gpsMode,
              options: {
                GpsMode.precise: l.gpsPrecise,
                GpsMode.balanced: l.gpsBalanced,
                GpsMode.economy: l.gpsEconomy,
              },
              onChanged: settings.setGpsMode,
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(l.backgroundWork),
              subtitle: Text(l.backgroundWorkText),
              trailing: const Icon(Icons.open_in_new),
              onTap: sensors.openBatterySettings,
            ),
            const Divider(height: 32),
            _Choice<String>(
              label: l.language,
              value: settings.locale?.languageCode ?? '',
              options: {
                '': l.asSystem,
                'ru': 'Русский',
                'en': 'English',
                'ar': 'العربية',
              },
              onChanged: (code) =>
                  settings.setLocale(code.isEmpty ? null : Locale(code)),
            ),
            _Choice<ThemeMode>(
              label: l.theme,
              value: settings.themeMode,
              options: {
                ThemeMode.system: l.asSystem,
                ThemeMode.light: l.themeLight,
                ThemeMode.dark: l.themeDark,
              },
              onChanged: settings.setThemeMode,
            ),
            const Divider(height: 32),
            _Header(l.privacy),
            Text(l.privacyText),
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
