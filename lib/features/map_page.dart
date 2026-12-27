import 'package:flutter/material.dart';

import '../core/formatters.dart';
import '../core/settings_controller.dart';
import '../core/walk_recorder.dart';
import '../l10n/app_localizations.dart';
import 'confirm_dialog.dart';
import 'empty_section.dart';
import 'help.dart';
import 'route_map.dart';

/// Asks before the first download of a map. Returns true if it is allowed.
Future<bool> enableOnlineMap(
    BuildContext context, SettingsController settings) async {
  final l = AppLocalizations.of(context);
  final agreed = await confirm(context,
      title: l.onlineMap, text: l.onlineMapExplanation, action: l.turnOn);
  if (agreed) await settings.setOnlineMap(true);
  return agreed;
}

class MapPage extends StatelessWidget {
  const MapPage({super.key, required this.settings, required this.recorder});

  final SettingsController settings;
  final WalkRecorder recorder;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([settings, recorder]),
      builder: (context, _) {
        final position =
            recorder.position ?? recorder.route.lastOrNull?.fix;
        if (position == null) {
          return EmptySection(
            icon: Icons.map_outlined,
            title: l.mapEmpty,
            text: recorder.gpsStatus == GpsStatus.searching
                ? l.gpsSearching
                : l.mapEmptyText,
          );
        }
        return Column(
          children: [
            if (!settings.onlineMap)
              Padding(
                padding: const EdgeInsetsDirectional.only(start: 16, end: 8),
                child: Row(
                  children: [
                    Expanded(child: Text(l.routeWithoutMap)),
                    TextButton(
                      onPressed: () => enableOnlineMap(context, settings),
                      child: Text(l.showMap),
                    ),
                  ],
                ),
              ),
            Expanded(
              child: RouteMap(
                route: recorder.route,
                onlineMap: settings.onlineMap,
                position: position,
                returnPoint: recorder.returnPoint,
                onLongPress: recorder.setReturnPoint,
              ),
            ),
            if (recorder.metersBackStraight != null)
              _WayBack(recorder: recorder),
          ],
        );
      },
    );
  }
}

class _WayBack extends StatelessWidget {
  const _WayBack({required this.recorder});

  final WalkRecorder recorder;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context).textTheme;
    final along = recorder.metersBack;
    final straight = recorder.metersBackStraight;
    String km(double meters) =>
        '≈ ${formatDecimal(meters / 1000, l.localeName)} ${l.unitKm}';
    final own = recorder.returnPoint != null;
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Flexible(
                child: Text(own ? l.toReturnPoint : l.toStart,
                    style: theme.titleMedium),
              ),
              const HelpButton(Help.wayBack),
            ],
          ),
          if (along != null) Text('${l.sameWay}: ${km(along)}'),
          if (straight != null) Text('${l.straightLine}: ${km(straight)}'),
          if (own)
            TextButton(
              onPressed: recorder.clearReturnPoint,
              child: Text(l.clearReturnPoint),
            )
          else
            Text(l.returnPointHint,
                textAlign: TextAlign.center, style: theme.bodySmall),
        ],
      ),
    );
  }
}
