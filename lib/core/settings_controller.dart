import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'daily_goal.dart';
import 'walk_announcer.dart';
import 'walk_options.dart';

/// User settings, stored only on this phone.
class SettingsController extends ChangeNotifier {
  SettingsController(this._prefs);

  static const supportedLocales = [Locale('en'), Locale('ru'), Locale('ar')];

  final SharedPreferences _prefs;

  /// Null means "same as the phone".
  Locale? get locale {
    final code = _prefs.getString('language');
    for (final item in supportedLocales) {
      if (item.languageCode == code) return item;
    }
    return null;
  }

  ThemeMode get themeMode =>
      ThemeMode.values.asNameMap()[_prefs.getString('theme')] ??
      ThemeMode.system;

  DailyGoal get goal {
    final type = GoalType.values.asNameMap()[_prefs.getString('goalType')] ??
        GoalType.distance;
    return DailyGoal(
        type, _prefs.getDouble('goal.${type.name}') ?? type.defaultValue);
  }

  WalkOptions get walkOptions {
    const standard = WalkOptions();
    Duration seconds(String key, Duration other) {
      final value = _prefs.getInt(key);
      return value == null ? other : Duration(seconds: value);
    }

    return WalkOptions(
      autoPause: _prefs.getBool('autoPause') ?? standard.autoPause,
      pauseAfter: seconds('pauseAfter', standard.pauseAfter),
      autoStart: _prefs.getBool('autoStart') ?? standard.autoStart,
      startAfter: seconds('startAfter', standard.startAfter),
      gpsMode: GpsMode.values.asNameMap()[_prefs.getString('gpsMode')] ??
          standard.gpsMode,
    );
  }

  /// Maps are downloaded only after the user has agreed.
  bool get onlineMap => _prefs.getBool('onlineMap') ?? false;

  Future<void> setOnlineMap(bool value) =>
      _save(_prefs.setBool('onlineMap', value));

  /// The language of the voice. Null means the language of the app.
  Locale? get voiceLocale {
    final code = _prefs.getString('voice.language');
    return supportedLocales.where((l) => l.languageCode == code).firstOrNull;
  }

  Future<void> setVoiceLocale(Locale? value) => _save(value == null
      ? _prefs.remove('voice.language')
      : _prefs.setString('voice.language', value.languageCode));

  VoiceOptions get voice {
    bool flag(String key) => _prefs.getBool(key) ?? true;
    return VoiceOptions(
      enabled: flag('voice'),
      everyKm: _prefs.getDouble('voice.everyKm') ?? 1,
      time: flag('voice.time'),
      speed: flag('voice.speed'),
      remaining: flag('voice.remaining'),
      returnReminder: flag('returnReminder'),
    );
  }

  /// [key] is one of the keys used in [voice].
  Future<void> setVoiceFlag(String key, bool value) =>
      _save(_prefs.setBool(key, value));

  Future<void> setVoiceEveryKm(double value) =>
      _save(_prefs.setDouble('voice.everyKm', value));

  Future<void> setAutoPause(bool value) =>
      _save(_prefs.setBool('autoPause', value));

  Future<void> setPauseAfter(Duration value) =>
      _save(_prefs.setInt('pauseAfter', value.inSeconds));

  Future<void> setAutoStart(bool value) =>
      _save(_prefs.setBool('autoStart', value));

  Future<void> setStartAfter(Duration value) =>
      _save(_prefs.setInt('startAfter', value.inSeconds));

  Future<void> setGpsMode(GpsMode value) =>
      _save(_prefs.setString('gpsMode', value.name));

  /// Whether the user has already read why permissions are needed.
  bool get permissionsExplained =>
      _prefs.getBool('permissionsExplained') ?? false;

  Future<void> setPermissionsExplained() =>
      _save(_prefs.setBool('permissionsExplained', true));

  /// Looking for a new version without being asked, once a day.
  bool get autoUpdate => _prefs.getBool('autoUpdate') ?? false;

  Future<void> setAutoUpdate(bool value) =>
      _save(_prefs.setBool('autoUpdate', value));

  /// Returns true at most once a day.
  bool takeUpdateCheck(DateTime now) {
    final last = _prefs.getInt('updateCheckedAt') ?? 0;
    final passed = now.millisecondsSinceEpoch - last;
    if (!autoUpdate || passed >= 0 && passed < 86400000) return false;
    _prefs.setInt('updateCheckedAt', now.millisecondsSinceEpoch);
    return true;
  }

  Future<void> clear() => _save(_prefs.clear());

  Future<void> setLocale(Locale? value) => _save(value == null
      ? _prefs.remove('language')
      : _prefs.setString('language', value.languageCode));

  Future<void> setThemeMode(ThemeMode value) =>
      _save(_prefs.setString('theme', value.name));

  Future<void> setGoalType(GoalType value) =>
      _save(_prefs.setString('goalType', value.name));

  /// [direction] is 1 to increase the goal and -1 to decrease it.
  Future<void> changeGoal(int direction) {
    final type = goal.type;
    final next = DailyGoal(type, goal.value + direction * type.step);
    return _save(_prefs.setDouble('goal.${type.name}', next.value));
  }

  Future<void> _save(Future<bool> write) async {
    await write;
    notifyListeners();
  }
}
