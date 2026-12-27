import 'dart:async';

import 'package:flutter/material.dart';

import '../core/formatters.dart';
import '../core/settings_controller.dart';
import '../core/walk_announcer.dart';
import '../core/walk_recorder.dart';
import '../core/walk_session.dart';
import '../l10n/app_localizations.dart';
import '../platform/updater.dart';
import 'confirm_dialog.dart';
import 'help.dart';
import 'update_panel.dart';

class HomePage extends StatefulWidget {
  const HomePage(
      {super.key,
      required this.settings,
      required this.recorder,
      required this.announcer,
      required this.updater});

  final SettingsController settings;
  final WalkRecorder recorder;
  final WalkAnnouncer announcer;
  final Updater updater;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  Timer? _ticker;

  WalkRecorder get _recorder => widget.recorder;
  WalkStatus? _tickerStatus;

  @override
  void initState() {
    super.initState();
    _recorder.addListener(_onSessionChanged);
    _updateTicker();
  }

  @override
  void dispose() {
    _recorder.removeListener(_onSessionChanged);
    _ticker?.cancel();
    super.dispose();
  }

  void _onSessionChanged() => setState(_updateTicker);

  /// The screen is redrawn every second only while a walk is being recorded.
  void _updateTicker() {
    if (_tickerStatus == _recorder.status) return;
    _tickerStatus = _recorder.status;
    _ticker?.cancel();
    _ticker = _tickerStatus == WalkStatus.recording
        ? Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}))
        : null;
  }

  Future<void> _start() async {
    final l = AppLocalizations.of(context);
    if (!widget.settings.permissionsExplained) {
      final agreed = await confirm(context,
          title: l.permissionsTitle,
          text: l.permissionsText,
          action: l.continueLabel);
      if (!agreed) return;
      await widget.settings.setPermissionsExplained();
    }
    await _recorder.start();
  }

  Future<void> _finish() async {
    final l = AppLocalizations.of(context);
    final agreed = await confirm(context,
        title: l.finishQuestion, text: l.finishSaved, action: l.finish);
    if (agreed) await _recorder.finish();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final goal = widget.settings.goal;
    final idle = _recorder.status == WalkStatus.idle;
    final day = _recorder.today;
    // Between walks the screen shows the whole day.
    final shown = idle ? day : _recorder.walk;
    final progress = goal.progress(
        distanceKm: day.km, steps: day.steps, time: day.time);
    final remaining = goal.remaining(
        distanceKm: day.km, steps: day.steps, time: day.time);
    String speed(double? kmh) => kmh == null
        ? '—'
        : '${formatDecimal(kmh, l.localeName, digits: 1)} ${l.unitKmh}';

    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Center(
                child: GestureDetector(
                  onTap: () => showHelp(context, Help.distance),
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
                              Text(idle ? l.today : l.thisWalk,
                                  style: theme.textTheme.titleMedium),
                              Text(
                                formatDecimal(shown.km, l.localeName),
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
              ),
              const SizedBox(height: 20),
              _MetricRow(
                _Metric(Help.time, l.walkTime, formatDuration(shown.time)),
                _Metric(Help.steps, l.steps, formatInteger(shown.steps, l.localeName)),
              ),
              _MetricRow(
                _Metric(Help.averageSpeed, l.averageSpeed, speed(shown.averageKmh)),
                _Metric(
                    Help.remaining,
                    l.remaining,
                    remaining == 0
                        ? l.goalReached
                        : formatGoalAmount(goal.type, remaining, l)),
              ),
              if (!idle)
                _MetricRow(
                  _Metric(Help.currentSpeed, l.currentSpeed, speed(_recorder.currentSpeedKmh)),
                  _Metric(Help.maxSpeed, l.maxSpeed, speed(_recorder.maxSpeedKmh)),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          child: Column(
            children: [
              // Always visible, even when the numbers above need scrolling.
              if (_recorder.status == WalkStatus.idle)
                UpdatePanel(
                    updater: widget.updater,
                    recorder: _recorder,
                    onlyNews: true),
              ..._hints(l),
              const SizedBox(height: 8),
              Row(children: _buttons(l)),
            ],
          ),
        ),
      ],
    );
  }

  List<Widget> _hints(AppLocalizations l) {
    final sensors = _recorder.sensors;
    final gps = switch (_recorder.gpsStatus) {
      GpsStatus.off => null,
      GpsStatus.searching => _Hint(l.gpsSearching),
      GpsStatus.active => _Hint(l.gpsActive),
      GpsStatus.denied => _Hint(l.gpsDenied, onFix: sensors.openAppSettings),
      GpsStatus.approximate =>
        _Hint(l.gpsApproximate, onFix: sensors.openAppSettings),
      GpsStatus.disabled =>
        _Hint(l.gpsDisabled, onFix: sensors.openGpsSettings),
    };
    return [
      if (_recorder.restored) _Hint(l.restored),
      if (_recorder.status == WalkStatus.recording &&
          widget.settings.voice.returnReminder &&
          widget.announcer.shouldReturn(widget.settings.goal))
        _Hint('${l.timeToReturn}. ${l.timeToReturnText}'),
      if (_recorder.waiting) _Hint(l.waitingForWalk),
      ...switch (_recorder.autoPause) {
        null => const [],
        AutoPauseReason.still => [_Hint(l.autoPausedStill)],
        AutoPauseReason.vehicle => [_Hint(l.autoPausedVehicle)],
      },
      if (gps != null) gps,
      if (_recorder.status == WalkStatus.recording && _recorder.stepsDenied)
        _Hint(l.stepsDenied, onFix: sensors.openAppSettings),
    ];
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
        onPressed: _finish,
        icon: const Icon(Icons.stop),
        label: FittedBox(child: Text(l.finish)),
      ),
    );
    const gap = SizedBox(width: 12);
    return switch (_recorder.status) {
      WalkStatus.idle => [primary(l.start, Icons.play_arrow, _start)],
      WalkStatus.recording => [
          finish,
          gap,
          primary(l.pause, Icons.pause, _recorder.pause)
        ],
      WalkStatus.paused => [
          finish,
          gap,
          primary(l.resume, Icons.play_arrow, _recorder.resume)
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
  const _Metric(this.help, this.label, this.value);

  final Help help;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => showHelp(context, help),
      child: Padding(
      padding: const EdgeInsets.all(8),
      child: Column(
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(value,
                style: text.headlineSmall
                    ?.copyWith(fontWeight: FontWeight.w600)),
          ),
          Text.rich(
            TextSpan(text: '$label ', children: [
              WidgetSpan(
                alignment: PlaceholderAlignment.middle,
                child: Icon(Icons.help_outline,
                    size: 14, color: Theme.of(context).colorScheme.outline),
              ),
            ]),
            textAlign: TextAlign.center,
            style: text.bodyMedium,
          ),
        ],
      ),
      ),
    );
  }
}

/// A short message, with a button if the user can fix the problem.
class _Hint extends StatelessWidget {
  const _Hint(this.text, {this.onFix});

  final String text;
  final VoidCallback? onFix;

  @override
  Widget build(BuildContext context) => Column(
        children: [
          Text(text, textAlign: TextAlign.center),
          if (onFix != null)
            TextButton(
              onPressed: onFix,
              child: Text(AppLocalizations.of(context).openSettings),
            ),
        ],
      );
}
