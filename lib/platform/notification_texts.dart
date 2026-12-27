import 'dart:ui';

import '../core/walk_sensors.dart';
import '../l10n/app_localizations.dart';

/// Texts for the notification, which is shown without any screen being open.
({String title, String text}) notificationTexts(
    BackgroundWork work, Locale? chosen) {
  final code = (chosen ?? PlatformDispatcher.instance.locale).languageCode;
  final l = lookupAppLocalizations(
      Locale(const ['ru', 'ar'].contains(code) ? code : 'en'));
  return switch (work) {
    BackgroundWork.recording => (
        title: l.notificationTitle,
        text: l.notificationText
      ),
    BackgroundWork.autoPaused => (
        title: l.notificationPaused,
        text: l.notificationPausedText
      ),
    BackgroundWork.waiting => (
        title: l.notificationWaiting,
        text: l.notificationWaitingText
      ),
  };
}
