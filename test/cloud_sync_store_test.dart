import 'dart:io';

import 'package:bilisub_studio/services/cloud_sync_store.dart';
import 'package:bilisub_studio/services/secret_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

class _MemorySecretStore implements SecretStore {
  final Map<String, String> _values = <String, String>{};

  @override
  Future<bool> containsKey(String key) async => _values.containsKey(key);

  @override
  Future<void> delete(String key) async => _values.remove(key);

  @override
  Future<String?> read(String key) async => _values[key];

  @override
  Future<void> write(String key, String value) async => _values[key] = value;
}

void main() {
  test('normalizeCloudServerUrl validates scheme and strips trailing slash', () {
    expect(
      normalizeCloudServerUrl('http://47.93.63.138:8765/'),
      'http://47.93.63.138:8765',
    );
    expect(
      normalizeCloudServerUrl('  https://learn.example.com/// '),
      'https://learn.example.com',
    );
    expect(() => normalizeCloudServerUrl(''), throwsFormatException);
    expect(() => normalizeCloudServerUrl('ftp://1.2.3.4:8765'), throwsFormatException);
    expect(() => normalizeCloudServerUrl('not-a-url'), throwsFormatException);
    expect(isInsecureRemoteCloudUrl('http://47.93.63.138:8765'), isTrue);
    expect(isInsecureRemoteCloudUrl('https://sync.example.com'), isFalse);
    expect(isInsecureRemoteCloudUrl('http://127.0.0.1:8765'), isFalse);
    expect(isInsecureRemoteCloudUrl('http://localhost:8765'), isFalse);
  });

  test('CloudSyncStore keeps session token exclusively in SecretStore and tracks boundUserId', () async {
    final temp = await Directory.systemTemp.createTemp('el-cloud-store-');
    addTearDown(() => temp.delete(recursive: true));

    final secrets = _MemorySecretStore();
    final store = CloudSyncStore(baseDir: temp.path, secretStore: secrets);

    final initial = await store.load();
    expect(initial.isConfigured, isFalse);
    expect(initial.hasToken, isFalse);

    final saved = await store.saveAccountSession(
      serverUrl: 'http://47.93.63.138:8765/',
      accessToken: 'super-secret-session-token',
      userId: 'user-1',
      username: 'alice',
      displayName: 'Alice',
    );
    expect(saved.serverUrl, 'http://47.93.63.138:8765');
    expect(saved.hasToken, isTrue);
    expect(saved.isConfigured, isTrue);
    expect(saved.userId, 'user-1');
    expect(saved.username, 'alice');
    expect(await store.readToken(), 'super-secret-session-token');

    // Verify plaintext JSON never contains the secret token.
    final rawJson = await File(p.join(temp.path, 'cloud_sync.json')).readAsString();
    expect(rawJson, contains('http://47.93.63.138:8765'));
    expect(rawJson, contains('alice'));
    expect(rawJson, isNot(contains('super-secret-session-token')));

    // Recording sync binds local data to user-1.
    final syncTime = DateTime.utc(2026, 12, 24, 5, 0);
    final synced = await store.recordSyncSuccess(
      boundUserId: 'user-1',
      syncedAt: syncTime,
    );
    expect(synced.boundUserId, 'user-1');
    expect(synced.lastReadingSyncAt, syncTime);

    // Clearing session keeps serverUrl and boundUserId but removes accessToken & active user.
    final loggedOut = await store.clearAccountSession();
    expect(loggedOut.hasToken, isFalse);
    expect(loggedOut.userId, isNull);
    expect(loggedOut.boundUserId, 'user-1');
    expect(loggedOut.serverUrl, 'http://47.93.63.138:8765');
    expect(await store.readToken(), isNull);
  });
}
