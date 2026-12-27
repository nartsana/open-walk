import 'dart:async';

import 'package:flutter/material.dart';

import '../core/formatters.dart';
import '../core/settings_controller.dart';
import '../core/walk_session.dart';
import '../l10n/app_localizations.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key, required this.settings, required this.session});

  final SettingsController settings;
  final WalkSession session;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  Timer? _ticker;

  WalkSession get _session => widget.session;

  @override
  void initState() {
    super.initState();
    _session.addListener(_onSessionChanged);
    _updateTicker();
  }

  @override
  void dispose() {
    _session.removeListener(_onSessionChanged);
    _ticker?.cancel();
    super.dispose();
  }

  void _onSessionChanged() => setState(_updateTicker);

  /// The screen is redrawn every second only while a walk is being recorded.
  void _updateTicker() {
    _ticker?.cancel();
    _ticker = _session.status == WalkStatus.recording
        ? Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}))
        : null;
  }

  Future<void> _confirmFinish() async {
    final l = AppLocalizations.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l.finishQuestion),
        content: Text(l.finishNotSaved),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(l.cancel)),
          TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(l.finish)),
        ],
      ),
    );
    if (confirmed ?? false) _session.finish();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final goal = widget.settings.goal;
    final time = _session.walkingTime;
    final progress = goal.progress(
        distanceKm: _session.distanceKm, steps: _session.steps, time: time);
    final remaining = goal.remaining(
        distanceKm: _session.distanceKm, steps: _session.steps, time: time);
    final speed = _session.averageSpeedKmh;

    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Center(
                child: SizedBox.square(
                  dimension: 230,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      CircularProgressIndicator(
                        value: progress,
                        strokeWidth: 14,
                        strokeCap: StrokeCap.round,
                        backgroundColor:
                            theme.colorScheme.surfaceContainerHighest,
                      ),
                      Padding(
                        padding: const EdgeInsets.all(36),
                        child: FittedBox(
                          child: Column(
                            children: [
                              Text(
                                formatDecimal(
                                    _session.distanceKm, l.localeName),
                                style: theme.textTheme.displayLarge
                                    ?.copyWith(fontWeight: FontWeight.w600),
                              ),
                              Text(l.unitKm,
                                  style: theme.textTheme.titleLarge),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),
              _MetricRow(
                _Metric(l.walkTime, formatDuration(time)),
                _Metric(l.steps, formatInteger(_session.steps, l.localeName)),
              ),
              _MetricRow(
                _Metric(
                    l.averageSpeed,
                    speed == null
                        ? '—'
                        : '${formatDecimal(speed, l.localeName, digits: 1)} ${l.unitKmh}'),
                _Metric(
                    l.remaining,
                    remaining == 0
                        ? l.goalReached
                        : formatGoalAmount(goal.type, remaining, l)),
              ),
              const SizedBox(height: 8),
              Text(l.stageNotice,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          child: Row(children: _buttons(l)),
        ),
      ],
    );
  }

  List<Widget> _buttons(AppLocalizations l) {
    Widget primary(String text, IconData icon, VoidCallback onPressed) =>
        Expanded(
          child: FilledButton.icon(
            onPressed: onPressed,
            icon: Icon(icon),
            label: FittedBox(child: Text(text)),
          ),
        );
    final finish = Expanded(
      child: OutlinedButton.icon(
        onPressed: _confirmFinish,
        icon: const Icon(Icons.stop),
        label: FittedBox(child: Text(l.finish)),
      ),
    );
    const gap = SizedBox(width: 12);
    return switch (_session.status) {
      WalkStatus.idle => [primary(l.start, Icons.play_arrow, _session.start)],
      WalkStatus.recording => [
          finish,
          gap,
          primary(l.pause, Icons.pause, _session.pause)
        ],
      WalkStatus.paused => [
          finish,
          gap,
          primary(l.resume, Icons.play_arrow, _session.resume)
        ],
    };
  }
}

class _MetricRow extends StatelessWidget {
  const _MetricRow(this.first, this.second);

  final Widget first;
  final Widget second;

  @override
  Widget build(BuildContext context) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [Expanded(child: first), Expanded(child: second)],
      );
}

class _Metric extends StatelessWidget {
  const _Metric(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.all(8),
      child: Column(
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(value,
                style: text.headlineSmall
                    ?.copyWith(fontWeight: FontWeight.w600)),
          ),
          Text(label, textAlign: TextAlign.center, style: text.bodyMedium),
        ],
      ),
    );
  }
}
