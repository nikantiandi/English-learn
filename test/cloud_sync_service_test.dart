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

  test('CloudSyncService handles status, backup roundtrip, episode push/delete, and 401', () async {
    const validToken = 'unit-test-token';
    Uint8List? storedZip;
    String? pushedEpisodeId;
    int pushedBodyLength = 0;
    final deletedIds = <String>[];

    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));

    server.listen((HttpRequest req) async {
      final auth = req.headers.value(HttpHeaders.authorizationHeader);
      if (auth != 'Bearer $validToken') {
        req.response.statusCode = HttpStatus.unauthorized;
        req.response.headers.contentType = ContentType.json;
        req.response.write(jsonEncode({'detail': '未授权'}));
        await req.response.close();
        return;
      }

      if (req.method == 'GET' && req.uri.path == '/api/status') {
        req.response.headers.contentType = ContentType.json;
        req.response.write(
          jsonEncode({
            'status': 'ok',
            'backup': storedZip == null
                ? null
                : {
                    'uploadedAt': '2026-12-23T14:00:00Z',
                    'exportedAt': '2026-12-23T13:59:00Z',
                    'sha256': 'deadbeef',
                    'sizeBytes': storedZip!.length,
                  },
            'episodeCount': pushedEpisodeId == null ? 0 : 1,
            'storageUsageBytes': 12345,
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
        req.response.headers.contentType = ContentType.json;
        req.response.write(
          jsonEncode({
            'uploadedAt': '2026-12-23T14:00:00Z',
            'exportedAt': '2026-12-23T13:59:00Z',
            'sha256': 'deadbeef',
            'sizeBytes': storedZip!.length,
          }),
        );
        await req.response.close();
        return;
      }

      if (req.method == 'GET' && req.uri.path == '/api/backup/latest') {
        if (storedZip == null) {
          req.response.statusCode = HttpStatus.notFound;
          await req.response.close();
          return;
        }
        req.response.headers.contentType = ContentType('application', 'zip');
        req.response.add(storedZip!);
        await req.response.close();
        return;
      }

      if (req.method == 'POST' && req.uri.path.startsWith('/api/episodes/')) {
        pushedEpisodeId = req.uri.pathSegments.last;
        final chunks = BytesBuilder();
        await for (final chunk in req) {
          chunks.add(chunk);
        }
        final rawBody = chunks.takeBytes();
        pushedBodyLength = rawBody.length;
        final bodyText = latin1.decode(rawBody);
        expect(bodyText, contains('name="meta"'));
        expect(bodyText, contains('name="sentences"'));
        expect(bodyText, contains('name="audio"; filename="audio.m4a"'));

        req.response.headers.contentType = ContentType.json;
        req.response.write(
          jsonEncode({
            'id': pushedEpisodeId,
            'series': 'Culips',
            'title': 'Episode 259',
            'duration': 10.0,
            'sentenceCount': 1,
            'audioSizeBytes': 16,
            'pushedAt': '2026-12-23T14:05:00Z',
          }),
        );
        await req.response.close();
        return;
      }

      if (req.method == 'DELETE' && req.uri.path.startsWith('/api/episodes/')) {
        deletedIds.add(req.uri.pathSegments.last);
        req.response.headers.contentType = ContentType.json;
        req.response.write(jsonEncode({'deleted': true}));
        await req.response.close();
        return;
      }

      req.response.statusCode = HttpStatus.notFound;
      await req.response.close();
    });

    final baseUrl = 'http://127.0.0.1:${server.port}';
    final service = CloudSyncService();

    // Wrong token raises CloudSyncException
    await expectLater(
      service.testConnection(serverUrl: baseUrl, token: 'wrong-token'),
      throwsA(isA<CloudSyncException>()),
    );

    // Valid testConnection
    final initialStatus = await service.testConnection(
      serverUrl: baseUrl,
      token: validToken,
    );
    expect(initialStatus.backup, isNull);
    expect(initialStatus.episodeCount, 0);

    // Upload & download backup bytes
    final sampleZip = Uint8List.fromList([80, 75, 3, 4, 1, 2, 3, 4]);
    final meta = await service.uploadBackup(
      serverUrl: baseUrl,
      token: validToken,
      zipBytes: sampleZip,
    );
    expect(meta.sha256, 'deadbeef');
    expect(meta.sizeBytes, sampleZip.length);

    final downloaded = await service.downloadLatestBackup(
      serverUrl: baseUrl,
      token: validToken,
    );
    expect(downloaded, sampleZip);

    // Push & delete episode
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
      updatedAt: DateTime.utc(2026, 12, 23),
    );
    final pushed = await service.pushEpisode(
      serverUrl: baseUrl,
      token: validToken,
      episode: episode,
      sentences: const [
        Sentence(index: 1, start: 0.0, end: 3.0, text: 'Hello.', zh: '你好。'),
      ],
      starredIndices: const {0},
    );
    expect(pushed.id, deriveCloudEpisodeId('Culips', 'Episode 259'));
    expect(pushedBodyLength, greaterThan(50));

    await service.deleteEpisode(
      serverUrl: baseUrl,
      token: validToken,
      episodeId: pushed.id,
    );
    expect(deletedIds, [pushed.id]);
  });
}
