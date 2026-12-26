import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:bilisub_studio/models.dart';
import 'package:bilisub_studio/services/cloud_sync_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  test('deriveCloudEpisodeId generates deterministic ASCII ID for Unicode titles', () {
    final id1 = deriveCloudEpisodeId('播客系列 #1', '第一集：五秒规则 / Test');
    final id2 = deriveCloudEpisodeId('播客系列 #1', '第一集：五秒规则 / Test');
    final id3 = deriveCloudEpisodeId('播客系列 #1', '第二集');

    expect(id1, id2);
    expect(id1, isNot(id3));
    expect(RegExp(r'^ep-[0-9a-f]{12}$').hasMatch(id1), isTrue);
  });

  test('CloudSyncService handles register/login, syncReading/syncListening, backup, and episodes', () async {
    const validToken = 'session-tok-1';
    Uint8List? storedZip;
    String? pushedEpisodeId;
    final deletedIds = <String>[];

    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));

    server.listen((HttpRequest req) async {
      req.response.headers.contentType = ContentType.json;
      if (req.method == 'POST' &&
          (req.uri.path == '/api/auth/register' || req.uri.path == '/api/auth/login')) {
        final body = jsonDecode(await utf8.decoder.bind(req).join()) as Map<String, dynamic>;
        req.response.statusCode = req.uri.path.endsWith('register') ? 201 : 200;
        req.response.write(jsonEncode({
          'user': {
            'id': 'u-1',
            'username': body['username'],
            'displayName': body['displayName'] ?? body['username'],
            'role': 'user',
            'storageQuotaBytes': 314572800,
          },
          'accessToken': validToken,
          'expiresAt': '2027-01-24T00:00:00Z',
        }));
        await req.response.close();
        return;
      }

      final auth = req.headers.value(HttpHeaders.authorizationHeader);
      if (auth != 'Bearer $validToken') {
        req.response.statusCode = HttpStatus.unauthorized;
        req.response.write(jsonEncode({'detail': '未授权'}));
        await req.response.close();
        return;
      }

      if (req.method == 'POST' && req.uri.path == '/api/sync/reading') {
        req.response.write(jsonEncode({
          'articles': [],
          'progress': [],
          'annotations': [],
          'savedWords': [],
          'aiCache': [],
          'serverTime': '2026-12-24T06:00:00Z',
        }));
        await req.response.close();
        return;
      }

      if (req.method == 'POST' && req.uri.path == '/api/sync/listening') {
        req.response.write(jsonEncode({
          'progress': [],
          'serverTime': '2026-12-24T06:00:00Z',
        }));
        await req.response.close();
        return;
      }

      if (req.method == 'GET' && req.uri.path == '/api/status') {
        req.response.write(
          jsonEncode({
            'status': 'ok',
            'backup': storedZip == null
                ? null
                : {
                    'uploadedAt': '2026-12-24T04:00:00Z',
                    'exportedAt': '2026-12-24T03:59:00Z',
                    'sha256': 'deadbeef',
                    'sizeBytes': storedZip!.length,
                  },
            'episodeCount': pushedEpisodeId == null ? 1 : 2,
            'storageUsageBytes': 12345,
            'storageQuotaBytes': 314572800,
          }),
        );
        await req.response.close();
        return;
      }

      if (req.method == 'POST' && req.uri.path == '/api/backup') {
        final chunks = BytesBuilder();
        await for (final chunk in req) {
          chunks.add(chunk);
        }
        storedZip = chunks.takeBytes();
        req.response.write(
          jsonEncode({
            'uploadedAt': '2026-12-24T04:00:00Z',
            'exportedAt': '2026-12-24T03:59:00Z',
            'sha256': 'deadbeef',
            'sizeBytes': storedZip!.length,
          }),
        );
        await req.response.close();
        return;
      }

      if (req.method == 'GET' && req.uri.path == '/api/backup/latest') {
        req.response.headers.contentType = ContentType('application', 'zip');
        req.response.add(storedZip!);
        await req.response.close();
        return;
      }

      if (req.method == 'POST' && req.uri.path.startsWith('/api/episodes/')) {
        pushedEpisodeId = req.uri.pathSegments.last;
        await req.drain<void>();
        req.response.write(
          jsonEncode({
            'id': pushedEpisodeId,
            'series': 'Culips',
            'title': 'Episode 259',
            'duration': 10.0,
            'sentenceCount': 1,
            'audioSizeBytes': 16,
            'pushedAt': '2026-12-24T04:05:00Z',
          }),
        );
        await req.response.close();
        return;
      }

      if (req.method == 'DELETE' && req.uri.path.startsWith('/api/episodes/')) {
        deletedIds.add(req.uri.pathSegments.last);
        req.response.write(jsonEncode({'deleted': true}));
        await req.response.close();
        return;
      }

      req.response.statusCode = HttpStatus.notFound;
      await req.response.close();
    });

    final baseUrl = 'http://127.0.0.1:${server.port}';
    final service = CloudSyncService();

    final auth = await service.login(
      serverUrl: baseUrl,
      username: 'alice',
      password: 'password123',
    );
    expect(auth.accessToken, validToken);
    expect(auth.username, 'alice');

    final rSync = await service.syncReading(
      serverUrl: baseUrl,
      token: validToken,
      payload: const {'since': null},
    );
    expect(rSync['serverTime'], '2026-12-24T06:00:00Z');

    final lSync = await service.syncListening(
      serverUrl: baseUrl,
      token: validToken,
      payload: const {'since': null},
    );
    expect(lSync['serverTime'], '2026-12-24T06:00:00Z');

    final sampleZip = Uint8List.fromList([80, 75, 3, 4, 1, 2, 3, 4]);
    final meta = await service.uploadBackup(
      serverUrl: baseUrl,
      token: validToken,
      zipBytes: sampleZip,
    );
    expect(meta.sha256, 'deadbeef');
    expect(
      await service.downloadLatestBackup(serverUrl: baseUrl, token: validToken),
      sampleZip,
    );

    final temp = await Directory.systemTemp.createTemp('el-ep-push-');
    addTearDown(() => temp.delete(recursive: true));
    final audioFile = File(p.join(temp.path, 'audio.m4a'));
    await audioFile.writeAsBytes(Uint8List.fromList(List.filled(16, 42)));

    final episode = Episode(
      dirPath: temp.path,
      series: 'Culips',
      folder: 'Episode 259',
      sentencesPath: p.join(temp.path, 'sentences.json'),
      translatedPath: p.join(temp.path, 'translated.json'),
      audioPath: audioFile.path,
      updatedAt: DateTime.utc(2026, 12, 24),
    );
    final pushed = await service.pushEpisode(
      serverUrl: baseUrl,
      token: validToken,
      episode: episode,
      sentences: const [
        Sentence(index: 1, start: 0.0, end: 3.0, text: 'Hello.', zh: '你好。'),
      ],
    );
    expect(pushed.id, deriveCloudEpisodeId('Culips', 'Episode 259'));

    await service.deleteEpisode(
      serverUrl: baseUrl,
      token: validToken,
      episodeId: pushed.id,
    );
    expect(deletedIds, [pushed.id]);
  });

  test('CloudSyncService refuses HTTP redirects instead of forwarding Bearer token', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen((HttpRequest req) async {
      req.response.statusCode = HttpStatus.temporaryRedirect;
      req.response.headers.set(
        HttpHeaders.locationHeader,
        'https://evil.example.com/steal',
      );
      await req.response.close();
    });

    final service = CloudSyncService();
    await expectLater(
      service.fetchMe(
        serverUrl: 'http://127.0.0.1:${server.port}',
        token: 'secret-tok',
      ),
      throwsA(
        isA<CloudSyncException>()
            .having((e) => e.statusCode, 'statusCode', 307)
            .having((e) => e.message, 'message', contains('重定向')),
      ),
    );
  });
}
