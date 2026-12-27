import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../core/daily_goal.dart';
import '../core/formatters.dart';
import '../core/settings_controller.dart';
import '../core/statistics.dart';
import '../core/walk.dart';
import '../core/walk_recorder.dart';
import '../l10n/app_localizations.dart';
import 'award_view.dart';
import 'bar_chart.dart';
import 'help.dart';

class StatsPage extends StatefulWidget {
  const StatsPage({super.key, required this.recorder, required this.settings});

  final WalkRecorder recorder;
  final SettingsController settings;

  @override
  State<StatsPage> createState() => _StatsPageState();
}

class _StatsPageState extends State<StatsPage> {
  Statistics? _stats;
  int? _walkId;
  StatsPeriod? _period;
  GoalType _measure = GoalType.distance;

  int get _firstWeekday =>
      MaterialLocalizations.of(context).firstDayOfWeekIndex;

  @override
  void initState() {
    super.initState();
    _walkId = widget.recorder.walkId;
    widget.recorder.addListener(_onRecorder);
    _load();
  }

  @override
  void dispose() {
    widget.recorder.removeListener(_onRecorder);
    super.dispose();
  }

  void _onRecorder() {
    if (widget.recorder.walkId == _walkId) return;
    _walkId = widget.recorder.walkId;
    _load();
  }

  Future<void> _load() async {
    final walks = await widget.recorder.repository.finished();
    if (!mounted) return;
    setState(() => _stats = Statistics(walks,
        goal: widget.settings.goal, now: DateTime.now()));
  }

