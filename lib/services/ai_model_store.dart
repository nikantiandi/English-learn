import '../models.dart';
import 'config_repository.dart';
import 'secret_store.dart';

/// 模型设置的可注入接口，便于界面测试时不碰真实配置。
abstract class AiModelStore {
  Future<AiModelSettings> load();

  Future<AiModelSettings> setWhisperModel(String model);

  Future<AiModelSettings> setActiveProvider(String id);

  Future<AiModelSettings> saveProvider(AiProviderDraft draft);

  Future<AiModelSettings> deleteProvider(String id);

  /// 只更新某个服务的 API Key，不改动名称、地址与模型。
  Future<AiModelSettings> saveProviderApiKey(String id, String apiKey);

  /// 清除某个服务已保存的 API Key。
  Future<AiModelSettings> clearProviderApiKey(String id);

  /// 读取已保存的 API Key，仅用于连接测试与模型列表拉取，不回显到界面。
  Future<String?> loadProviderApiKey(String id);
}

class AiModelStoreException implements Exception {
  AiModelStoreException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// 维护 AI 模型配置；密钥只写入 Windows 安全存储，不进入 config.json。
class BiliSubAiModelStore implements AiModelStore {
  BiliSubAiModelStore({
    String? configPath,
    ConfigRepository? repository,
    SecretStore? secretStore,
  }) : _repository =
           repository ??
           ConfigRepository(
             configPath ?? (throw ArgumentError('configPath is required')),
           ),
       _secrets = secretStore ?? FlutterSecureSecretStore();

  final ConfigRepository _repository;
  final SecretStore _secrets;

  @override
  Future<AiModelSettings> load() async {
    final raw = await _loadMigratedRaw();
    final state = _readState(raw);
    await _hydrateHasKeys(state);
    return _view(state);
  }

  @override
  Future<AiModelSettings> setWhisperModel(String model) async {
    final value = model.trim();
    if (value.isEmpty) throw AiModelStoreException('转写模型不能为空。');
    final state = await _repository.update((raw) async {
      await _ensureLegacySecretsMigrated(raw);
      final next = _readState(raw);
      next.whisperModel = value;
      await _hydrateHasKeys(next);
      _persist(raw, next);
      return next;
    });
    return _view(state);
  }

  @override
  Future<AiModelSettings> setActiveProvider(String id) async {
    final state = await _repository.update((raw) async {
      await _ensureLegacySecretsMigrated(raw);
      final next = _readState(raw);
      if (!next.providers.any((provider) => provider.id == id)) {
        throw AiModelStoreException('找不到这个翻译服务。');
      }
      next.activeId = id;
      await _hydrateHasKeys(next);
      _persist(raw, next);
      return next;
    });
    return _view(state);
  }

  @override
  Future<AiModelSettings> saveProvider(AiProviderDraft draft) async {
    final name = draft.name.trim();
    final baseUrl = draft.baseUrl.trim();
    final model = draft.model.trim();
    if (name.isEmpty) throw AiModelStoreException('请填写服务名称。');
    _validateBaseUrl(baseUrl);
    if (model.isEmpty) throw AiModelStoreException('请填写模型名。');

    String? writtenSecretId;
    String? previousSecret;
    try {
      final state = await _repository.update((raw) async {
        await _ensureLegacySecretsMigrated(raw);
        final next = _readState(raw);
        final key = draft.apiKey?.trim() ?? '';
        final existingIndex = draft.id == null
            ? -1
            : next.providers.indexWhere((provider) => provider.id == draft.id);

        if (existingIndex >= 0) {
          final old = next.providers[existingIndex];
          final hasKey = key.isEmpty ? old.hasKey : true;
          if (key.isNotEmpty) {
            final secretKey = aiProviderSecretKey(old.id);
            previousSecret = await _secrets.read(secretKey);
            await _secrets.write(secretKey, key);
            writtenSecretId = old.id;
          }
          next.providers[existingIndex] = old.copyWith(
            name: name,
            baseUrl: baseUrl,
            model: model,
            hasKey: hasKey,
          );
        } else {
          final id = (draft.id?.trim().isNotEmpty ?? false)
              ? draft.id!.trim()
              : _newProviderId();
          if (key.isNotEmpty) {
            final secretKey = aiProviderSecretKey(id);
            previousSecret = await _secrets.read(secretKey);
            await _secrets.write(secretKey, key);
            writtenSecretId = id;
          }
          next.providers.add(
            _StoredProvider(
              id: id,
              name: name,
              baseUrl: baseUrl,
              model: model,
              hasKey: key.isNotEmpty,
            ),
          );
          if (next.activeId == null ||
              !next.providers.any((provider) => provider.id == next.activeId)) {
            next.activeId = id;
          }
        }

        await _hydrateHasKeys(next);
        _persist(raw, next);
        return next;
      });
      return _view(state);
    } catch (_) {
      if (writtenSecretId != null) {
        final secretKey = aiProviderSecretKey(writtenSecretId!);
        try {
          if (previousSecret != null) {
            await _secrets.write(secretKey, previousSecret!);
          } else {
            await _secrets.delete(secretKey);
          }
        } catch (_) {
          // 回滚失败时不掩盖原始配置写入错误。
        }
      }
      rethrow;
    }
  }

