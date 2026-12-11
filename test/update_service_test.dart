import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:bilisub_studio/services/update_service.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pub_semver/pub_semver.dart';

void main() {
  late HttpServer server;
  late UpdateService service;
  final installerBytes = utf8.encode('fake-installer');

  setUp(() async {
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final digest = sha256.convert(installerBytes).toString();
    server.listen((request) async {
      if (request.uri.path == '/manifest') {
        request.response.headers.contentType = ContentType.json;
        request.response.write(
          jsonEncode({
            'version': '2.0.0',
            'notes': 'New release',
            'downloadUrl': 'http://127.0.0.1:${server.port}/installer',
            'sha256': digest,
          }),
        );
      } else {
        request.response.add(installerBytes);
      }
      await request.response.close();
    });
    service = UpdateService(
      manifestUrl: 'http://127.0.0.1:${server.port}/manifest',
      allowInsecureLocalhost: true,
    );
  });

  tearDown(() async {
    service.dispose();
    await server.close(force: true);
  });

  test('detects a newer version and downloads a verified installer', () async {
    final update = await service.checkForUpdate('1.0.0');
    expect(update, isNotNull);
    expect(update!.version.toString(), '2.0.0');

    final installer = await service.downloadInstaller(update);
    expect(await installer.readAsBytes(), installerBytes);
    await installer.parent.delete(recursive: true);
  });

  test('returns null when the current version is up to date', () async {
    expect(await service.checkForUpdate('2.0.0'), isNull);
  });

  test('rejects untrusted download host and cleans temp dir on checksum mismatch', () async {
    final untrustedServer = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => untrustedServer.close(force: true));
    final badDigest = sha256.convert(utf8.encode('other')).toString();
    untrustedServer.listen((request) async {
      if (request.uri.path == '/untrusted-manifest') {
        request.response.write(
          jsonEncode({
            'version': '2.0.0',
            'notes': 'Untrusted',
            'downloadUrl': 'https://evil.example.com/setup.exe',
            'sha256': badDigest,
          }),
        );
      } else if (request.uri.path == '/downgrade-redirect') {
        request.response.statusCode = HttpStatus.found;
        request.response.headers.set(
          HttpHeaders.locationHeader,
          'http://github.com/nikantiandi/English-learn/setup.exe',
        );
      } else if (request.uri.path == '/bad-hash-manifest') {
        request.response.write(
          jsonEncode({
            'version': '2.0.0',
            'notes': 'Bad hash',
            'downloadUrl': 'http://127.0.0.1:${untrustedServer.port}/installer',
            'sha256': badDigest,
          }),
        );
      } else {
        request.response.add(installerBytes);
      }
      await request.response.close();
    });

    final untrustedService = UpdateService(
      manifestUrl: 'http://127.0.0.1:${untrustedServer.port}/untrusted-manifest',
      allowInsecureLocalhost: true,
    );
    addTearDown(untrustedService.dispose);
    await expectLater(
      untrustedService.checkForUpdate('1.0.0'),
      throwsA(
        isA<UpdateServiceException>().having(
          (e) => e.message,
          'message',
          contains('可信域名'),
        ),
      ),
    );

    final downgradeService = UpdateService(
      manifestUrl: 'http://127.0.0.1:${untrustedServer.port}/downgrade-redirect',
      allowInsecureLocalhost: true,
    );
    addTearDown(downgradeService.dispose);
    await expectLater(
      downgradeService.checkForUpdate('1.0.0'),
      throwsA(
        isA<UpdateServiceException>().having(
          (e) => e.message,
          'message',
          contains('HTTPS'),
        ),
      ),
    );

    final badHashService = UpdateService(
      manifestUrl: 'http://127.0.0.1:${untrustedServer.port}/bad-hash-manifest',
      allowInsecureLocalhost: true,
    );
    addTearDown(badHashService.dispose);
    final info = await badHashService.checkForUpdate('1.0.0');
    expect(info, isNotNull);

    final beforeDirs = Directory.systemTemp
        .listSync()
        .whereType<Directory>()
        .where((d) => d.path.contains('english-learn-update-'))
        .map((d) => d.path)
        .toSet();

    await expectLater(
      badHashService.downloadInstaller(info!),
      throwsA(
        isA<UpdateServiceException>().having(
          (e) => e.message,
          'message',
          contains('校验失败'),
        ),
      ),
    );

    final afterDirs = Directory.systemTemp
        .listSync()
        .whereType<Directory>()
        .where((d) => d.path.contains('english-learn-update-'))
        .map((d) => d.path)
        .toSet();
    expect(afterDirs.difference(beforeDirs), isEmpty);
  });

  test('wraps invalid currentVersionText into UpdateServiceException', () async {
    await expectLater(
      service.checkForUpdate('读取中…'),
      throwsA(isA<UpdateServiceException>()),
    );
  });

  test('cleanupStaleTempDirs removes stale update folders and preserves fresh ones', () async {
    final sandbox = await Directory.systemTemp.createTemp('upd-cleanup-test-');
    addTearDown(() => sandbox.delete(recursive: true));
    final stale = await Directory('${sandbox.path}/english-learn-update-old').create();
    final fresh = await Directory('${sandbox.path}/english-learn-update-new').create();
    final unrelated = await Directory('${sandbox.path}/other-dir').create();

    // 传入 maxAge: Duration.zero 可清理旧目录；先验证负数/零与正值过滤行为。
    final removedZero = await UpdateService.cleanupStaleTempDirs(
      maxAge: const Duration(hours: 24),
      rootDir: sandbox,
    );
    expect(removedZero, 0);
    expect(await stale.exists(), isTrue);
    expect(await fresh.exists(), isTrue);

    final removedAll = await UpdateService.cleanupStaleTempDirs(
      maxAge: const Duration(milliseconds: -1),
      rootDir: sandbox,
    );
    expect(removedAll, 2);
    expect(await stale.exists(), isFalse);
    expect(await fresh.exists(), isFalse);
    expect(await unrelated.exists(), isTrue);
  });

  test('dispose 强制中止在途的临时 HttpClient 下载请求', () async {
    final stalledServer = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => stalledServer.close(force: true));
    final requestStarted = Completer<void>();
    stalledServer.listen((request) async {
      request.response.statusCode = HttpStatus.ok;
      request.response.add(utf8.encode('partial-chunk'));
      await request.response.flush();
      if (!requestStarted.isCompleted) requestStarted.complete();
      // 故意保持连接不关闭，等待客户端 dispose 强制断开
    });

    final disposableService = UpdateService(
      manifestUrl: 'http://127.0.0.1:${stalledServer.port}/manifest',
      allowInsecureLocalhost: true,
    );
    final info = UpdateInfo(
      version: Version.parse('2.0.0'),
      notes: 'slow',
      downloadUrl: Uri.parse('http://127.0.0.1:${stalledServer.port}/slow.exe'),
      sha256: sha256.convert(utf8.encode('partial-chunk')).toString(),
    );

    final downloadFuture = disposableService.downloadInstaller(info);
    await requestStarted.future;
    disposableService.dispose();

    await expectLater(downloadFuture, throwsA(anything));
  });
}
