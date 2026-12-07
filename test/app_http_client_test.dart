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
}
