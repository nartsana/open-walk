import 'package:flutter/material.dart';

import '../core/exports.dart';
import '../core/settings_controller.dart';
import '../core/statistics.dart';
import '../core/walk_recorder.dart';
import '../core/walk_session.dart';
import '../l10n/app_localizations.dart';
import '../platform/files.dart';
import 'confirm_dialog.dart';
import 'help.dart';
import 'route_map.dart';

/// Export, backup, restoring and deletion of all data.
class DataSection extends StatelessWidget {
  const DataSection(
      {super.key, required this.recorder, required this.settings});

  final WalkRecorder recorder;
  final SettingsController settings;

  /// Runs [action] and shows the text it returns, if any.
  Future<void> _run(
      BuildContext context, Future<String?> Function() action) async {
    final l = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    String? text;
    try {
      text = await action();
    } on FormatException {
      text = l.backupDamaged;
    } catch (e) {
      debugPrint('Data: $e');
      text = l.fileFailed;
    }
    if (text != null) messenger.showSnackBar(SnackBar(content: Text(text)));
  }

  String _name(String extension) {
    final day = dayOf(DateTime.now()).toIso8601String().substring(0, 10);
    return 'open-walk-$day.$extension';
  }

  Future<String?> _csv(AppLocalizations l) async {
    final walks = await recorder.repository.finished();
    final text = walksToCsv(walks, [
      l.csvDate,
      l.csvStart,
      l.csvEnd,
      '${l.distance}, ${l.unitKm}',
      l.steps,
      '${l.walkTime}, ${l.unitMin}',
      '${l.averageSpeed}, ${l.unitKmh}',
      '${l.maxSpeed}, ${l.unitKmh}',
      l.dailyGoal,
      l.feelingBefore,
      l.feelingAfter,
      l.energy,
      l.mood,
      l.fatigue,
      l.note,
    ]);
    return await Files.save(_name('csv'), 'text/csv', text)
        ? l.fileSaved
        : null;
  }

  Future<String?> _backup(AppLocalizations l) async {
    final repository = recorder.repository;
    final walks = [
      for (final walk in await repository.finished())
        (walk: walk, route: await repository.route(walk.id!)),
    ];
    return await Files.save(
            _name('json'), 'application/json', encodeBackup(walks))
        ? l.fileSaved
        : null;
  }

  Future<String?> _restore(AppLocalizations l) async {
    final text = await Files.open();
    if (text == null) return null;
    final added = await recorder.import(decodeBackup(text));
    return l.restoredWalks(added);
  }

  Future<String?> _deleteAll(BuildContext context, AppLocalizations l) async {
    if (recorder.status != WalkStatus.idle) return l.finishWalkFirst;
    if (!await confirm(context,
        title: l.deleteAll, text: l.deleteAllText, action: l.deleteAll)) {
      return null;
    }
    await recorder.deleteAll();
    await settings.clear();
    await deleteMapCache();
    return l.deletedAll;
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    Widget item(Help help, IconData icon, String title, String text,
            Future<String?> Function() action) =>
        WithHelp(help, child: ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(icon),
          title: Text(title),
          subtitle: Text(text),
          onTap: () => _run(context, action),
        ));
    return Column(
      children: [
        item(Help.csv, Icons.table_chart_outlined, l.exportCsv, l.exportCsvText,
            () => _csv(l)),
        item(Help.backup, Icons.save_alt, l.backup, l.backupText, () => _backup(l)),
        item(Help.restore, Icons.restore, l.restoreBackup, l.restoreBackupText,
            () => _restore(l)),
        item(Help.deleteAll, Icons.delete_forever_outlined, l.deleteAll, l.deleteAllHint,
            () => _deleteAll(context, l)),
      ],
    );
  }
}
