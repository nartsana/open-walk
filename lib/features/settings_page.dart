import 'package:flutter/material.dart';

import '../core/daily_goal.dart';
import '../core/formatters.dart';
import '../core/settings_controller.dart';
import '../l10n/app_localizations.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key, required this.settings});

  final SettingsController settings;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) {
        final goal = settings.goal;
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