  @override
  Future<AiModelSettings> deleteProvider(String id) async {
    final state = await _repository.update((raw) async {
      await _ensureLegacySecretsMigrated(raw);
      final next = _readState(raw);
      final index = next.providers.indexWhere((provider) => provider.id == id);
      if (index < 0) throw AiModelStoreException('找不到这个翻译服务。');
      if (next.providers.length <= 1) {
        throw AiModelStoreException('至少保留一个翻译服务。');
      }
      if (next.activeId == id) {
        throw AiModelStoreException('请先把其他服务设为当前，再删除它。');
      }
      next.providers.removeAt(index);
      await _hydrateHasKeys(next);
      _persist(raw, next);
      return next;
    });
    await _secrets.delete(aiProviderSecretKey(id));
    return _view(state);
  }

  @override
  Future<AiModelSettings> saveProviderApiKey(String id, String apiKey) async {
    final key = apiKey.trim();
    if (key.isEmpty) throw AiModelStoreException('API Key 不能为空。');

    var secretTouched = false;
    String? previousSecret;
    try {
      final state = await _repository.update((raw) async {
        await _ensureLegacySecretsMigrated(raw);
        final next = _readState(raw);
        final index = next.providers.indexWhere(
          (provider) => provider.id == id,
        );
        if (index < 0) throw AiModelStoreException('找不到这个翻译服务。');
        final secretKey = aiProviderSecretKey(id);
        previousSecret = await _secrets.read(secretKey);
        await _secrets.write(secretKey, key);
        secretTouched = true;
        next.providers[index].hasKey = true;
        await _hydrateHasKeys(next);
        _persist(raw, next);
        return next;
      });
      return _view(state);
    } catch (_) {
      if (secretTouched) {
        try {
          if (previousSecret != null) {
            await _secrets.write(aiProviderSecretKey(id), previousSecret!);
          } else {
            await _secrets.delete(aiProviderSecretKey(id));
          }
        } catch (_) {
          // 回滚失败时不掩盖原始配置写入错误。
        }
      }
      rethrow;
    }
  }

  @override
  Future<AiModelSettings> clearProviderApiKey(String id) async {
    var secretTouched = false;
    String? previousSecret;
    try {
      final state = await _repository.update((raw) async {
        await _ensureLegacySecretsMigrated(raw);
        final next = _readState(raw);
        final index = next.providers.indexWhere(
          (provider) => provider.id == id,
        );
        if (index < 0) throw AiModelStoreException('找不到这个翻译服务。');
        final secretKey = aiProviderSecretKey(id);
        previousSecret = await _secrets.read(secretKey);
        if (previousSecret != null) {
          await _secrets.delete(secretKey);
          secretTouched = true;
        }
        next.providers[index].hasKey = false;
        await _hydrateHasKeys(next);
        _persist(raw, next);
        return next;
      });
      return _view(state);
    } catch (_) {
      if (secretTouched && previousSecret != null) {
        try {
          await _secrets.write(aiProviderSecretKey(id), previousSecret!);
        } catch (_) {
          // 回滚失败时不掩盖原始配置写入错误。
        }
      }
      rethrow;
    }
  }

  @override
  Future<String?> loadProviderApiKey(String id) {
    return _secrets.read(aiProviderSecretKey(id));
  }

  Future<void> _ensureLegacySecretsMigrated(Map<String, dynamic> raw) async {
    if (_needsSecretMigration(raw)) {
      await _migrateLegacySecrets(raw);
    }
  }

  /// 供 Python 子进程使用；通过环境变量传递，不写回磁盘配置。
  Future<String?> loadActiveApiKey() async {
    final raw = await _loadMigratedRaw();
    final active = _readState(raw).activeProvider;
    if (active == null) return null;
    return _secrets.read(aiProviderSecretKey(active.id));
  }

  Future<Map<String, dynamic>> _loadMigratedRaw() async {
    final raw = await _repository.read();
    if (!_needsSecretMigration(raw)) return raw;
    return _repository.update((current) async {
      await _migrateLegacySecrets(current);
      return current;
    });
  }

