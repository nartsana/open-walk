import 'dart:ui';

import '../core/walk_sensors.dart';
import 'phone.dart';

/// Texts for the notification, which is shown without any screen being open.
({String title, String text}) notificationTexts(
    BackgroundWork work, Locale? chosen) {
  final l = currentTexts(chosen);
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
