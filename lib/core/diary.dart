/// How the user felt. Everything is optional; marks are from 1 to 5.
class Diary {
  const Diary({
    this.feelingBefore,
    this.feelingAfter,
    this.energy,
    this.mood,
    this.fatigue,
    this.note = '',
  });

  final int? feelingBefore;
  final int? feelingAfter;
  final int? energy;
  final int? mood;
  final int? fatigue;
  final String note;

  /// Column names in the database and in the backup.
  static const markKeys = [
    'feeling_before',
    'feeling_after',
    'energy',
    'mood',
    'fatigue',
  ];

  Map<String, Object?> toMap() => {
        'feeling_before': feelingBefore,
        'feeling_after': feelingAfter,
        'energy': energy,
        'mood': mood,
        'fatigue': fatigue,
        'note': note.isEmpty ? null : note,
      };

  factory Diary.fromMap(Map<String, Object?> map) {
    int? mark(String key) {
      final value = map[key];
      return value is int && value >= 1 && value <= 5 ? value : null;
    }

    final note = map['note'];
    return Diary(
      feelingBefore: mark('feeling_before'),
      feelingAfter: mark('feeling_after'),
      energy: mark('energy'),
      mood: mark('mood'),
      fatigue: mark('fatigue'),
      note: note is String ? note : '',
    );
  }

  Diary withMark(String key, int? value) =>
      Diary.fromMap({...toMap(), key: value});

  Diary withNote(String value) => Diary.fromMap({...toMap(), 'note': value});
}
