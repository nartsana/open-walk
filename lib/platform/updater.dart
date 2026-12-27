import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

enum UpdateState {
  idle,
  checking,
  upToDate,
  available,
  downloading,

  /// Downloaded; the system asks the user about the installation.
  ready,

  /// Android must first be told to trust this app with installing.
  needsPermission,

  /// Android has refused to install the file.
  rejected,
  failed,
}

class AppUpdate {
  const AppUpdate(
      {required this.version,
      required this.build,
      required this.url,
      required this.size,
      required this.sha256,
      required this.notes});

  final String version;
  final int build;
  final Uri url;
  final int size;
  final String sha256;

  /// What is new, by language code.
  final Map<String, Object?> notes;
}

/// What the updater needs to know about the phone.
typedef InstalledApp = ({int build, List<String> abis, String cache});

abstract interface class UpdateInstaller {
  Future<InstalledApp?> installed();

  /// Returns 'permission', 'cancelled' or 'failed'. If the update succeeds, Android
  /// restarts the app and nothing is returned.
  Future<String?> install(String path);
}

class SystemInstaller implements UpdateInstaller {
  const SystemInstaller();

  static const _channel = MethodChannel('open_walk/app');

  @override
  Future<InstalledApp?> installed() async {
    final info = await _channel.invokeMapMethod<String, Object?>('installed');
    if (info == null) return null;
    return (
      build: info['build'] as int,
      abis: (info['abis'] as List).cast<String>(),
      cache: info['cache'] as String,
    );
  }

  @override
  Future<String?> install(String path) =>
      _channel.invokeMethod<String>('install', path);
}

/// Checks for a new version on GitHub, downloads and installs it. Android
/// itself verifies that the update is signed with the same key.
class Updater extends ChangeNotifier {
  Updater({
    this.installer = const SystemInstaller(),
    this.manifest = const String.fromEnvironment('UPDATE_URL',
        defaultValue:
            'https://github.com/nartsana/open-walk/releases/download/dev/update.json'),
  });

  static const _timeout = Duration(seconds: 30);

  final UpdateInstaller installer;
  final String manifest;

  UpdateState state = UpdateState.idle;
  AppUpdate? update;

  /// From 0 to 1.
  double progress = 0;

  String? _cache;

  bool get busy =>
      state == UpdateState.checking || state == UpdateState.downloading;

  void _set(UpdateState value) {
    state = value;
    notifyListeners();
  }

  /// With [quiet] a failure is not shown: nobody has asked for this check.
  Future<void> check({bool quiet = false}) async {
    if (busy) return;
    _set(UpdateState.checking);
    final client = HttpClient()..connectionTimeout = _timeout;
    try {
      final installed = await installer.installed();
      if (installed == null) return _set(UpdateState.idle);
      _cache = installed.cache;
      final request = await client.getUrl(Uri.parse(manifest));
      final response = await request.close().timeout(_timeout);
      if (response.statusCode != HttpStatus.ok) {
        throw HttpException('Status ${response.statusCode}');
      }
      final text = await utf8.decodeStream(response).timeout(_timeout);
      final data = jsonDecode(text) as Map<String, dynamic>;
      final files = data['files'] as Map<String, dynamic>;
      // A file for the processor of this phone is much smaller.
      final name = installed.abis
          .firstWhere(files.containsKey, orElse: () => 'universal');
      final file = files[name] as Map<String, dynamic>;
      final build = data['build'] as int;
      if (build <= installed.build) {
        update = null;
        return _set(UpdateState.upToDate);
      }
      update = AppUpdate(
        version: data['version'] as String,
        build: build,
        url: Uri.parse(manifest).resolve(file['url'] as String),
        size: file['size'] as int,
        sha256: file['sha256'] as String,
        notes: data['notes'] as Map<String, dynamic>? ?? const {},
      );
      _set(UpdateState.available);
    } catch (e) {
      debugPrint('Update check: $e');
      _set(quiet ? UpdateState.idle : UpdateState.failed);
    } finally {
      client.close(force: true);
    }
  }

  Future<void> downloadAndInstall() async {
    final update = this.update;
    if (update == null || busy) return;
    progress = 0;
    _set(UpdateState.downloading);
    try {
      final file = await _download(update);
      _set(UpdateState.ready);
      final result = await installer.install(file.path);
      _set(switch (result) {
        'permission' => UpdateState.needsPermission,
        'failed' => UpdateState.rejected,
        _ => UpdateState.available,
      });
    } catch (e) {
      debugPrint('Update: $e');
      _set(UpdateState.failed);
    }
  }

  Future<File> _download(AppUpdate update) async {
    final folder = Directory('$_cache/updates');
    await folder.create(recursive: true);
    final name = update.sha256.substring(0, 16);
    await for (final old in folder.list()) {
      if (!old.path.contains(name)) await old.delete();
    }
    final file = File('${folder.path}/$name.apk');
    var have = await file.exists() ? await file.length() : 0;
    if (have > update.size) {
      await file.delete();
      have = 0;
    }

    if (have < update.size) {
      final client = HttpClient()..connectionTimeout = _timeout;
      IOSink? sink;
      try {
        final request = await client.getUrl(update.url);
        // Continue an interrupted download.
        if (have > 0) request.headers.set(HttpHeaders.rangeHeader, 'bytes=$have-');
        final response = await request.close().timeout(_timeout);
        final continues = response.statusCode == HttpStatus.partialContent;
        if (!continues) {
          have = 0;
          if (response.statusCode != HttpStatus.ok) {
            throw HttpException('Status ${response.statusCode}');
          }
        }
        sink = file.openWrite(
            mode: continues ? FileMode.append : FileMode.write);
        await for (final chunk in response.timeout(_timeout)) {
          sink.add(chunk);
          have += chunk.length;
          final now = (have / update.size).clamp(0, 1).toDouble();
          if (now - progress > 0.01 || now < progress) {
            progress = now;
            notifyListeners();
          }
        }
      } finally {
        // What has been received stays for the next attempt.
        await sink?.close();
        client.close(force: true);
      }
    }

    final hash = await sha256.bind(file.openRead()).first;
    if (hash.toString() != update.sha256) {
      if (await file.length() >= update.size) await file.delete();
      throw const FormatException('The file is incomplete or damaged');
    }
    return file;
  }
}
