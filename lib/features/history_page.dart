import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../core/formatters.dart';
import '../core/settings_controller.dart';
import '../core/walk.dart';
import '../core/walk_recorder.dart';
import '../l10n/app_localizations.dart';
import 'confirm_dialog.dart';
import 'walk_page.dart';

class HistoryPage extends StatefulWidget {
  const HistoryPage(
      {super.key, required this.recorder, required this.settings});

  final WalkRecorder recorder;
  final SettingsController settings;

  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage> {
  List<Walk>? _walks;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final walks = await widget.recorder.repository.finished();
    if (mounted) setState(() => _walks = walks);
  }

  Future<void> _delete(Walk walk) async {
    final l = AppLocalizations.of(context);
    if (!await confirm(context, title: l.deleteQuestion, action: l.delete)) {
      return;
    }
    await widget.recorder.delete(walk.id!);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final walks = _walks;
    if (walks == null) return const SizedBox.shrink();
    if (walks.isEmpty) return Center(child: Text(l.historyEmpty));
    final date = DateFormat.yMMMd(l.localeName).add_Hm();
    return ListView.separated(
      itemCount: walks.length,
      separatorBuilder: (_, __) => const Divider(height: 1),
      itemBuilder: (context, i) {
        final walk = walks[i];
        final speed = walk.totals.averageKmh;
        return ListTile(
          title: Text(
              '${formatDecimal(walk.totals.km, l.localeName)} ${l.unitKm}'),
          subtitle: Text([
            date.format(walk.startedAt),
            [
              formatDuration(walk.walkingTime),
              '${formatInteger(walk.steps, l.localeName)} ${l.unitSteps}',
              if (speed != null)
                '${formatDecimal(speed, l.localeName, digits: 1)} ${l.unitKmh}',
            ].join(' · '),
          ].join('\n')),
          isThreeLine: true,
          onTap: () async {
            await Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => WalkPage(
                    walk: walk,
                    repository: widget.recorder.repository,
                    settings: widget.settings)));
            await _load(); // the diary may have changed
          },
          trailing: IconButton(
            tooltip: l.delete,
            icon: const Icon(Icons.delete_outline),
            onPressed: () => _delete(walk),
          ),
        );
      },
    );
  }
}
