import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'core/settings_controller.dart';
import 'core/walk_session.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  runApp(OpenWalkApp(
    settings: SettingsController(prefs),
    session: WalkSession(),
  ));
}
