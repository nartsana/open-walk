import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../core/exports.dart';
import '../core/formatters.dart';
import '../core/route.dart';
import '../core/settings_controller.dart';
import '../core/walk.dart';
import '../l10n/app_localizations.dart';
import '../platform/files.dart';
import 'diary_editor.dart';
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

  Future<void> _exportGpx() async {
    final l = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final walk = widget.walk;
    final name = walk.startedAt
        .toIso8601String()
        .substring(0, 16)
        .replaceAll(':', '-')
        .replaceAll('T', '-');
    String? text;
    try {
      final saved = await Files.save('open-walk-$name.gpx',
          'application/gpx+xml', walkToGpx(walk, _route!));
      if (saved) text = l.fileSaved;
    } catch (e) {
      debugPrint('GPX: $e');
      text = l.fileFailed;
    }
    if (text != null) messenger.showSnackBar(SnackBar(content: Text(text)));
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
              .format(walk.startedAt)),
          actions: [
            if (route != null && route.isNotEmpty)
              IconButton(
                tooltip: l.exportGpx,
                icon: const Icon(Icons.ios_share),
                onPressed: _exportGpx,
              ),
          ]),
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
              DiaryEditor(
                diary: walk.diary,
                onChanged: (diary) =>
                    widget.repository.saveDiary(walk.id!, diary),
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
