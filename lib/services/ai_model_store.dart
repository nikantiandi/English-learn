import 'dart:convert';
import 'dart:io';

import '../models.dart';

/// 模型设置的可注入接口，便于界面测试时不碰真实配置。
abstract class AiModelStore {
  Future<AiModelSettings> load();

  Future<AiModelSettings> setWhisperModel(String model);

  Future<AiModelSettings> setActiveProvider(String id);

  Future<AiModelSettings> saveProvider(AiProviderDraft draft);

  Future<AiModelSettings> deleteProvider(String id);
}

class AiModelStoreException implements Exception {
  AiModelStoreException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// 直接维护 D:\BiliSub\config.json。
///
/// `ai_models` 保存界面管理的模型清单；同时同步 `whisper.model` 和 `deepseek`
/// 两个旧字段，保证 BiliSub 的 Python 管线无需修改也能直接使用当前选择。
/// API Key 只存在配置文件中，这个类不会把它传给任何界面视图。
class BiliSubAiModelStore implements AiModelStore {
  BiliSubAiModelStore({required this.configPath});

  final String configPath;

  @override
  Future<AiModelSettings> load() async {
    final raw = await _readRaw();
    return _view(_readState(raw));
  }

  @override
  Future<AiModelSettings> setWhisperModel(String model) async {
    final value = model.trim();
    if (value.isEmpty) {
      throw AiModelStoreException('转写模型不能为空。');
    }
    final raw = await _readRaw();
    final state = _readState(raw);
    state.whisperModel = value;
    await _persist(raw, state);
    return _view(state);
  }

  @override
  Future<AiModelSettings> setActiveProvider(String id) async {
    final raw = await _readRaw();
    final state = _readState(raw);
    if (!state.providers.any((provider) => provider.id == id)) {
      throw AiModelStoreException('找不到这个翻译服务。');
    }
    state.activeId = id;
    await _persist(raw, state);
    return _view(state);
  }

  @override
  Future<AiModelSettings> saveProvider(AiProviderDraft draft) async {
    final name = draft.name.trim();
    final baseUrl = draft.baseUrl.trim();
    final model = draft.model.trim();
    if (name.isEmpty) {
      throw AiModelStoreException('请填写服务名称。');
    }
    if (baseUrl.isEmpty) {
      throw AiModelStoreException('请填写接口地址。');
    }
    final uri = Uri.tryParse(baseUrl);
    if (uri == null ||
        (uri.scheme != 'http' && uri.scheme != 'https') ||
        uri.host.isEmpty) {
      throw AiModelStoreException('接口地址需要以 http:// 或 https:// 开头。');
    }
    if (model.isEmpty) {
      throw AiModelStoreException('请填写模型名。');
    }

    final raw = await _readRaw();
    final state = _readState(raw);
    final key = draft.apiKey?.trim();
    final existingIndex = draft.id == null
        ? -1
        : state.providers.indexWhere((provider) => provider.id == draft.id);

    if (existingIndex >= 0) {
      final old = state.providers[existingIndex];
      state.providers[existingIndex] = old.copyWith(
        name: name,
        baseUrl: baseUrl,
        model: model,
        apiKey: key == null || key.isEmpty ? old.apiKey : key,
      );
    } else {
      final id = (draft.id?.trim().isNotEmpty ?? false)
          ? draft.id!.trim()
          : _newProviderId();
      state.providers.add(
        _StoredProvider(
          id: id,
          name: name,
          baseUrl: baseUrl,
          model: model,
          apiKey: key ?? '',
        ),
      );
      if (state.activeId == null ||
          !state.providers.any((provider) => provider.id == state.activeId)) {
        state.activeId = id;
      }
    }

    await _persist(raw, state);
    return _view(state);
  }

  @override
  Future<AiModelSettings> deleteProvider(String id) async {
    final raw = await _readRaw();
    final state = _readState(raw);
    final index = state.providers.indexWhere((provider) => provider.id == id);
    if (index < 0) {
      throw AiModelStoreException('找不到这个翻译服务。');
    }
    if (state.providers.length <= 1) {
      throw AiModelStoreException('至少保留一个翻译服务。');
    }
    if (state.activeId == id) {
      throw AiModelStoreException('请先把其他服务设为当前，再删除它。');
    }
    state.providers.removeAt(index);
    await _persist(raw, state);
    return _view(state);
  }

  Future<Map<String, dynamic>> _readRaw() async {
    final file = File(configPath);
    if (!await file.exists()) {
      throw AiModelStoreException('找不到 BiliSub 配置文件：$configPath');
    }
    try {
      final decoded = jsonDecode(await file.readAsString(encoding: utf8));
      final map = _asMap(decoded);
      if (map == null) {
        throw const FormatException();
      }
      return map;
    } catch (_) {
      throw AiModelStoreException('BiliSub 配置文件不是有效的 JSON。');
    }
  }

  _StoredState _readState(Map<String, dynamic> raw) {
    final ai = _asMap(raw['ai_models']);
    final whisperCfg = _asMap(raw['whisper']);
    var whisper = _text(ai?['whisper_model']);
    if (whisper.isEmpty) {
      whisper = _text(whisperCfg?['model']);
    }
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
            apiKey: _text(deepseek?['api_key']),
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
    var id = _text(map['id']);
    if (id.isEmpty) id = fallbackId;
    var name = _text(map['name']);
    if (name.isEmpty) name = _providerNameFor(baseUrl);
    return _StoredProvider(
      id: id,
      name: name,
      baseUrl: baseUrl,
      model: model,
      apiKey: _text(map['api_key']),
      temperature: _number(map['temperature']) ?? 0.4,
      batchSize: (_number(map['batch_size']) ?? 15).round(),
    );
  }

  Future<void> _persist(Map<String, dynamic> raw, _StoredState state) async {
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
      deepseek['api_key'] = active.apiKey;
      deepseek['temperature'] = active.temperature;
      deepseek['batch_size'] = active.batchSize;
      raw['deepseek'] = deepseek;
    }

    await _writeRaw(raw);
  }

  Future<void> _writeRaw(Map<String, dynamic> raw) async {
    final text = const JsonEncoder.withIndent('  ').convert(raw);
    final temp = File('$configPath.tmp');
    try {
      await temp.writeAsString(text, encoding: utf8, flush: true);
      try {
        await temp.rename(configPath);
        return;
      } catch (_) {
        // Windows 目标文件已存在时，rename 可能失败，退回直接覆盖。
      }
      await File(configPath).writeAsString(text, encoding: utf8, flush: true);
    } finally {
      try {
        if (await temp.exists()) await temp.delete();
      } catch (_) {
        // 临时文件清理失败不影响已经写入的配置。
      }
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
              hasKey: provider.apiKey.trim().isNotEmpty,
            ),
          )
          .toList(growable: false),
      activeProviderId: state.activeId,
    );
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
    required this.apiKey,
    this.temperature = 0.4,
    this.batchSize = 15,
  });

  final String id;
  final String name;
  final String baseUrl;
  final String model;
  final String apiKey;
  final double temperature;
  final int batchSize;

  _StoredProvider copyWith({
    String? name,
    String? baseUrl,
    String? model,
    String? apiKey,
  }) {
    return _StoredProvider(
      id: id,
      name: name ?? this.name,
      baseUrl: baseUrl ?? this.baseUrl,
      model: model ?? this.model,
      apiKey: apiKey ?? this.apiKey,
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
      'api_key': apiKey,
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
