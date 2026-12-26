import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../models/models.dart';
import 'mobile_cloud_client.dart';

class MobileAuthStore {
  MobileAuthStore({FlutterSecureStorage? storage})
      : _storage = storage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(encryptedSharedPreferences: true),
            );

  final FlutterSecureStorage _storage;

  static const _kServerUrl = 'el_mobile_server_url';
  static const _kAccessToken = 'el_mobile_access_token';
  static const _kExpiresAt = 'el_mobile_expires_at';
  static const _kUserJson = 'el_mobile_user_json';

  Future<String> loadServerUrl() async {
    try {
      final saved = await _storage.read(key: _kServerUrl);
      if (saved != null && saved.trim().isNotEmpty) {
        return normalizeServerUrl(saved);
      }
    } catch (_) {}
    return defaultCloudServerUrl;
  }

  Future<void> saveServerUrl(String url) async {
    await _storage.write(key: _kServerUrl, value: normalizeServerUrl(url));
  }

  Future<AuthSession?> loadSession() async {
    try {
      final serverUrl = await loadServerUrl();
      final token = await _storage.read(key: _kAccessToken);
      final userRaw = await _storage.read(key: _kUserJson);
      final expiresAt = await _storage.read(key: _kExpiresAt) ?? '';
      if (token == null || token.trim().isEmpty || userRaw == null) {
        return null;
      }
      if (expiresAt.trim().isNotEmpty) {
        final expDt = DateTime.tryParse(expiresAt.trim())?.toUtc();
        if (expDt != null && !expDt.isAfter(DateTime.now().toUtc())) {
          await clearSession();
          return null;
        }
      }
      final decoded = jsonDecode(userRaw);
      if (decoded is! Map) return null;
      final user = MobileUser.fromJson(Map<String, dynamic>.from(decoded));
      if (user.id.isEmpty) return null;
      return AuthSession(
        serverUrl: serverUrl,
        accessToken: token,
        expiresAt: expiresAt,
        user: user,
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> saveSession(AuthSession session) async {
    await _storage.write(
      key: _kServerUrl,
      value: normalizeServerUrl(session.serverUrl),
    );
    await _storage.write(key: _kAccessToken, value: session.accessToken);
    await _storage.write(key: _kExpiresAt, value: session.expiresAt);
    await _storage.write(key: _kUserJson, value: jsonEncode(session.user.toJson()));
  }

  Future<void> clearSession() async {
    await _storage.delete(key: _kAccessToken);
    await _storage.delete(key: _kExpiresAt);
    await _storage.delete(key: _kUserJson);
  }
}
