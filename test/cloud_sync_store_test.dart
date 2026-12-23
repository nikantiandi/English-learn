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
  });

  test('CloudSyncStore keeps token exclusively in SecretStore', () async {
    final temp = await Directory.systemTemp.createTemp('el-cloud-store-');
    addTearDown(() => temp.delete(recursive: true));

    final secrets = _MemorySecretStore();
    final store = CloudSyncStore(baseDir: temp.path, secretStore: secrets);

    final initial = await store.load();
    expect(initial.isConfigured, isFalse);
    expect(initial.hasToken, isFalse);

    final saved = await store.save(
      serverUrl: 'http://47.93.63.138:8765/',
      token: 'super-secret-cloud-token',
    );
    expect(saved.serverUrl, 'http://47.93.63.138:8765');
    expect(saved.hasToken, isTrue);
    expect(saved.isConfigured, isTrue);
    expect(await store.readToken(), 'super-secret-cloud-token');

    // Verify plaintext file never contains the secret token.
    final rawJson = await File(p.join(temp.path, 'cloud_sync.json')).readAsString();
    expect(rawJson, contains('http://47.93.63.138:8765'));
    expect(rawJson, isNot(contains('super-secret-cloud-token')));

    // Recording backup metadata preserves URL and token.
    final syncedAt = DateTime.utc(2026, 12, 23, 14, 30);
    final updated = await store.recordBackupSuccess(
      syncedAt: syncedAt,
      sha256: 'abc123',
      sizeBytes: 4096,
    );
    expect(updated.lastBackupAt, syncedAt);
    expect(updated.lastBackupSha256, 'abc123');
    expect(updated.lastBackupSizeBytes, 4096);
    expect(await store.readToken(), 'super-secret-cloud-token');

    // Clearing token removes it from SecretStore.
    final cleared = await store.save(
      serverUrl: 'http://47.93.63.138:8765',
      clearToken: true,
    );
    expect(cleared.hasToken, isFalse);
    expect(await store.readToken(), isNull);
  });
}
