import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_walk/platform/updater.dart';

import 'fakes.dart';

void main() {
  late HttpServer server;
  late Directory cache;
  late FakeInstaller installer;
  late Updater updater;
  final random = Random(1);
  final apk = List.generate(300000, (_) => random.nextInt(256));
  final ranges = <String?>[];
  var breakAt = 0;
  var build = 20;
  late String hash;

  setUp(() async {
    ranges.clear();
    breakAt = 0;
    build = 20;
    hash = sha256.convert(apk).toString();
    cache = await Directory.systemTemp.createTemp('open_walk_update');
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      final response = request.response;
      switch (request.uri.path) {
        case '/update.json':
          response.write(jsonEncode({
            'version': '0.9.0',
            'build': build,
            'notes': {'ru': 'Новое'},
            'files': {
              'arm64-v8a': {'url': 'a.apk', 'size': apk.length, 'sha256': hash},
              'universal': {'url': 'u.apk', 'size': 1, 'sha256': 'x' * 64},
            },
          }));
        case '/a.apk': // GitHub also sends to another address
          await response.redirect(Uri.parse('/real.apk'));
          return;
        case '/real.apk':
          final range = request.headers.value('range');
          ranges.add(range);
          var from = 0;
          if (range != null) {
            from = int.parse(range.substring(6, range.length - 1));
            response.statusCode = HttpStatus.partialContent;
          }
          final part = apk.sublist(from);
          response.contentLength = part.length;
          if (breakAt > 0) {
            final socket = await response.detachSocket();
            socket.add(part.sublist(0, breakAt));
            breakAt = 0;
            await socket.flush();
            socket.destroy();
            return;
          }
          response.add(part);
      }
      await response.close();
    });
    installer = FakeInstaller()
      ..app = (build: 10, abis: ['arm64-v8a', 'armeabi-v7a'], cache: cache.path);
    updater = Updater(
        installer: installer,
        manifest: 'http://127.0.0.1:${server.port}/update.json');
  });
  tearDown(() async {
    await server.close(force: true);
    await cache.delete(recursive: true);
  });

  test('finds, downloads and installs the file for this phone', () async {
    await updater.check();
    expect(updater.state, UpdateState.available);
    expect(updater.update!.version, '0.9.0');
    expect(updater.update!.size, apk.length);
    await updater.downloadAndInstall();
    expect(await File(installer.installed_.single).readAsBytes(), apk);
    expect(updater.state, UpdateState.available);
  });

  test('continues an interrupted download', () async {
    await updater.check();
    breakAt = 100000;
    await updater.downloadAndInstall();
    expect(updater.state, UpdateState.failed);
    expect(installer.installed_, isEmpty);
    await updater.downloadAndInstall();
    expect(ranges.first, isNull);
    expect(ranges.last, matches(r'bytes=[1-9]\d*-'));
    expect(await File(installer.installed_.single).readAsBytes(), apk);
  });

  test('does not download again after the permission was given', () async {
    await updater.check();
    installer.answer = 'permission';
    await updater.downloadAndInstall();
    expect(updater.state, UpdateState.needsPermission);
    await updater.downloadAndInstall();
    expect(ranges, hasLength(1));
    expect(installer.installed_, hasLength(2));
  });

  test('says when Android refuses the file', () async {
    installer.answer = 'failed';
    await updater.check();
    await updater.downloadAndInstall();
    expect(updater.state, UpdateState.rejected);
  });

  test('never installs a damaged file', () async {
    hash = 'a' * 64;
    await updater.check();
    await updater.downloadAndInstall();
    expect(updater.state, UpdateState.failed);
    expect(installer.installed_, isEmpty);
  });

  test('the latest version and no internet', () async {
    build = 10;
    await updater.check();
    expect(updater.state, UpdateState.upToDate);
    await server.close(force: true);
    await updater.check();
    expect(updater.state, UpdateState.failed);
    await updater.check(quiet: true);
    expect(updater.state, UpdateState.idle);
  });
}
