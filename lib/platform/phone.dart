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

enum VoiceState { ok, download, none }

typedef VoiceStatus = ({VoiceState state, String? engine});

/// Voice, notifications, links and the version of the app.
class Phone implements WalkAlerts {
  const Phone(this.locale, this.voiceLocale);

  static const _channel = MethodChannel('open_walk/app');
  static const downloadPage = 'https://github.com/nartsana/open-walk/releases';
  static const mapCopyright = 'https://www.openstreetmap.org/copyright';

  final Locale? Function() locale;

  /// The language of the voice, if it differs from the language of the app.
  final Locale? Function() voiceLocale;

  AppLocalizations get speechTexts =>
      currentTexts(voiceLocale() ?? locale());

  @override
  Future<bool> speak(String text) async =>
      await _channel.invokeMethod<bool>('speak', {
        'text': text,
        'language': speechTexts.localeName,
      }) ??
      false;

  @override
  Future<void> notify(String title, String text) =>
      _channel.invokeMethod<void>('notify', {'title': title, 'text': text});

  static Future<VoiceStatus> voiceStatus(String language) async {
    try {
      final answer = await _channel.invokeMapMethod<String, String?>(
          'voiceStatus', language);
      return (
        state: VoiceState.values.asNameMap()[answer?['state']] ??
            VoiceState.none,
        engine: answer?['engine']
      );
    } on MissingPluginException {
      return (state: VoiceState.none, engine: null); // in tests
    }
  }

  /// [engine] is the speech program that knows the language.
  static Future<void> downloadVoice(String? engine) =>
      _channel.invokeMethod<void>('downloadVoice', engine);

  static Future<void> installSpeech() =>
      _channel.invokeMethod<void>('installSpeech');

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
