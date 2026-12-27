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

  test('downloadInstaller throttles progress callbacks and always reports final 100%', () async {
    final chunkServer = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => chunkServer.close(force: true));
    final chunks = List.generate(10, (i) => utf8.encode('chunk-$i-'));
    final fullBytes = chunks.expand((c) => c).toList();
    final digest = sha256.convert(fullBytes).toString();
    chunkServer.listen((request) async {
      request.response.statusCode = HttpStatus.ok;
      request.response.headers.contentLength = fullBytes.length;
      for (final chunk in chunks) {
        request.response.add(chunk);
        await request.response.flush();
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      await request.response.close();
    });

    final throttledService = UpdateService(
      manifestUrl: 'http://127.0.0.1:${chunkServer.port}/manifest',
      allowInsecureLocalhost: true,
    );
    addTearDown(throttledService.dispose);
    final info = UpdateInfo(
      version: Version.parse('2.1.0'),
      notes: 'throttled',
      downloadUrl: Uri.parse('http://127.0.0.1:${chunkServer.port}/setup.exe'),
      sha256: digest,
    );

    final events = <(int, int?)>[];
    final file = await throttledService.downloadInstaller(
      info,
      progressInterval: const Duration(milliseconds: 120),
      onProgress: (received, total) => events.add((received, total)),
    );
    addTearDown(() => file.parent.delete(recursive: true));

    expect(await file.readAsBytes(), fullBytes);
    expect(events, isNotEmpty);
    expect(events.length, lessThan(chunks.length));
    expect(events.last, (fullBytes.length, fullBytes.length));
  });

  test('downloadInstaller resumes from existing .part file on HTTP 206', () async {
    final fullBytes = utf8.encode('0123456789ABCDEF-resumed-installer');
    final prefix = fullBytes.sublist(0, 12);
    final digest = sha256.convert(fullBytes).toString();
    final rangeHeaders = <String?>[];

    final rangeServer = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => rangeServer.close(force: true));
    rangeServer.listen((request) async {
      final rangeHeader = request.headers.value(HttpHeaders.rangeHeader);
      rangeHeaders.add(rangeHeader);
      if (rangeHeader == 'bytes=${prefix.length}-') {
        request.response.statusCode = HttpStatus.partialContent;
        request.response.headers.set(
          HttpHeaders.contentRangeHeader,
          'bytes ${prefix.length}-${fullBytes.length - 1}/${fullBytes.length}',
        );
        final rest = fullBytes.sublist(prefix.length);
        request.response.headers.contentLength = rest.length;
        request.response.add(rest);
      } else {
        request.response.statusCode = HttpStatus.ok;
        request.response.headers.contentLength = fullBytes.length;
        request.response.add(fullBytes);
      }
      await request.response.close();
    });

    final tempDir = await Directory.systemTemp.createTemp('upd-resume-test-');
    addTearDown(() async {
      if (await tempDir.exists()) await tempDir.delete(recursive: true);
    });
    final partialFile = File('${tempDir.path}/english-learn-setup-2.2.0.exe.part');
    await partialFile.writeAsBytes(prefix);

    final resumeService = UpdateService(
      manifestUrl: 'http://127.0.0.1:${rangeServer.port}/manifest',
      allowInsecureLocalhost: true,
    );
    addTearDown(resumeService.dispose);
    final info = UpdateInfo(
      version: Version.parse('2.2.0'),
      notes: 'resume',
      downloadUrl: Uri.parse('http://127.0.0.1:${rangeServer.port}/setup.exe'),
      sha256: digest,
    );

    final events = <(int, int?)>[];
    final file = await resumeService.downloadInstaller(
      info,
      downloadDir: tempDir,
      onProgress: (received, total) => events.add((received, total)),
    );

    expect(rangeHeaders, ['bytes=${prefix.length}-']);
    expect(await file.readAsBytes(), fullBytes);
    expect(events.last, (fullBytes.length, fullBytes.length));
  });

  test('downloadInstaller falls back to full overwrite when server returns 200 for Range', () async {
    final fullBytes = utf8.encode('fresh-full-installer-payload');
    final digest = sha256.convert(fullBytes).toString();
    final rangeHeaders = <String?>[];

    final fullServer = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => fullServer.close(force: true));
    fullServer.listen((request) async {
      rangeHeaders.add(request.headers.value(HttpHeaders.rangeHeader));
      request.response.statusCode = HttpStatus.ok;
      request.response.headers.contentLength = fullBytes.length;
      request.response.add(fullBytes);
      await request.response.close();
    });

    final tempDir = await Directory.systemTemp.createTemp('upd-fallback-test-');
    addTearDown(() async {
      if (await tempDir.exists()) await tempDir.delete(recursive: true);
    });
    final partialFile = File('${tempDir.path}/english-learn-setup-2.3.0.exe.part');
    await partialFile.writeAsBytes(utf8.encode('stale-prefix'));

    final fallbackService = UpdateService(
      manifestUrl: 'http://127.0.0.1:${fullServer.port}/manifest',
      allowInsecureLocalhost: true,
    );
    addTearDown(fallbackService.dispose);
    final info = UpdateInfo(
      version: Version.parse('2.3.0'),
      notes: 'fallback',
      downloadUrl: Uri.parse('http://127.0.0.1:${fullServer.port}/setup.exe'),
      sha256: digest,
    );

    final file = await fallbackService.downloadInstaller(
      info,
      downloadDir: tempDir,
    );

    expect(rangeHeaders, ['bytes=12-']);
    expect(await file.readAsBytes(), fullBytes);
  });

  test('downloadInstaller rejects malformed or sub-range Content-Range and falls back to full download', () async {
    final fullBytes = utf8.encode('0123456789ABCDEF-full-payload-after-bad-206');
    final prefix = fullBytes.sublist(0, 12);
    final digest = sha256.convert(fullBytes).toString();
    final requests = <String?>[];

    final badRangeServer = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => badRangeServer.close(force: true));
    badRangeServer.listen((request) async {
      final rangeHeader = request.headers.value(HttpHeaders.rangeHeader);
      requests.add(rangeHeader);
      if (rangeHeader != null) {
        // First request returns an invalid/inverted Content-Range.
        request.response.statusCode = HttpStatus.partialContent;
        request.response.headers.set(
          HttpHeaders.contentRangeHeader,
          'bytes ${prefix.length}-5/${fullBytes.length}',
        );
        request.response.headers.contentLength = 4;
        request.response.add(utf8.encode('junk'));
      } else {
        request.response.statusCode = HttpStatus.ok;
        request.response.headers.contentLength = fullBytes.length;
        request.response.add(fullBytes);
      }
      await request.response.close();
    });

    final tempDir = await Directory.systemTemp.createTemp('upd-badrange-test-');
    addTearDown(() async {
      if (await tempDir.exists()) await tempDir.delete(recursive: true);
    });
    await File('${tempDir.path}/english-learn-setup-2.4.0.exe.part')
        .writeAsBytes(prefix);

    final svc = UpdateService(
      manifestUrl: 'http://127.0.0.1:${badRangeServer.port}/manifest',
      allowInsecureLocalhost: true,
    );
    addTearDown(svc.dispose);
    final info = UpdateInfo(
      version: Version.parse('2.4.0'),
      notes: 'bad-range',
      downloadUrl: Uri.parse('http://127.0.0.1:${badRangeServer.port}/setup.exe'),
      sha256: digest,
    );

    final file = await svc.downloadInstaller(info, downloadDir: tempDir);
    expect(requests, ['bytes=${prefix.length}-', null]);
    expect(await file.readAsBytes(), fullBytes);
  });

  test('downloadInstaller rejects concurrent downloads into the same directory', () async {
    final fullBytes = utf8.encode('concurrent-installer-payload');
    final digest = sha256.convert(fullBytes).toString();
    final firstStarted = Completer<void>();
    final allowFinish = Completer<void>();

    final slowServer = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => slowServer.close(force: true));
    slowServer.listen((request) async {
      request.response.statusCode = HttpStatus.ok;
      request.response.headers.contentLength = fullBytes.length;
      request.response.add(fullBytes.sublist(0, 8));
      await request.response.flush();
      if (!firstStarted.isCompleted) firstStarted.complete();
      await allowFinish.future;
      request.response.add(fullBytes.sublist(8));
      await request.response.close();
    });

    final tempDir = await Directory.systemTemp.createTemp('upd-concurrent-test-');
    addTearDown(() async {
      if (await tempDir.exists()) await tempDir.delete(recursive: true);
    });

    final svc = UpdateService(
      manifestUrl: 'http://127.0.0.1:${slowServer.port}/manifest',
      allowInsecureLocalhost: true,
    );
    addTearDown(svc.dispose);
    final info = UpdateInfo(
      version: Version.parse('2.5.0'),
      notes: 'concurrent',
      downloadUrl: Uri.parse('http://127.0.0.1:${slowServer.port}/setup.exe'),
      sha256: digest,
    );

    final firstFuture = svc.downloadInstaller(info, downloadDir: tempDir);
    await firstStarted.future;

    await expectLater(
      svc.downloadInstaller(info, downloadDir: tempDir),
      throwsA(
        isA<UpdateServiceException>().having(
          (e) => e.message,
          'message',
          contains('正在下载'),
        ),
      ),
    );

    allowFinish.complete();
    final file = await firstFuture;
    expect(await file.readAsBytes(), fullBytes);
  });

  test('downloadInstaller does not hang draining stalled 416 response body', () async {
    final fullBytes = utf8.encode('0123456789-after-stalled-416');
    final digest = sha256.convert(fullBytes).toString();
    var attempts = 0;

    final stalled416Server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => stalled416Server.close(force: true));
    stalled416Server.listen((request) async {
      attempts++;
      if (attempts == 1) {
        request.response.statusCode = HttpStatus.requestedRangeNotSatisfiable;
        request.response.headers.contentLength = 1024;
        request.response.add(utf8.encode('partial-error-body'));
        await request.response.flush();
        // Intentionally leave response open without closing to simulate a stall.
        return;
      }
      request.response.statusCode = HttpStatus.ok;
      request.response.headers.contentLength = fullBytes.length;
      request.response.add(fullBytes);
      await request.response.close();
    });

    final tempDir = await Directory.systemTemp.createTemp('upd-stalled416-test-');
    addTearDown(() async {
      if (await tempDir.exists()) await tempDir.delete(recursive: true);
    });
    await File('${tempDir.path}/english-learn-setup-2.6.0.exe.part')
        .writeAsBytes(utf8.encode('stale'));

    final svc = UpdateService(
      manifestUrl: 'http://127.0.0.1:${stalled416Server.port}/manifest',
      allowInsecureLocalhost: true,
      chunkTimeout: const Duration(seconds: 2),
    );
    addTearDown(svc.dispose);
    final info = UpdateInfo(
      version: Version.parse('2.6.0'),
      notes: 'stalled-416',
      downloadUrl: Uri.parse('http://127.0.0.1:${stalled416Server.port}/setup.exe'),
      sha256: digest,
    );

    final file = await svc
        .downloadInstaller(info, downloadDir: tempDir)
        .timeout(const Duration(seconds: 3));
    expect(attempts, 2);
    expect(await file.readAsBytes(), fullBytes);
  });

  test('downloadInstaller sends Accept-Encoding identity on Range resume requests', () async {
    final fullBytes = utf8.encode('0123456789ABCDEF-identity-encoding');
    final prefix = fullBytes.sublist(0, 10);
    final digest = sha256.convert(fullBytes).toString();
    String? seenAcceptEncoding;

    final rangeServer = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => rangeServer.close(force: true));
    rangeServer.listen((request) async {
      seenAcceptEncoding = request.headers.value(HttpHeaders.acceptEncodingHeader);
      request.response.statusCode = HttpStatus.partialContent;
      request.response.headers.set(
        HttpHeaders.contentRangeHeader,
        'bytes ${prefix.length}-${fullBytes.length - 1}/${fullBytes.length}',
      );
      final rest = fullBytes.sublist(prefix.length);
      request.response.headers.contentLength = rest.length;
      request.response.add(rest);
      await request.response.close();
    });

    final tempDir = await Directory.systemTemp.createTemp('upd-enc-test-');
    addTearDown(() async {
      if (await tempDir.exists()) await tempDir.delete(recursive: true);
    });
    await File('${tempDir.path}/english-learn-setup-2.7.0.exe.part')
        .writeAsBytes(prefix);

    final svc = UpdateService(
      manifestUrl: 'http://127.0.0.1:${rangeServer.port}/manifest',
      allowInsecureLocalhost: true,
    );
    addTearDown(svc.dispose);
    final info = UpdateInfo(
      version: Version.parse('2.7.0'),
      notes: 'encoding',
      downloadUrl: Uri.parse('http://127.0.0.1:${rangeServer.port}/setup.exe'),
      sha256: digest,
    );

    final file = await svc.downloadInstaller(info, downloadDir: tempDir);
    expect(seenAcceptEncoding, 'identity');
    expect(await file.readAsBytes(), fullBytes);
  });

  test('downloadInstaller finalizes existing .part on 416 when sha256 already matches', () async {
    final fullBytes = utf8.encode('already-complete-installer-payload');
    final digest = sha256.convert(fullBytes).toString();
    var requests = 0;

    final server416 = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server416.close(force: true));
    server416.listen((request) async {
      requests++;
      request.response.statusCode = HttpStatus.requestedRangeNotSatisfiable;
      request.response.headers.contentLength = 0;
      await request.response.close();
    });

    final tempDir = await Directory.systemTemp.createTemp('upd-complete416-test-');
    addTearDown(() async {
      if (await tempDir.exists()) await tempDir.delete(recursive: true);
    });
    await File('${tempDir.path}/english-learn-setup-2.8.0.exe.part')
        .writeAsBytes(fullBytes);

    final svc = UpdateService(
      manifestUrl: 'http://127.0.0.1:${server416.port}/manifest',
      allowInsecureLocalhost: true,
    );
    addTearDown(svc.dispose);
    final info = UpdateInfo(
      version: Version.parse('2.8.0'),
      notes: 'complete-416',
      downloadUrl: Uri.parse('http://127.0.0.1:${server416.port}/setup.exe'),
      sha256: digest,
    );

    final file = await svc.downloadInstaller(info, downloadDir: tempDir);
    expect(requests, 1);
    expect(await file.readAsBytes(), fullBytes);
  });

  test('downloadInstaller deletes corrupt .part file on checksum mismatch', () async {
    final payload = utf8.encode('corrupt-bytes');
    final corruptServer = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => corruptServer.close(force: true));
    corruptServer.listen((request) async {
      request.response.statusCode = HttpStatus.ok;
      request.response.headers.contentLength = payload.length;
      request.response.add(payload);
      await request.response.close();
    });

    final tempDir = await Directory.systemTemp.createTemp('upd-corrupt-test-');
    addTearDown(() async {
      if (await tempDir.exists()) await tempDir.delete(recursive: true);
    });

    final svc = UpdateService(
      manifestUrl: 'http://127.0.0.1:${corruptServer.port}/manifest',
      allowInsecureLocalhost: true,
    );
    addTearDown(svc.dispose);
    final info = UpdateInfo(
      version: Version.parse('2.9.0'),
      notes: 'corrupt',
      downloadUrl: Uri.parse('http://127.0.0.1:${corruptServer.port}/setup.exe'),
      sha256: '0' * 64,
    );

    await expectLater(
      svc.downloadInstaller(info, downloadDir: tempDir),
      throwsA(isA<UpdateServiceException>()),
    );
    expect(
      await File('${tempDir.path}/english-learn-setup-2.9.0.exe.part').exists(),
      isFalse,
    );
  });

  test('cleanupStaleTempDirs preserves excludeDir even when older than maxAge', () async {
    final root = await Directory.systemTemp.createTemp('upd-cleanup-exclude-');
    addTearDown(() async {
      if (await root.exists()) await root.delete(recursive: true);
    });
    final keepDir = Directory('${root.path}/english-learn-update-keep')
      ..createSync();
    final staleDir = Directory('${root.path}/english-learn-update-stale')
      ..createSync();

    final removed = await UpdateService.cleanupStaleTempDirs(
      rootDir: root,
      maxAge: const Duration(milliseconds: -1),
      excludeDir: keepDir,
    );

    expect(removed, 1);
    expect(await keepDir.exists(), isTrue);
    expect(await staleDir.exists(), isFalse);
  });
}
