import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'core/settings_controller.dart';
import 'core/walk_announcer.dart';
import 'core/walk_recorder.dart';
import 'features/award_view.dart';
import 'platform/device_sensors.dart';
import 'platform/phone.dart';
import 'platform/updater.dart';
import 'platform/walk_database.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  final settings = SettingsController(prefs);
  final recorder = WalkRecorder(
    sensors: DeviceSensors(locale: () => settings.locale),
    repository: await WalkDatabase.open(),
    options: () => settings.walkOptions,
    goal: () => settings.goal,
  );
  await recorder.init();
  final phone = Phone(() => settings.locale, () => settings.voiceLocale);
  final announcer = WalkAnnouncer(
    recorder: recorder,
    alerts: phone,
    options: () => settings.voice,
    goal: () => settings.goal,
    texts: () => currentTexts(settings.locale),
    speechTexts: () => phone.speechTexts,
    awardName: awardName,
  );
  settings.addListener(recorder.onOptionsChanged);
  runApp(OpenWalkApp(
    settings: settings,
    recorder: recorder,
    announcer: announcer,
    updater: Updater(),
  ));
}