  bool _needsSecretMigration(Map<String, dynamic> raw) {
    if (_text(_asMap(raw['deepseek'])?['api_key']).isNotEmpty) return true;
    final ai = _asMap(raw['ai_models']);
    final providers = ai?['providers'];
    if (providers is! List) return false;
    for (final item in providers) {
      final provider = _asMap(item);
      if (_text(provider?['api_key']).isNotEmpty) return true;
    }
    return false;
  }

  Future<void> _migrateLegacySecrets(Map<String, dynamic> raw) async {
    final ai = _asMap(raw['ai_models']);
    final providers = ai?['providers'];
    if (providers is List) {
      for (var i = 0; i < providers.length; i++) {
        final item = _asMap(providers[i]);
        if (item == null) continue;
        final id = _text(item['id']).isEmpty
            ? 'provider-${i + 1}'
            : _text(item['id']);
        final legacyKey = _text(item['api_key']);
        if (legacyKey.isNotEmpty) {
          await _secrets.write(aiProviderSecretKey(id), legacyKey);
          item['has_key'] = true;
        }
        item['id'] = id;
        item.remove('api_key');
        providers[i] = item;
      }
      ai?['providers'] = providers;
      if (ai != null) raw['ai_models'] = ai;
    }

    final deepseek = _asMap(raw['deepseek']);
    final legacyKey = _text(deepseek?['api_key']);
    if (legacyKey.isNotEmpty) {
      final state = _readState(raw);
      final active = state.activeProvider;
      if (active != null) {
        if (ai == null) {
          raw['ai_models'] = <String, dynamic>{
            'whisper_model': state.whisperModel,
            'active_provider': active.id,
            'providers': [active.toJson()],
          };
        }
        if (await _secrets.read(aiProviderSecretKey(active.id)) == null) {
          await _secrets.write(aiProviderSecretKey(active.id), legacyKey);
        }
      }
      deepseek?.remove('api_key');
      if (deepseek != null) raw['deepseek'] = deepseek;
    }
  }

  _StoredState _readState(Map<String, dynamic> raw) {
    final ai = _asMap(raw['ai_models']);
    final whisperCfg = _asMap(raw['whisper']);
    var whisper = _text(ai?['whisper_model']);
    if (whisper.isEmpty) whisper = _text(whisperCfg?['model']);
    if (whisper.isEmpty) whisper = 'large-v3';

    final providers = <_StoredProvider>[];
    final rawProviders = ai?['providers'];
    if (rawProviders is List) {
      for (var i = 0; i < rawProviders.length; i++) {
        final item = _asMap(rawProviders[i]);
        if (item == null) continue;
        final provider = _storedProvider(item, fallbackId: 'provider-${i + 1}');
        if (provider != null) providers.add(provider);
      }
    } else {
      final deepseek = _asMap(raw['deepseek']);
      final baseUrl = _text(deepseek?['base_url']);
      final model = _text(deepseek?['model']);
      if (baseUrl.isNotEmpty && model.isNotEmpty) {
        providers.add(
          _StoredProvider(
            id: 'deepseek',
            name: _providerNameFor(baseUrl),
            baseUrl: baseUrl,
            model: model,
            hasKey:
                deepseek?['has_key'] == true ||
                _text(deepseek?['api_key']).isNotEmpty,
            temperature: _number(deepseek?['temperature']) ?? 0.4,
            batchSize: (_number(deepseek?['batch_size']) ?? 15).round(),
          ),
        );
      }
    }

    var activeId = _text(ai?['active_provider']);
    if (activeId.isEmpty ||
        !providers.any((provider) => provider.id == activeId)) {
      activeId = providers.isEmpty ? '' : providers.first.id;
    }

    return _StoredState(
      whisperModel: whisper,
      providers: providers,
      activeId: activeId.isEmpty ? null : activeId,
    );
  }

  _StoredProvider? _storedProvider(
    Map<String, dynamic> map, {
    required String fallbackId,
  }) {
    final baseUrl = _text(map['base_url']);
    final model = _text(map['model']);
    if (baseUrl.isEmpty || model.isEmpty) return null;
    final id = _text(map['id']).isEmpty ? fallbackId : _text(map['id']);
    final name = _text(map['name']).isEmpty
        ? _providerNameFor(baseUrl)
        : _text(map['name']);
    return _StoredProvider(
      id: id,
      name: name,
      baseUrl: baseUrl,
      model: model,
      hasKey: map['has_key'] == true || _text(map['api_key']).isNotEmpty,
      temperature: _number(map['temperature']) ?? 0.4,
      batchSize: (_number(map['batch_size']) ?? 15).round(),
    );
  }

