import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'core/settings_controller.dart';
import 'core/walk_recorder.dart';
import 'platform/device_sensors.dart';
import 'platform/walk_database.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  final settings = SettingsController(prefs);
  final recorder = WalkRecorder(
    sensors: DeviceSensors(locale: () => settings.locale),
    repository: await WalkDatabase.open(),
    options: () => settings.walkOptions,
  );
  await recorder.init();
  settings.addListener(recorder.onOptionsChanged);
  runApp(OpenWalkApp(
    settings: settings,
    recorder: recorder,
  ));
}
