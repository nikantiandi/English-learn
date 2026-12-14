import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// 一次对话连通性探测的结果。
class AiChatProbeResult {
  const AiChatProbeResult({required this.latency, required this.reply});

  final Duration latency;

  /// 模型返回的文本，可能为空（部分推理模型只回推理内容）。
  final String reply;

  String get latencyLabel => formatProbeLatency(latency);
}

/// 探测失败时抛出，[message] 已经是可以直接展示给用户的中文说明。
class AiProbeException implements Exception {
  AiProbeException(
    this.message, {
    this.statusCode,
    this.modelsUnsupported = false,
  });

  final String message;
  final int? statusCode;

  /// 服务没有模型列表接口（通常是 404），此时应提示手动填写模型名。
  final bool modelsUnsupported;

  @override
  String toString() => message;
}

String formatProbeLatency(Duration duration) {
  final ms = duration.inMilliseconds;
  if (ms < 1000) return '$ms ms';
  return '${(ms / 1000).toStringAsFixed(1)} s';
}

/// 直接和模型服务通信的轻量探测器：拉取模型列表、发送一次最小对话。
///
/// 所有请求都遵循 OpenAI 兼容约定：
/// - `GET  {base}/models`
/// - `POST {base}/chat/completions`
///
/// 其中 `{base}` 允许已经包含 `/chat/completions`，也允许以 `/` 结尾。
class AiProviderProbe {
  AiProviderProbe({
    Future<HttpClient> Function()? clientFactory,
    this.timeout = const Duration(seconds: 20),
  }) : _clientFactory = clientFactory ?? _defaultClientFactory;

  final Future<HttpClient> Function() _clientFactory;
  final Duration timeout;

  static Future<HttpClient> _defaultClientFactory() async {
    return HttpClient()..connectionTimeout = const Duration(seconds: 15);
  }

  /// 读取服务端可用的模型 ID，已去重并按字母排序。
  Future<List<String>> fetchModels({
    required String baseUrl,
    String? apiKey,
  }) async {
    final uri = _modelsUri(baseUrl);
    final decoded = await _sendJson('GET', uri, apiKey: apiKey);
    return _parseModels(decoded);
  }

  /// 用当前模型发送一句 `ping`，确认地址、密钥和模型名都能用。
  Future<AiChatProbeResult> testChat({
    required String baseUrl,
    required String model,
    String? apiKey,
  }) async {
    final name = model.trim();
    if (name.isEmpty) {
      throw AiProbeException('请先填写或选择一个模型名。');
    }
    final uri = _chatUri(baseUrl);
    final stopwatch = Stopwatch()..start();
    final decoded = await _sendJson(
      'POST',
      uri,
      apiKey: apiKey,
      payload: <String, dynamic>{
        'model': name,
        'messages': <Map<String, String>>[
          <String, String>{'role': 'user', 'content': 'ping'},
        ],
        'stream': false,
      },
    );
    stopwatch.stop();
    return AiChatProbeResult(
      latency: stopwatch.elapsed,
      reply: _parseChatReply(decoded),
    );
  }

  Uri _chatUri(String baseUrl) {
    final base = baseUrl.trim().replaceAll(RegExp(r'/+$'), '');
    if (base.isEmpty) {
      throw AiProbeException('接口地址不能为空。');
    }
    final endpoint = base.endsWith('/chat/completions')
        ? base
        : '$base/chat/completions';
    return _parseHttpUri(endpoint, '接口地址需要以 http:// 或 https:// 开头。');
  }

  Uri _modelsUri(String baseUrl) {
    var base = baseUrl.trim().replaceAll(RegExp(r'/+$'), '');
    if (base.endsWith('/chat/completions')) {
      base = base.substring(0, base.length - '/chat/completions'.length);
    }
    if (base.isEmpty) {
      throw AiProbeException('接口地址不能为空。');
    }
    return _parseHttpUri('$base/models', '接口地址需要以 http:// 或 https:// 开头。');
  }

  Uri _parseHttpUri(String value, String errorMessage) {
    final uri = Uri.tryParse(value);
    if (uri == null ||
        (uri.scheme != 'http' && uri.scheme != 'https') ||
        uri.host.isEmpty) {
      throw AiProbeException(errorMessage);
    }
    return uri;
  }

  Future<dynamic> _sendJson(
    String method,
    Uri uri, {
    String? apiKey,
    Map<String, dynamic>? payload,
  }) async {
    final key = apiKey?.trim() ?? '';
    if (key.isNotEmpty && uri.scheme != 'https' && !_isLocalHost(uri.host)) {
      throw AiProbeException('非本机服务必须使用 HTTPS，避免 API Key 明文传输。');
    }
    HttpClient? client;
    try {
      client = await _clientFactory();
      final request = method == 'GET'
          ? await client.getUrl(uri)
          : await client.postUrl(uri);
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');
      if (key.isNotEmpty) {
        request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $key');
      }
      if (payload != null) {
        final bytes = utf8.encode(jsonEncode(payload));
        request.headers.contentType = ContentType(
          'application',
          'json',
          charset: 'utf-8',
        );
        request.headers.contentLength = bytes.length;
        request.add(bytes);
      }
      final response = await request.close().timeout(timeout);
      final text = await response
          .transform(const Utf8Decoder(allowMalformed: true))
          .join()
          .timeout(timeout);
      final status = response.statusCode;
      final decoded = _decodeJson(text);

      if (status < 200 || status >= 300) {
        throw _statusError(status, decoded, key);
      }
      if (_hasErrorPayload(decoded)) {
        throw AiProbeException(
          _scrub('服务返回错误：${_serverMessage(decoded) ?? '未知原因'}', key),
          statusCode: status,
        );
      }
      if (decoded == null) {
        throw AiProbeException('服务返回的内容不是有效 JSON，接口地址可能指向了网页或代理页。');
      }
      return decoded;
    } on AiProbeException {
      rethrow;
    } on TimeoutException {
      throw AiProbeException('连接超时（${timeout.inSeconds} 秒），请检查网络或代理设置。');
    } on SocketException {
      throw AiProbeException('无法连接到 ${uri.host}，请检查接口地址、网络或代理设置。');
    } on HandshakeException {
      throw AiProbeException('HTTPS 证书校验失败，请检查接口地址或网络代理。');
    } on HttpException {
      throw AiProbeException('请求没有正常完成，请稍后重试。');
    } finally {
      client?.close(force: true);
    }
  }

