import 'dart:convert';
import 'dart:io';

import 'package:bilisub_studio/models.dart';
import 'package:bilisub_studio/services/ai_model_store.dart';
import 'package:bilisub_studio/services/secret_store.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/memory_secret_store.dart';

void main() {
  late Directory dir;
  late File configFile;
  late BiliSubAiModelStore store;
  late MemorySecretStore secrets;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('bilisub_models_');
    configFile = File('${dir.path}/config.json');
    await configFile.writeAsString(
      jsonEncode({
        'paths': {'output_dir': 'D:/BiliSub/output'},
        'whisper': {'model': 'large-v3', 'device': 'cuda'},
        'deepseek': {
          'base_url': 'https://api.deepseek.com',
          'model': 'deepseek-chat',
          'api_key': 'sk-test-original',
          'temperature': 0.4,
          'batch_size': 15,
        },
        'custom_flag': 'keep-me',
      }),
      encoding: utf8,
    );
    secrets = MemorySecretStore();
    store = BiliSubAiModelStore(
      configPath: configFile.path,
      secretStore: secrets,
    );
  });

  tearDown(() async {
    await dir.delete(recursive: true);
  });

  Future<Map<String, dynamic>> readRaw() async {
    return jsonDecode(await configFile.readAsString(encoding: utf8))
        as Map<String, dynamic>;
  }

  test('迁移现有 deepseek 密钥到安全存储且配置文件不再明文保存', () async {
    final settings = await store.load();

    expect(settings.whisperModel, 'large-v3');
    expect(settings.providers, hasLength(1));
    final provider = settings.providers.single;
    expect(provider.id, 'deepseek');
    expect(provider.name, 'DeepSeek');
    expect(provider.model, 'deepseek-chat');
    expect(provider.hasKey, isTrue);
    expect(
      await secrets.read(aiProviderSecretKey('deepseek')),
      'sk-test-original',
    );
    expect(await store.loadActiveApiKey(), 'sk-test-original');

    final raw = await readRaw();
    expect(raw.containsKey('ai_models'), isTrue);
    expect((raw['deepseek'] as Map).containsKey('api_key'), isFalse);
    final providers = (raw['ai_models'] as Map)['providers'] as List;
    expect((providers.single as Map).containsKey('api_key'), isFalse);
  });

  test('切换 Whisper 模型并同步旧字段，且不会丢失尚未迁移的明文 API Key', () async {
    final settings = await store.setWhisperModel('medium');

    expect(settings.whisperModel, 'medium');
    expect(settings.providers.single.hasKey, isTrue);
    expect(
      await secrets.read(aiProviderSecretKey('deepseek')),
      'sk-test-original',
    );
    final raw = await readRaw();
    expect((raw['whisper'] as Map)['model'], 'medium');
    expect((raw['ai_models'] as Map)['whisper_model'], 'medium');
    expect((raw['deepseek'] as Map).containsKey('api_key'), isFalse);
  });

  test('添加服务、切换当前服务并保留配置中其他字段', () async {
    final added = await store.saveProvider(
      const AiProviderDraft(
        name: 'OpenAI',
        baseUrl: 'https://api.openai.com/v1',
        model: 'gpt-4o-mini',
        apiKey: 'sk-test-new',
      ),
    );
    expect(added.providers, hasLength(2));
    final newProvider = added.providers.firstWhere(
      (provider) => provider.name == 'OpenAI',
    );
    expect(newProvider.hasKey, isTrue);
    expect(newProvider.isLocal, isFalse);

    final active = await store.setActiveProvider(newProvider.id);
    expect(active.activeProviderId, newProvider.id);
    expect(active.activeProvider?.name, 'OpenAI');

    final raw = await readRaw();
    final deepseek = raw['deepseek'] as Map;
    expect(deepseek['base_url'], 'https://api.openai.com/v1');
    expect(deepseek['model'], 'gpt-4o-mini');
    expect(deepseek.containsKey('api_key'), isFalse);
    expect(
      await secrets.read(aiProviderSecretKey(newProvider.id)),
      'sk-test-new',
    );
    expect(raw['custom_flag'], 'keep-me');
    expect((raw['paths'] as Map)['output_dir'], 'D:/BiliSub/output');
  });

  test('编辑服务时留空密钥会保留原值', () async {
    final before = await store.load();
    final provider = before.providers.single;

    await store.saveProvider(
      AiProviderDraft(
        id: provider.id,
        name: 'DeepSeek',
        baseUrl: provider.baseUrl,
        model: 'deepseek-chat',
      ),
    );

    final raw = await readRaw();
    expect((raw['deepseek'] as Map).containsKey('api_key'), isFalse);
    final providers = (raw['ai_models'] as Map)['providers'] as List;
    expect((providers.single as Map).containsKey('api_key'), isFalse);
    expect(
      await secrets.read(aiProviderSecretKey(provider.id)),
      'sk-test-original',
    );
  });

  test('当前服务和最后一个服务不能删除', () async {
    await expectLater(
      store.deleteProvider('deepseek'),
      throwsA(isA<AiModelStoreException>()),
    );

    final added = await store.saveProvider(
      const AiProviderDraft(
        name: 'Local',
        baseUrl: 'http://localhost:11434/v1',
        model: 'qwen2.5:7b',
      ),
    );
    expect(added.providers, hasLength(2));
    final local = added.providers.firstWhere(
      (provider) => provider.name == 'Local',
    );
    expect(local.hasKey, isFalse);

    await expectLater(
      store.deleteProvider('deepseek'),
      throwsA(isA<AiModelStoreException>()),
    );

    final after = await store.deleteProvider(local.id);
    expect(after.providers, hasLength(1));
    expect(after.activeProviderId, 'deepseek');
  });

  test('非本机 HTTP 服务被拒绝以防止密钥明文传输', () async {
    await expectLater(
      store.saveProvider(
        const AiProviderDraft(
          name: 'Insecure',
          baseUrl: 'http://example.com/v1',
          model: 'some-model',
          apiKey: 'secret',
        ),
      ),
      throwsA(isA<AiModelStoreException>()),
    );
  });

  test('接口地址非法时拒绝保存', () async {
    await expectLater(
      store.saveProvider(
        const AiProviderDraft(
          name: 'Bad',
          baseUrl: 'ftp://example.com',
          model: 'some-model',
        ),
      ),
      throwsA(isA<AiModelStoreException>()),
    );
  });

  test('可以只更新密钥，不影响服务名称、地址与模型', () async {
    final before = await store.load();
    final provider = before.providers.single;

    final updated = await store.saveProviderApiKey(
      provider.id,
      'sk-test-replaced',
    );
    expect(updated.providers.single.hasKey, isTrue);
    expect(updated.providers.single.name, provider.name);
    expect(updated.providers.single.baseUrl, provider.baseUrl);
    expect(updated.providers.single.model, provider.model);
    expect(
      await secrets.read(aiProviderSecretKey(provider.id)),
      'sk-test-replaced',
    );
    expect(await store.loadProviderApiKey(provider.id), 'sk-test-replaced');

    final raw = await readRaw();
    expect((raw['deepseek'] as Map).containsKey('api_key'), isFalse);
  });

  test('可以清除密钥并同步 has_key 状态', () async {
    final before = await store.load();
    final provider = before.providers.single;

    final cleared = await store.clearProviderApiKey(provider.id);
    expect(cleared.providers.single.hasKey, isFalse);
    expect(await secrets.read(aiProviderSecretKey(provider.id)), isNull);

    final raw = await readRaw();
    final providers = (raw['ai_models'] as Map)['providers'] as List;
    expect((providers.single as Map)['has_key'], isFalse);
  });

  test('空密钥和未知服务会被拒绝', () async {
    await expectLater(
      store.saveProviderApiKey('deepseek', '   '),
      throwsA(isA<AiModelStoreException>()),
    );
    await expectLater(
      store.saveProviderApiKey('missing', 'sk-test'),
      throwsA(isA<AiModelStoreException>()),
    );
  });
}
