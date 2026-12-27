import 'dart:ui';

import 'package:flutter/services.dart';

import '../core/walk_announcer.dart';
import '../l10n/app_localizations.dart';

/// The language chosen in the settings, or the language of the phone.
AppLocalizations currentTexts(Locale? chosen) {
  final code = (chosen ?? PlatformDispatcher.instance.locale).languageCode;
  return lookupAppLocalizations(
      Locale(const ['ru', 'ar'].contains(code) ? code : 'en'));
}

/// Voice, notifications, links and the version of the app.
class Phone implements WalkAlerts {
  const Phone(this.locale);

  static const _channel = MethodChannel('open_walk/app');
  static const downloadPage = 'https://github.com/nartsana/open-walk/releases';
  static const mapCopyright = 'https://www.openstreetmap.org/copyright';

  final Locale? Function() locale;

  @override
  Future<bool> speak(String text) async =>
      await _channel.invokeMethod<bool>('speak', {
        'text': text,
        'language': currentTexts(locale()).localeName,
      }) ??
      false;

  @override
  Future<void> notify(String title, String text) =>
      _channel.invokeMethod<void>('notify', {'title': title, 'text': text});

  static Future<void> openVoiceSettings() =>
      _channel.invokeMethod<void>('voiceSettings');

  static Future<void> openUrl(String url) =>
      _channel.invokeMethod<void>('openUrl', url);

  static Future<String?> version() async {
    try {
      return await _channel.invokeMethod<String>('version');
    } on MissingPluginException {
      return null; // in tests
    }
  }
}