  bool _isLocalHost(String host) {
    final value = host.trim().toLowerCase();
    return value == 'localhost' ||
        value == '127.0.0.1' ||
        value == '::1' ||
        value.endsWith('.localhost');
  }

  dynamic _decodeJson(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return null;
    try {
      return jsonDecode(trimmed);
    } on FormatException {
      return null;
    }
  }

  bool _hasErrorPayload(dynamic decoded) {
    if (decoded is! Map) return false;
    final error = decoded['error'];
    if (error == null) return false;
    if (error is String) return error.trim().isNotEmpty;
    if (error is Map) return _serverMessage(decoded) != null;
    return true;
  }

  AiProbeException _statusError(int status, dynamic decoded, String apiKey) {
    final server = _serverMessage(decoded);
    final suffix = server == null ? '' : '：$server';
    final message = switch (status) {
      400 => '请求被拒绝$suffix。请检查模型名和接口地址是否匹配。',
      401 => 'API Key 无效或已过期$suffix。请重新粘贴密钥。',
      403 => '这个密钥没有访问权限$suffix。请确认账号已开通该模型。',
      404 => '接口地址不存在$suffix。请确认地址完整（部分服务需要以 /v1 结尾），或该服务不提供这个接口。',
      408 => '服务端等待超时，请稍后重试。',
      429 => '请求过于频繁或额度已用尽$suffix。',
      >= 500 => '模型服务出错了（HTTP $status）$suffix，请稍后再试。',
      _ => '请求失败（HTTP $status）$suffix。',
    };
    return AiProbeException(
      _scrub(message, apiKey),
      statusCode: status,
      modelsUnsupported: status == 404,
    );
  }

  String? _serverMessage(dynamic decoded) {
    if (decoded is! Map) return null;
    final error = decoded['error'];
    if (error is Map) {
      for (final key in const ['message', 'msg', 'detail']) {
        final value = error[key];
        if (value is String && value.trim().isNotEmpty) {
          return _shorten(value);
        }
      }
    }
    if (error is String && error.trim().isNotEmpty) return _shorten(error);
    for (final key in const ['message', 'msg', 'detail']) {
      final value = decoded[key];
      if (value is String && value.trim().isNotEmpty) return _shorten(value);
    }
    return null;
  }

  String _shorten(String raw) {
    final value = raw.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (value.length <= 160) return value;
    return '${value.substring(0, 157)}…';
  }

  String _scrub(String text, String apiKey) {
    var result = text;
    if (apiKey.isNotEmpty) result = result.replaceAll(apiKey, '***');
    return result.replaceAll(RegExp(r'sk-[A-Za-z0-9_\-]{4,}'), 'sk-***');
  }

  List<String> _parseModels(dynamic decoded) {
    final items = <dynamic>[];
    if (decoded is List) items.addAll(decoded);
    if (decoded is Map) {
      for (final key in const ['data', 'models', 'model_list']) {
        final value = decoded[key];
        if (value is List) {
          items.addAll(value);
          break;
        }
      }
    }
    final ids = <String>{};
    for (final item in items) {
      if (item is String) {
        final id = item.trim();
        if (id.isNotEmpty) ids.add(id);
        continue;
      }
      if (item is! Map) continue;
      for (final key in const ['id', 'name', 'model']) {
        final value = item[key];
        if (value is String && value.trim().isNotEmpty) {
          ids.add(value.trim());
          break;
        }
      }
    }
    final list = ids.toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return list;
  }

  String _parseChatReply(dynamic decoded) {
    if (decoded is Map) {
      final choices = decoded['choices'];
      if (choices is List && choices.isNotEmpty) {
        final first = choices.first;
        if (first is Map) {
          final message = first['message'];
          if (message is Map) {
            final content = message['content'];
            if (content is String) return content.trim();
            if (content is List) {
              final parts = <String>[];
              for (final part in content) {
                if (part is Map && part['text'] is String) {
                  parts.add(part['text'] as String);
                }
              }
              return parts.join().trim();
            }
          }
          final text = first['text'];
          if (text is String) return text.trim();
        }
        return '';
      }
      final output = decoded['output_text'];
      if (output is String) return output.trim();
    }
    throw AiProbeException(
      '模型已响应，但返回格式无法识别；请确认这是 OpenAI 兼容的 /chat/completions 接口。',
    );
  }
}
