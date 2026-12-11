import 'package:bilisub_studio/models.dart';
import 'package:bilisub_studio/services/app_http_client.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('本机回环地址与直连模式恒定返回 DIRECT', () {
    expect(
      resolveDartProxyDirective(
        Uri.parse('http://127.0.0.1:11434/v1/chat/completions'),
        proxyMode: ProxyMode.custom,
        rawProxyUrl: 'http://127.0.0.1:7890',
        bypassCnDirect: false,
      ),
      'DIRECT',
    );
    expect(
      resolveDartProxyDirective(
        Uri.parse('https://api.openai.com/v1/chat/completions'),
        proxyMode: ProxyMode.none,
        rawProxyUrl: 'http://127.0.0.1:7890',
      ),
      'DIRECT',
    );
  });

  test('自定义 HTTP 代理支持国内直连与海外代理路由', () {
    expect(
      resolveDartProxyDirective(
        Uri.parse('https://api.deepseek.com/chat/completions'),
        proxyMode: ProxyMode.custom,
        rawProxyUrl: 'http://alice:secret@127.0.0.1:7890',
        bypassCnDirect: true,
      ),
      'DIRECT',
    );
    expect(
      resolveDartProxyDirective(
        Uri.parse('https://api.openai.com/v1/chat/completions'),
        proxyMode: ProxyMode.custom,
        rawProxyUrl: 'http://alice:secret@127.0.0.1:7890',
        bypassCnDirect: true,
      ),
      'PROXY 127.0.0.1:7890',
    );
    expect(
      resolveDartProxyDirective(
        Uri.parse('https://api.deepseek.com/chat/completions'),
        proxyMode: ProxyMode.custom,
        rawProxyUrl: 'http://127.0.0.1:7890',
        bypassCnDirect: false,
      ),
      'PROXY 127.0.0.1:7890',
    );
  });

  test('跟随系统代理在 Windows 下解析 WinINET 代理与绕过规则', () {
    addTearDown(() => windowsSystemProxyReaderOverride = null);
    windowsSystemProxyReaderOverride = () => (
      enabled: true,
      server: 'http=127.0.0.1:7890;https=127.0.0.1:7891',
      overrideList: '<local>;*.corp.internal',
    );

    expect(
      resolveDartProxyDirective(
        Uri.parse('https://api.openai.com/v1/chat/completions'),
        proxyMode: ProxyMode.system,
      ),
      'PROXY 127.0.0.1:7891',
    );
    expect(
      resolveDartProxyDirective(
        Uri.parse('http://example.com/rss'),
        proxyMode: ProxyMode.system,
      ),
      'PROXY 127.0.0.1:7890',
    );
    expect(
      resolveDartProxyDirective(
        Uri.parse('https://wiki.corp.internal/doc'),
        proxyMode: ProxyMode.system,
      ),
      'DIRECT',
    );
    expect(
      resolveDartProxyDirective(
        Uri.parse('https://api.deepseek.com/chat/completions'),
        proxyMode: ProxyMode.system,
        bypassCnDirect: true,
      ),
      'DIRECT',
    );
    expect(isSocksProxyUrl('socks5://127.0.0.1:7891'), isTrue);
    expect(isSocksProxyUrl('http://127.0.0.1:7890'), isFalse);

    expect(
      resolveMediaProxyUrl(
        Uri.parse('https://cdn.example.com/episode.mp3'),
        proxyMode: ProxyMode.system,
      ),
      'http://127.0.0.1:7891',
    );
    expect(
      resolveMediaProxyUrl(
        Uri.parse('https://cdn.example.com/episode.mp3'),
        proxyMode: ProxyMode.custom,
        rawProxyUrl: 'http://user:pass@127.0.0.1:7890',
      ),
      'http://user:pass@127.0.0.1:7890',
    );
    expect(
      resolveMediaProxyUrl(
        Uri.parse('https://cdn.example.com/episode.mp3'),
        proxyMode: ProxyMode.custom,
        rawProxyUrl: 'socks5://127.0.0.1:1080',
      ),
      'socks5://127.0.0.1:1080',
    );
    expect(
      resolveMediaProxyUrl(
        Uri.parse('https://www.bilibili.com/video/BV1xx'),
        proxyMode: ProxyMode.custom,
        rawProxyUrl: 'http://127.0.0.1:7890',
        bypassCnDirect: true,
      ),
      isNull,
    );
  });
}