  Future<void> _hydrateHasKeys(_StoredState state) async {
    await Future.wait([
      for (final provider in state.providers)
        Future<void>(() async {
          provider.hasKey = await _secrets.containsKey(
            aiProviderSecretKey(provider.id),
          );
        }),
    ]);
  }

  void _persist(Map<String, dynamic> raw, _StoredState state) {
    if (state.activeId == null && state.providers.isNotEmpty) {
      state.activeId = state.providers.first.id;
    }

    final ai = _asMap(raw['ai_models']) ?? <String, dynamic>{};
    ai['whisper_model'] = state.whisperModel;
    ai['active_provider'] = state.activeId;
    ai['providers'] = state.providers
        .map((provider) => provider.toJson())
        .toList(growable: false);
    raw['ai_models'] = ai;

    final whisper = _asMap(raw['whisper']) ?? <String, dynamic>{};
    whisper['model'] = state.whisperModel;
    raw['whisper'] = whisper;

    final active = state.activeProvider;
    if (active != null) {
      final deepseek = _asMap(raw['deepseek']) ?? <String, dynamic>{};
      deepseek['base_url'] = active.baseUrl;
      deepseek['model'] = active.model;
      deepseek.remove('api_key');
      deepseek['temperature'] = active.temperature;
      deepseek['batch_size'] = active.batchSize;
      raw['deepseek'] = deepseek;
    }
  }

  AiModelSettings _view(_StoredState state) {
    return AiModelSettings(
      whisperModel: state.whisperModel,
      providers: state.providers
          .map(
            (provider) => AiProvider(
              id: provider.id,
              name: provider.name,
              baseUrl: provider.baseUrl,
              model: provider.model,
              hasKey: provider.hasKey,
            ),
          )
          .toList(growable: false),
      activeProviderId: state.activeId,
    );
  }

  void _validateBaseUrl(String baseUrl) {
    final uri = Uri.tryParse(baseUrl);
    if (uri == null ||
        (uri.scheme != 'http' && uri.scheme != 'https') ||
        uri.host.isEmpty) {
      throw AiModelStoreException('接口地址需要以 http:// 或 https:// 开头。');
    }
    final local =
        uri.host == 'localhost' || uri.host == '127.0.0.1' || uri.host == '::1';
    if (uri.scheme != 'https' && !local) {
      throw AiModelStoreException('非本机服务必须使用 HTTPS，以保护 API Key。');
    }
  }

  String _newProviderId() {
    return 'provider-${DateTime.now().microsecondsSinceEpoch}';
  }
}

class _StoredState {
  _StoredState({
    required this.whisperModel,
    required this.providers,
    required this.activeId,
  });

  String whisperModel;
  final List<_StoredProvider> providers;
  String? activeId;

  _StoredProvider? get activeProvider {
    for (final provider in providers) {
      if (provider.id == activeId) return provider;
    }
    return providers.isEmpty ? null : providers.first;
  }
}

class _StoredProvider {
  _StoredProvider({
    required this.id,
    required this.name,
    required this.baseUrl,
    required this.model,
    required this.hasKey,
    this.temperature = 0.4,
    this.batchSize = 15,
  });

  final String id;
  final String name;
  final String baseUrl;
  final String model;
  bool hasKey;
  final double temperature;
  final int batchSize;

  _StoredProvider copyWith({
    String? name,
    String? baseUrl,
    String? model,
    bool? hasKey,
  }) {
    return _StoredProvider(
      id: id,
      name: name ?? this.name,
      baseUrl: baseUrl ?? this.baseUrl,
      model: model ?? this.model,
      hasKey: hasKey ?? this.hasKey,
      temperature: temperature,
      batchSize: batchSize,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'base_url': baseUrl,
      'model': model,
      'has_key': hasKey,
      'temperature': temperature,
      'batch_size': batchSize,
    };
  }
}

Map<String, dynamic>? _asMap(dynamic value) {
  if (value is Map) return Map<String, dynamic>.from(value);
  return null;
}

String _text(dynamic value) {
  return value is String ? value.trim() : '';
}

double? _number(dynamic value) {
  return value is num ? value.toDouble() : null;
}

String _providerNameFor(String baseUrl) {
  final host = Uri.tryParse(baseUrl)?.host ?? '';
  if (host.contains('deepseek')) return 'DeepSeek';
  if (host.contains('openai')) return 'OpenAI';
  if (host == 'localhost' || host == '127.0.0.1' || host == '::1') {
    return '本地服务';
  }
  return host.isEmpty ? '当前服务' : host;
}
