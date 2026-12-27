import 'package:flutter/material.dart';

import '../core/formatters.dart';
import '../core/walk_recorder.dart';
import '../core/walk_session.dart';
import '../l10n/app_localizations.dart';
import '../platform/updater.dart';

/// The state of the update and a button for the next step.
class UpdatePanel extends StatelessWidget {
  const UpdatePanel(
      {super.key,
      required this.updater,
      required this.recorder,
      this.onlyNews = false});

  final Updater updater;
  final WalkRecorder recorder;

  /// On the main screen nothing is shown until there is an update.
  final bool onlyNews;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([updater, recorder]),
        builder: (context, _) {
          final l = AppLocalizations.of(context);
          final update = updater.update;
          if (onlyNews && update == null) return const SizedBox.shrink();
          final size = update == null
              ? ''
              : '${formatDecimal(update.size / 1e6, l.localeName, digits: 0)} ${l.unitMb}';
          final note = update?.notes[l.localeName];
          final canInstall = recorder.status == WalkStatus.idle;
          final text = switch (updater.state) {
            UpdateState.idle => null,
            UpdateState.checking => l.updateChecking,
            UpdateState.upToDate => l.updateNone,
            UpdateState.available => [
                l.updateAvailable(update!.version, size),
                if (note is String) note,
                if (!canInstall) l.updateFinishWalk,
              ].join('\n'),
            UpdateState.downloading => l.updateDownloading,
            UpdateState.ready => l.updateInstalling,
            UpdateState.needsPermission => l.updatePermission,
            UpdateState.rejected => l.updateRejected,
            UpdateState.failed => l.updateFailed,
          };
          final install = canInstall ? updater.downloadAndInstall : null;
          return Column(
            children: [
              if (text != null) Text(text, textAlign: TextAlign.center),
              if (updater.state == UpdateState.downloading)
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: LinearProgressIndicator(value: updater.progress),
                )
              else if (update != null && !updater.busy)
                FilledButton.icon(
                  onPressed: install,
                  icon: const Icon(Icons.system_update),
                  label: Text(l.updateNow),
                )
              else if (!updater.busy)
                OutlinedButton.icon(
                  onPressed: updater.check,
                  icon: const Icon(Icons.refresh),
                  label: Text(l.updateCheck),
                ),
            ],
          );
        },
      );
}