  Future<void> _choose(PeriodKind kind) async {
    if (kind != PeriodKind.custom) {
      setState(() => _period =
          StatsPeriod.around(kind, DateTime.now(), _firstWeekday));
      return;
    }
    final stats = _stats!;
    final range = await showDateRangePicker(
      context: context,
      firstDate: stats.walks.isEmpty
          ? addDays(stats.today, -30)
          : dayOf(stats.walks.first.startedAt),
      lastDate: stats.today,
    );
    if (range == null || !mounted) return;
    setState(() => _period = StatsPeriod(
        kind, dayOf(range.start), addDays(dayOf(range.end), 1)));
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final stats = _stats;
    if (stats == null) return const SizedBox.shrink();
    final period = _period ??=
        StatsPeriod.around(PeriodKind.week, stats.today, _firstWeekday);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _streak(l, stats),
        const SizedBox(height: 16),
        Wrap(
          spacing: 8,
          children: [
            for (final (kind, name) in [
              (PeriodKind.day, l.periodDay),
              (PeriodKind.week, l.periodWeek),
              (PeriodKind.month, l.periodMonth),
              (PeriodKind.year, l.periodYear),
              (PeriodKind.custom, l.periodCustom),
            ])
              ChoiceChip(
                label: Text(name),
                selected: period.kind == kind,
                onSelected: (_) => _choose(kind),
              ),
          ],
        ),
        _navigation(l, stats, period),
        ..._chart(l, stats, period),
        ..._totals(l, stats, period),
        if (period.kind == PeriodKind.month) _calendar(l, stats, period),
        const Divider(height: 32),
        WithHelp(Help.records,
            child: Text(l.records,
                style: Theme.of(context).textTheme.titleMedium)),
        ..._records(l, stats),
        const Divider(height: 32),
        ..._awards(l, stats),
      ],
    );
  }

  Widget _row(String name, String value, [String? details]) => ListTile(
        dense: true,
        contentPadding: EdgeInsets.zero,
        title: Text(name),
        subtitle: details == null ? null : Text(details),
        trailing: Text(value, style: Theme.of(context).textTheme.titleMedium),
      );

  Widget _streak(AppLocalizations l, Statistics stats) {
    final colors = Theme.of(context).colorScheme;
    final streak = stats.streak;
    return Card(
      child: ListTile(
        leading: Icon(Icons.local_fire_department,
            size: 40, color: streak > 0 ? colors.primary : colors.outline),
        title: Text(l.streakDays(streak)),
        subtitle: Text(streak == 0
            ? l.streakHint
            : '${l.streakBest}: ${formatInteger(stats.bestStreak, l.localeName)}'),
        trailing: const HelpButton(Help.streak),
      ),
    );
  }

  Widget _navigation(
      AppLocalizations l, Statistics stats, StatsPeriod period) {
    final locale = l.localeName;
    final last = addDays(period.to, -1);
    final title = switch (period.kind) {
      PeriodKind.day => DateFormat.yMMMd(locale).format(period.from),
      PeriodKind.month => DateFormat.yMMMM(locale).format(period.from),
      PeriodKind.year => DateFormat.y(locale).format(period.from),
      _ => '${DateFormat.MMMd(locale).format(period.from)} – '
          '${DateFormat.yMMMd(locale).format(last)}',
    };
    final movable = period.kind != PeriodKind.custom;
    return Row(
      children: [
        if (movable)
          IconButton(
            tooltip: l.periodPrevious,
            icon: const Icon(Icons.chevron_left),
            onPressed: () =>
                setState(() => _period = period.shift(-1, _firstWeekday)),
          ),
        Expanded(
          child: Text(title,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium),
        ),
        if (movable)
          IconButton(
            tooltip: l.periodNext,
            icon: const Icon(Icons.chevron_right),
            onPressed: period.to.isAfter(stats.today)
                ? null
                : () =>
                    setState(() => _period = period.shift(1, _firstWeekday)),
          ),
      ],
    );
  }

  List<Widget> _chart(AppLocalizations l, Statistics stats, StatsPeriod period) {
    final parts = period.parts;
    if (parts.isEmpty) return const [];
    final locale = l.localeName;
    double value(Totals t) => switch (_measure) {
          GoalType.distance => t.km,
          GoalType.steps => t.steps.toDouble(),
          GoalType.minutes => t.time.inSeconds / 60,
        };
    final byDay = parts.first.kind == PeriodKind.day;
    final bars = [
      for (final part in parts)
        () {
          final amount = value(stats.between(part.from, part.to));
          final (short, full) = switch (part.kind) {
            PeriodKind.day => (
                period.kind == PeriodKind.week
                    ? DateFormat.E(locale).format(part.from)
                    : DateFormat.d(locale).format(part.from),
                DateFormat.MMMd(locale).format(part.from)
              ),
            PeriodKind.month => (
                DateFormat.LLL(locale).format(part.from),
                DateFormat.yMMMM(locale).format(part.from)
              ),
            _ => (
                DateFormat.y(locale).format(part.from),
                DateFormat.y(locale).format(part.from)
              ),
          };
          return Bar(
            value: amount,
            label: short,
            details: '$full: ${formatGoalAmount(_measure, amount, l)}',
            strong: !byDay || (stats.days[part.from]?.goalMet ?? false),
          );
        }(),
    ];
    return [
      const SizedBox(height: 8),
      WithHelp(Help.chart,
          child: Text(l.chart,
              style: Theme.of(context).textTheme.titleMedium)),
      BarChart(bars: bars, hint: byDay ? l.chartHintDays : l.chartHint),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        alignment: WrapAlignment.center,
        children: [
          for (final (type, name) in [
            (GoalType.distance, l.distance),
            (GoalType.steps, l.steps),
            (GoalType.minutes, l.walkTime),
          ])
            ChoiceChip(
              label: Text(name),
              selected: _measure == type,
              onSelected: (_) => setState(() => _measure = type),
            ),
        ],
      ),
    ];
  }

  List<Widget> _totals(
      AppLocalizations l, Statistics stats, StatsPeriod period) {
    final totals = stats.between(period.from, period.to);
    final speed = totals.averageKmh;
    String number(num value) => formatInteger(value, l.localeName);
    return [
      _row(l.distance,
          '${formatDecimal(totals.km, l.localeName)} ${l.unitKm}'),
      _row(l.steps, number(totals.steps)),
      _row(l.walkTime, formatDuration(totals.time)),
      _row(
          l.averageSpeed,
          speed == null
              ? '—'
              : '${formatDecimal(speed, l.localeName, digits: 1)} ${l.unitKmh}'),
      _row(l.walksCount, number(stats.walksBetween(period.from, period.to))),
      _row(l.goalsCompleted,
          number(stats.goalsBetween(period.from, period.to))),
    ];
  }

  Widget _calendar(AppLocalizations l, Statistics stats, StatsPeriod period) {
    final colors = Theme.of(context).colorScheme;
    final start =
        StatsPeriod.around(PeriodKind.week, period.from, _firstWeekday).from;
    final weeks = <Widget>[
      Row(
        children: [
          for (var i = 0; i < 7; i++)
            Expanded(
              child: Text(
                DateFormat.E(l.localeName).format(addDays(start, i)),
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.clip,
                softWrap: false,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
        ],
      ),
    ];
    for (var week = start;
        week.isBefore(period.to);
        week = addDays(week, 7)) {
      weeks.add(Row(
        children: [
          for (var i = 0; i < 7; i++)
            Expanded(
              child: () {
                final day = addDays(week, i);
                if (day.month != period.from.month) {
                  return const SizedBox(height: 44);
                }
                final info = stats.days[day];
                final met = info?.goalMet ?? false;
                return InkWell(
                  customBorder: const CircleBorder(),
                  onTap: info == null
                      ? null
                      : () => setState(() => _period = StatsPeriod.around(
                          PeriodKind.day, day, _firstWeekday)),
                  child: Container(
                    height: 40,
                    margin: const EdgeInsets.all(2),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: met ? colors.primary : null,
                      border: info == null
                          ? null
                          : Border.all(color: colors.primary, width: 2),
                    ),
                    child: Text(
                      DateFormat.d(l.localeName).format(day),
                      style:
                          TextStyle(color: met ? colors.onPrimary : null),
                    ),
                  ),
                );
              }(),
            ),
        ],
      ));
    }
    return Column(
      children: [
        const SizedBox(height: 16),
        ...weeks,
        const SizedBox(height: 8),
        Text(l.calendarHint,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }

  List<Widget> _records(AppLocalizations l, Statistics stats) {
    final locale = l.localeName;
    String date(DateTime d) => DateFormat.yMMMd(locale).format(d);
    String km(double meters) =>
        '${formatDecimal(meters / 1000, locale)} ${l.unitKm}';
    final longest = stats.longestWalk;
    final time = stats.longestTime;
    final fastest = stats.fastestWalk;
    final steps = stats.bestStepsDay;
    final distance = stats.bestDistanceDay;
    final rows = [
      if (longest != null)
        _row(l.recordWalk, km(longest.meters), date(longest.startedAt)),
      if (time != null)
        _row(l.recordTime, formatDuration(time.walkingTime),
            date(time.startedAt)),
      if (fastest != null)
        _row(
            l.recordSpeed,
            '${formatDecimal(fastest.totals.averageKmh!, locale, digits: 1)} ${l.unitKmh}',
            date(fastest.startedAt)),
      if (steps != null)
        _row(l.recordSteps, formatInteger(steps.totals.steps, locale),
            date(steps.day)),
      if (distance != null)
        _row(l.recordDay, km(distance.totals.meters), date(distance.day)),
      if (stats.bestStreak > 0)
        _row(l.streakBest, l.streakDays(stats.bestStreak)),
    ];
    return rows.isEmpty ? [Text(l.statsEmpty)] : rows;
  }

  List<Widget> _awards(AppLocalizations l, Statistics stats) {
    final earned = stats.awards;
    final all = [
      ...Award.all.where(earned.containsKey),
      ...Award.all.where((a) => !earned.containsKey(a)),
    ];
    return [
      WithHelp(Help.awards,
          child: Text(
              '${l.awards}: ${formatInteger(earned.length, l.localeName)}/${formatInteger(all.length, l.localeName)}',
              style: Theme.of(context).textTheme.titleMedium)),
      const SizedBox(height: 12),
      Wrap(
        spacing: 8,
        runSpacing: 16,
        alignment: WrapAlignment.center,
        children: [
          for (final award in all)
            AwardView(award: award, earned: earned.containsKey(award)),
        ],
      ),
    ];
  }
}
