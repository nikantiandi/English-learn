import 'dart:convert';
import 'dart:io';

import 'package:bilisub_studio/models.dart';
import 'package:bilisub_studio/services/ai_model_store.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory dir;
  late File configFile;
  late BiliSubAiModelStore store;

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
    store = BiliSubAiModelStore(configPath: configFile.path);
  });

  tearDown(() async {
    await dir.delete(recursive: true);
  });

  Future<Map<String, dynamic>> readRaw() async {
    return jsonDecode(await configFile.readAsString(encoding: utf8))
        as Map<String, dynamic>;
  }

  test('迁移现有 deepseek 配置，读取不写回配置', () async {
    final settings = await store.load();

    expect(settings.whisperModel, 'large-v3');
    expect(settings.providers, hasLength(1));
    final provider = settings.providers.single;
    expect(provider.id, 'deepseek');
    expect(provider.name, 'DeepSeek');
    expect(provider.model, 'deepseek-chat');
    expect(provider.hasKey, isTrue);

    final raw = await readRaw();
    expect(raw.containsKey('ai_models'), isFalse);
  });

  test('切换 Whisper 模型并同步旧字段', () async {
    final settings = await store.setWhisperModel('medium');

    expect(settings.whisperModel, 'medium');
    final raw = await readRaw();
    expect((raw['whisper'] as Map)['model'], 'medium');
    expect((raw['ai_models'] as Map)['whisper_model'], 'medium');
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
    expect(deepseek['api_key'], 'sk-test-new');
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
    expect((raw['deepseek'] as Map)['api_key'], 'sk-test-original');
    final providers = (raw['ai_models'] as Map)['providers'] as List;
    expect((providers.single as Map)['api_key'], 'sk-test-original');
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
}
