import 'dart:convert';

import 'package:flutter/services.dart';

/// Saves and opens files with the system dialog, so the app needs no access to
/// the storage: the user chooses each file.
abstract final class Files {
  static const _channel = MethodChannel('open_walk/files');

  /// Returns false if the user has changed their mind.
  static Future<bool> save(String name, String type, String text) async =>
      await _channel.invokeMethod<bool>('save', {
        'name': name,
        'type': type,
        'bytes': utf8.encode(text),
      }) ??
      false;

  /// Returns null if the user has changed their mind.
  static Future<String?> open() async {
    final bytes = await _channel.invokeMethod<Uint8List>('open');
    return bytes == null ? null : utf8.decode(bytes);
  }
}
