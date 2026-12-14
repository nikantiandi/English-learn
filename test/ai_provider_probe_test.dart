import 'dart:convert';
import 'dart:io';

import 'package:bilisub_studio/services/ai_provider_probe.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late HttpServer server;
  late String baseUrl;
  late List<HttpRequest> requests;
  late Future<void> Function(HttpRequest request) handler;

  setUp(() async {
    requests = [];
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    baseUrl = 'http://127.0.0.1:${server.port}';
    handler = (request) async {
      request.response.statusCode = HttpStatus.notFound;
      await request.response.close();
    };
    server.listen((request) async {
      requests.add(request);
      await handler(request);
    });
  });

  tearDown(() async {
    await server.close(force: true);
  });

  Future<void> replyJson(
    HttpRequest request,
    Object body, {
    int status = 200,
  }) async {
    request.response.statusCode = status;
    request.response.headers.contentType = ContentType.json;
    request.response.write(jsonEncode(body));
    await request.response.close();
  }

  test('拉取模型列表会补全 /models 并带上 Authorization', () async {
    handler = (request) async {
      expect(request.method, 'GET');
      expect(request.uri.path, '/v4/models');
      expect(
        request.headers.value(HttpHeaders.authorizationHeader),
        'Bearer sk-test',
      );
      await replyJson(request, {
        'object': 'list',
        'data': [
          {'id': 'glm-5.3-flash'},
          {'id': 'glm-5.3'},
          {'id': 'glm-5.3-flash'},
        ],
      });
    };

    final models = await AiProviderProbe().fetchModels(
      baseUrl: '$baseUrl/v4/',
      apiKey: 'sk-test',
    );

    expect(models, ['glm-5.3', 'glm-5.3-flash']);
  });

  test('地址已经包含 /chat/completions 时仍能正确拉取模型', () async {
    handler = (request) async {
      expect(request.uri.path, '/v4/models');
      await replyJson(request, {
        'data': [
          {'id': 'deepseek-chat'},
        ],
      });
    };

    final models = await AiProviderProbe().fetchModels(
      baseUrl: '$baseUrl/v4/chat/completions',
      apiKey: 'sk-test',
    );

    expect(models, ['deepseek-chat']);
  });

  test('测试连接会发送最小对话请求并返回耗时与回复', () async {
    handler = (request) async {
      expect(request.method, 'POST');
      expect(request.uri.path, '/v4/chat/completions');
      final body = jsonDecode(await utf8.decoder.bind(request).join());
      expect(body['model'], 'glm-5.3-flash');
      expect(body['messages'], [
        {'role': 'user', 'content': 'ping'},
      ]);
      await replyJson(request, {
        'choices': [
          {
            'message': {'role': 'assistant', 'content': 'pong'},
          },
        ],
      });
    };

    final result = await AiProviderProbe().testChat(
      baseUrl: '$baseUrl/v4/',
      model: 'glm-5.3-flash',
      apiKey: 'sk-test',
    );

    expect(result.reply, 'pong');
    expect(result.latency.inMilliseconds, greaterThanOrEqualTo(0));
  });

  test('401 会给出密钥无效提示且不泄露密钥', () async {
    handler = (request) async {
      await replyJson(request, {
        'error': {'message': 'invalid api key sk-test-secret-123'},
      }, status: 401);
    };

    await expectLater(
      AiProviderProbe().testChat(
        baseUrl: '$baseUrl/v4',
        model: 'glm-5.3-flash',
        apiKey: 'sk-test-secret-123',
      ),
      throwsA(
        isA<AiProbeException>()
            .having((error) => error.statusCode, 'statusCode', 401)
            .having(
              (error) => error.message,
              'message',
              allOf(
                contains('API Key 无效'),
                isNot(contains('sk-test-secret-123')),
              ),
            ),
      ),
    );
  });

  test('模型列表 404 会标记为服务不提供列表', () async {
    handler = (request) async {
      await replyJson(request, {'message': 'not found'}, status: 404);
    };

    await expectLater(
      AiProviderProbe().fetchModels(baseUrl: '$baseUrl/v4', apiKey: 'sk-test'),
      throwsA(
        isA<AiProbeException>().having(
          (error) => error.modelsUnsupported,
          'modelsUnsupported',
          isTrue,
        ),
      ),
    );
  });

  test('返回网页而不是 JSON 时提示地址可能填错', () async {
    handler = (request) async {
      request.response.headers.contentType = ContentType.html;
      request.response.write('<html><body>proxy error</body></html>');
      await request.response.close();
    };

    await expectLater(
      AiProviderProbe().fetchModels(baseUrl: '$baseUrl/v4', apiKey: 'sk-test'),
      throwsA(
        isA<AiProbeException>().having(
          (error) => error.message,
          'message',
          contains('JSON'),
        ),
      ),
    );
  });

  test('非本机 HTTP 地址不会把密钥发出去', () async {
    await expectLater(
      AiProviderProbe().fetchModels(
        baseUrl: 'http://example.com/v1',
        apiKey: 'sk-test',
      ),
      throwsA(
        isA<AiProbeException>().having(
          (error) => error.message,
          'message',
          contains('HTTPS'),
        ),
      ),
    );
  });

  test('无法连接时给出网络与代理提示', () async {
    final port = server.port;
    await server.close(force: true);
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);

    await expectLater(
      AiProviderProbe().fetchModels(
        baseUrl: 'http://127.0.0.1:$port/v4',
        apiKey: 'sk-test',
      ),
      throwsA(
        isA<AiProbeException>().having(
          (error) => error.message,
          'message',
          contains('无法连接'),
        ),
      ),
    );
  });
}
