import 'dart:convert';
import 'dart:io';

import 'package:bilisub_studio/models.dart';
import 'package:bilisub_studio/services/download_settings_store.dart';
import 'package:bilisub_studio/services/secret_store.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/memory_secret_store.dart';

void main() {
  late Directory dir;
  late File configFile;
  late BiliSubDownloadSettingsStore store;
  late MemorySecretStore secrets;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('bilisub_download_cfg_');
    configFile = File('${dir.path}/config.json');
    await configFile.writeAsString(
      jsonEncode({
        'paths': {'output_dir': 'D:/BiliSub/output'},
        'whisper': {'model': 'large-v3'},
        'deepseek': {
          'base_url': 'https://api.deepseek.com',
          'model': 'deepseek-chat',
        },
        'cookies_from_browser': '',
        'custom_flag': 'keep-me',
      }),
      encoding: utf8,
    );
    secrets = MemorySecretStore();
    store = BiliSubDownloadSettingsStore(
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

  test('缺少 download 字段时使用默认值并兼容旧 cookies_from_browser', () async {
    final defaults = await store.load();
    expect(defaults.proxyMode, ProxyMode.system);
    expect(defaults.proxyUrl, '');
    expect(defaults.hasProxyAuth, isFalse);
    expect(defaults.bypassCnDirect, isTrue);
    expect(defaults.cookieMode, CookieMode.none);
    expect(defaults.cookieBrowser, 'edge');
    expect(defaults.cookieFile, '');

    await configFile.writeAsString(
      jsonEncode({
        'cookies_from_browser': 'firefox',
        'paths': {'output_dir': 'D:/BiliSub/output'},
      }),
      encoding: utf8,
    );
    final migrated = await store.load();
    expect(migrated.cookieMode, CookieMode.browser);
    expect(migrated.cookieBrowser, 'firefox');
  });

  test('保存代理与 Cookie 配置并保留其他字段且同步旧字段', () async {
    final saved = await store.save(
      const DownloadSettings(
        proxyMode: ProxyMode.custom,
        proxyUrl: 'http://127.0.0.1:7890',
        bypassCnDirect: true,
        cookieMode: CookieMode.browser,
        cookieBrowser: 'chrome',
      ),
    );
    expect(saved.proxyMode, ProxyMode.custom);
    expect(saved.proxyUrl, 'http://127.0.0.1:7890');
    expect(saved.cookieMode, CookieMode.browser);
    expect(saved.cookieBrowser, 'chrome');

    final raw = await readRaw();
    expect(raw['custom_flag'], 'keep-me');
    expect((raw['whisper'] as Map)['model'], 'large-v3');
    expect(raw['cookies_from_browser'], 'chrome');
    expect((raw['download'] as Map)['proxy_mode'], 'custom');

    await store.save(
      saved.copyWith(
        cookieMode: CookieMode.file,
        cookieFile: r'D:\cookies.txt',
      ),
    );
    final rawAfter = await readRaw();
    expect(rawAfter['cookies_from_browser'], '');
    expect((rawAfter['download'] as Map)['cookie_file'], r'D:\cookies.txt');
  });

  test('带账号密码的代理地址不在模型中回显且同主机再保存时保留凭据', () async {
    final saved = await store.save(
      const DownloadSettings(
        proxyMode: ProxyMode.custom,
        proxyUrl: 'http://alice:secret@127.0.0.1:7890',
        bypassCnDirect: true,
      ),
    );
    expect(saved.proxyUrl, 'http://127.0.0.1:7890');
    expect(saved.hasProxyAuth, isTrue);

    final raw1 = await readRaw();
    expect((raw1['download'] as Map)['proxy_url'], 'http://127.0.0.1:7890');
    expect((raw1['download'] as Map)['has_proxy_auth'], isTrue);
    expect(
      await secrets.read(proxyUrlSecretKey),
      'http://alice:secret@127.0.0.1:7890',
    );

    // 仅切换国内直连开关，保留界面展示的无密码地址 -> 原凭据不丢失
    final updated = await store.save(saved.copyWith(bypassCnDirect: false));
    expect(updated.proxyUrl, 'http://127.0.0.1:7890');
    expect(updated.hasProxyAuth, isTrue);
    final raw2 = await readRaw();
    expect((raw2['download'] as Map)['proxy_url'], 'http://127.0.0.1:7890');
    expect((raw2['download'] as Map)['has_proxy_auth'], isTrue);

    // 切换到不使用代理时保留凭据，重新启用同一代理时可继续使用。
    final disabled = await store.save(
      updated.copyWith(proxyMode: ProxyMode.none),
    );
    expect(disabled.hasProxyAuth, isTrue);
    final reenabled = await store.save(
      disabled.copyWith(proxyMode: ProxyMode.custom),
    );
    expect(reenabled.hasProxyAuth, isTrue);
    expect(await store.loadRawProxyUrl(), 'http://alice:secret@127.0.0.1:7890');

    // 更改端口后，旧凭据清除
    final changedHost = await store.save(
      updated.copyWith(proxyUrl: 'http://127.0.0.1:7891'),
    );
    expect(changedHost.proxyUrl, 'http://127.0.0.1:7891');
    expect(changedHost.hasProxyAuth, isFalse);
    final raw3 = await readRaw();
    expect((raw3['download'] as Map)['proxy_url'], 'http://127.0.0.1:7891');
  });

  test('内部网络层可读取完整认证代理而 UI 模型不暴露密码', () async {
    await store.save(
      const DownloadSettings(
        proxyMode: ProxyMode.custom,
        proxyUrl: 'http://alice:secret@127.0.0.1:7890',
      ),
    );
    expect(await store.loadRawProxyUrl(), 'http://alice:secret@127.0.0.1:7890');
    final ui = await store.load();
    expect(ui.proxyUrl, 'http://127.0.0.1:7890');
    expect(ui.hasProxyAuth, isTrue);
  });

  test('旧版代理凭据迁移到安全存储且配置文件只保留脱敏地址', () async {
    await configFile.writeAsString(
      jsonEncode({
        'download': {
          'proxy_mode': 'custom',
          'proxy_url': 'http://alice:secret@127.0.0.1:7890',
        },
      }),
      encoding: utf8,
    );

    final loaded = await store.load();
    expect(loaded.proxyUrl, 'http://127.0.0.1:7890');
    expect(loaded.hasProxyAuth, isTrue);
    expect(await store.loadRawProxyUrl(), 'http://alice:secret@127.0.0.1:7890');

    final raw = await readRaw();
    expect((raw['download'] as Map)['proxy_url'], 'http://127.0.0.1:7890');
    expect((raw['download'] as Map)['has_proxy_auth'], isTrue);
  });

  test('校验非法代理地址和空 Cookie 文件路径', () async {
    await expectLater(
      store.save(
        const DownloadSettings(
          proxyMode: ProxyMode.custom,
          proxyUrl: 'ftp://127.0.0.1:7890',
        ),
      ),
      throwsA(isA<DownloadSettingsStoreException>()),
    );
    await expectLater(
      store.save(
        const DownloadSettings(proxyMode: ProxyMode.custom, proxyUrl: '   '),
      ),
      throwsA(isA<DownloadSettingsStoreException>()),
    );
    await expectLater(
      store.save(
        const DownloadSettings(cookieMode: CookieMode.file, cookieFile: ''),
      ),
      throwsA(isA<DownloadSettingsStoreException>()),
    );
  });

  test('支持保存和读取多个 cookies.txt 文件并兼容旧单个 cookie_file', () async {
    final saved = await store.save(
      const DownloadSettings(
        cookieMode: CookieMode.file,
        cookieFiles: [r'D:\douyin_cookies.txt', r'D:\youtube_cookies.txt'],
      ),
    );
    expect(saved.cookieFiles, [
      r'D:\douyin_cookies.txt',
      r'D:\youtube_cookies.txt',
    ]);
    expect(saved.cookieFile, r'D:\douyin_cookies.txt');

    final reloaded = await store.load();
    expect(reloaded.cookieFiles, [
      r'D:\douyin_cookies.txt',
      r'D:\youtube_cookies.txt',
    ]);

    final raw = await readRaw();
    expect((raw['download'] as Map)['cookie_files'], [
      r'D:\douyin_cookies.txt',
      r'D:\youtube_cookies.txt',
    ]);
    expect((raw['download'] as Map)['cookie_file'], r'D:\douyin_cookies.txt');
  });

  test('非自定义模式下清空或填写非法代理地址不会抛出 FormatException 并清理旧凭据', () async {
    await store.save(
      const DownloadSettings(
        proxyMode: ProxyMode.custom,
        proxyUrl: 'http://alice:secret@127.0.0.1:7890',
      ),
    );
    expect(await store.loadRawProxyUrl(), 'http://alice:secret@127.0.0.1:7890');

    final cleared = await store.save(
      const DownloadSettings(proxyMode: ProxyMode.none, proxyUrl: ''),
    );
    expect(cleared.hasProxyAuth, isFalse);
    expect(await store.loadRawProxyUrl(), isEmpty);

    await store.save(
      const DownloadSettings(
        proxyMode: ProxyMode.custom,
        proxyUrl: 'http://alice:secret@127.0.0.1:7890',
      ),
    );
    final malformed = await store.save(
      const DownloadSettings(
        proxyMode: ProxyMode.system,
        proxyUrl: 'http://[::invalid',
      ),
    );
    expect(malformed.hasProxyAuth, isFalse);
  });
}
