import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../core/formatters.dart';
import '../core/route.dart';
import '../core/settings_controller.dart';
import '../core/walk.dart';
import '../l10n/app_localizations.dart';
import 'map_page.dart';
import 'route_map.dart';

/// One finished walk with its route.
class WalkPage extends StatefulWidget {
  const WalkPage(
      {super.key,
      required this.walk,
      required this.repository,
      required this.settings});

  final Walk walk;
  final WalkRepository repository;
  final SettingsController settings;

  @override
  State<WalkPage> createState() => _WalkPageState();
}

class _WalkPageState extends State<WalkPage> {
  List<RoutePoint>? _route;

  @override
  void initState() {
    super.initState();
    widget.repository.route(widget.walk.id!).then((route) {
      if (mounted) setState(() => _route = route);
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final walk = widget.walk;
    final totals = walk.totals;
    final route = _route;
    final height = route == null ? null : elevation(route);
    String number(double value, [int digits = 1]) =>
        formatDecimal(value, l.localeName, digits: digits);
    final average = totals.averageKmh;
    final rows = [
      (l.distance, '${number(totals.km, 2)} ${l.unitKm}'),
      (l.walkTime, formatDuration(totals.time)),
      (l.steps, formatInteger(totals.steps, l.localeName)),
      if (average != null) ...[
        (l.averageSpeed, '${number(average)} ${l.unitKmh}'),
        (
          l.pace,
          '${formatDuration(Duration(seconds: (3600 / average).round()))} ${l.unitPace}'
        ),
      ],
      if (walk.maxSpeed > 0)
        (l.maxSpeed, '${number(walk.maxSpeed * 3.6)} ${l.unitKmh}'),
      if (height != null && totals.meters > 0) ...[
        (l.climb, '≈ ${formatInteger(height.up, l.localeName)} ${l.unitM}'),
        (l.descent, '≈ ${formatInteger(height.down, l.localeName)} ${l.unitM}'),
      ],
      if (totals.meters > 0)
        (
          l.calories,
          '≈ ${formatInteger(estimateCalories(totals.meters), l.localeName)} ${l.unitKcal}'
        ),
    ];
    return Scaffold(
      appBar: AppBar(
          title: Text(DateFormat.yMMMd(l.localeName)
              .add_Hm()
              .format(walk.startedAt))),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: widget.settings,
          builder: (context, _) => ListView(
            children: [
              if (route != null && route.isNotEmpty)
                SizedBox(
                  height: 320,
                  child: RouteMap(
                      route: route, onlineMap: widget.settings.onlineMap),
                ),
              if (route != null &&
                  route.isNotEmpty &&
                  !widget.settings.onlineMap)
                TextButton(
                  onPressed: () => enableOnlineMap(context, widget.settings),
                  child: Text(l.showMap),
                ),
              for (final (label, value) in rows)
                ListTile(
                  dense: true,
                  title: Text(label),
                  trailing: Text(value,
                      style: Theme.of(context).textTheme.titleMedium),
                ),
              if (totals.meters > 0)
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(l.approximateNote,
                      style: Theme.of(context).textTheme.bodySmall),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
