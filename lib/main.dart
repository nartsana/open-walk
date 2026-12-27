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
  final recorder = WalkRecorder(
    sensors: DeviceSensors(),
    repository: await WalkDatabase.open(),
  );
  await recorder.init();
  runApp(OpenWalkApp(
    settings: SettingsController(prefs),
    recorder: recorder,
  ));
}
