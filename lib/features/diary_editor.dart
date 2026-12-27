import 'package:flutter/material.dart';

import '../core/diary.dart';
import '../l10n/app_localizations.dart';
import 'help.dart';

/// Optional marks and a note. Every change is saved at once.
class DiaryEditor extends StatefulWidget {
  const DiaryEditor({super.key, required this.diary, required this.onChanged});

  final Diary diary;
  final void Function(Diary) onChanged;

  @override
  State<DiaryEditor> createState() => _DiaryEditorState();
}

class _DiaryEditorState extends State<DiaryEditor> {
  late Diary _diary = widget.diary;
  late final _note = TextEditingController(text: _diary.note);

  static const _faces = [
    Icons.sentiment_very_dissatisfied,
    Icons.sentiment_dissatisfied,
    Icons.sentiment_neutral,
    Icons.sentiment_satisfied,
    Icons.sentiment_very_satisfied,
  ];

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  void _change(Diary diary) {
    setState(() => _diary = diary);
    widget.onChanged(diary);
  }

  Widget _marks(String label, String key, {bool faces = false}) {
    final colors = Theme.of(context).colorScheme;
    final chosen = _diary.toMap()[key] as int?;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label),
          Row(
            children: [
              for (var mark = 1; mark <= 5; mark++)
                IconButton(
                  tooltip: '$label: $mark',
                  isSelected: chosen == mark,
                  // The second tap removes the mark.
                  onPressed: () => _change(
                      _diary.withMark(key, chosen == mark ? null : mark)),
                  icon: faces
                      ? Icon(_faces[mark - 1],
                          size: 32,
                          color:
                              chosen == mark ? colors.primary : colors.outline)
                      : CircleAvatar(
                          radius: 16,
                          backgroundColor: chosen == mark
                              ? colors.primary
                              : colors.surfaceContainerHighest,
                          foregroundColor: chosen == mark
                              ? colors.onPrimary
                              : colors.onSurface,
                          child: Text('$mark'),
                        ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          WithHelp(Help.diary,
              child: Text(l.diary,
                  style: Theme.of(context).textTheme.titleMedium)),
          Text(l.diaryHint, style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 8),
          _marks(l.feelingBefore, 'feeling_before', faces: true),
          _marks(l.feelingAfter, 'feeling_after', faces: true),
          _marks(l.mood, 'mood', faces: true),
          _marks(l.energy, 'energy'),
          _marks(l.fatigue, 'fatigue'),
          const SizedBox(height: 8),
          TextField(
            controller: _note,
            minLines: 2,
            maxLines: 6,
            decoration: InputDecoration(
                labelText: l.note, border: const OutlineInputBorder()),
            onChanged: (text) => _change(_diary.withNote(text)),
          ),
        ],
      ),
    );
  }
}
