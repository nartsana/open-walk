import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'daily_goal.dart';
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
