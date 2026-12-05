import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:html/dom.dart' as html_dom;
import 'package:html/parser.dart' as html;
import 'package:xml/xml.dart';

class ArticleFetchException implements Exception {
  const ArticleFetchException(this.message);

  final String message;

  @override
  String toString() => message;
}

class ArticleHttpResponse {
  const ArticleHttpResponse({
    required this.statusCode,
    required this.contentType,
    required this.body,
  });

  final int statusCode;
  final String contentType;
  final String body;
}

class FetchedArticle {
  const FetchedArticle({
    required this.title,
    required this.content,
    required this.sourceUrl,
    this.siteName,
    this.author,
    this.publishedAt,
    this.summary,
    this.warnings = const [],
  });

  final String title;
  final String content;
  final String sourceUrl;
  final String? siteName;
  final String? author;
  final DateTime? publishedAt;
  final String? summary;
  final List<String> warnings;
}

class FetchedFeedItem {
  const FetchedFeedItem({
    required this.title,
    required this.link,
    this.summary = '',
    this.publishedAt = '',
    this.author = '',
  });

  final String title;
  final String link;
  final String summary;
  final String publishedAt;
  final String author;
}

class FetchedFeed {
  const FetchedFeed({
    required this.title,
    required this.siteUrl,
    required this.items,
  });

  final String title;
  final String siteUrl;
  final List<FetchedFeedItem> items;
}

typedef ArticleHttpGetter = Future<ArticleHttpResponse> Function(Uri uri);

DateTime? tryParseFeedDate(String raw) {
  final value = raw.trim();
  if (value.isEmpty) return null;
  final direct = DateTime.tryParse(value);
  if (direct != null) return direct;
  try {
    return HttpDate.parse(value);
  } catch (_) {
    return null;
  }
}

class ArticleFetchService {
  // ignore: prefer_initializing_formals
  ArticleFetchService({
    ArticleHttpGetter? httpGet,
    this.timeout = const Duration(seconds: 15),
    this.proxyUrl,
  }) : _httpGet = httpGet; // ignore: prefer_initializing_formals

  final ArticleHttpGetter? _httpGet;
  final Duration timeout;
  String? proxyUrl;
  bool _directConnection = false;

  void configureProxy({String? proxyUrl, bool direct = false}) {
    this.proxyUrl = proxyUrl;
    _directConnection = direct;
  }

  String? proxyForUri(Uri uri) {
    final proxy = _validatedProxyUri();
    if (proxy == null) return _directConnection ? 'DIRECT' : null;
    return 'PROXY ${_proxyHost(proxy)}:${_proxyPort(proxy)}';
  }

  ({String username, String password})? get proxyCredentials {
    final proxy = _validatedProxyUri();
    if (proxy == null || proxy.userInfo.isEmpty) return null;
    final separator = proxy.userInfo.indexOf(':');
    final rawUsername = separator < 0
        ? proxy.userInfo
        : proxy.userInfo.substring(0, separator);
    final rawPassword = separator < 0
        ? ''
        : proxy.userInfo.substring(separator + 1);
    return (
      username: Uri.decodeComponent(rawUsername),
      password: Uri.decodeComponent(rawPassword),
    );
  }

  Uri? _validatedProxyUri() {
    if (_directConnection) return null;
    final raw = proxyUrl?.trim() ?? '';
    if (raw.isEmpty) return null;
    final proxy = Uri.tryParse(raw);
    if (proxy == null || proxy.host.isEmpty) {
      throw const ArticleFetchException('代理地址格式不正确，请检查网络设置。');
    }
    final scheme = proxy.scheme.toLowerCase();
    if (scheme == 'socks5' || scheme == 'socks5h') {
      throw const ArticleFetchException(
        'Dart 原生 HttpClient 不支持 SOCKS5 代理，请改用 HTTP / HTTPS 代理或关闭代理。',
      );
    }
    if (scheme != 'http' && scheme != 'https') {
      throw const ArticleFetchException(
        '仅支持 HTTP / HTTPS 代理；SOCKS5 代理暂不受 Dart 原生网络层支持。',
      );
    }
    return proxy;
  }

  String _proxyHost(Uri proxy) =>
      proxy.host.contains(':') ? '[${proxy.host}]' : proxy.host;

  int _proxyPort(Uri proxy) =>
      proxy.hasPort ? proxy.port : (proxy.scheme == 'https' ? 443 : 80);

  Future<FetchedArticle> fetchArticle(String rawUrl) async {
    final uri = normalizeArticleUrl(rawUrl);
    final response = await _get(uri);
    final contentType = response.contentType.toLowerCase();
    if (contentType.contains('text/html') ||
        contentType.contains('application/xhtml+xml')) {
      return parseArticleHtml(response.body, sourceUrl: uri.toString());
    }
    if (contentType.contains('text/plain')) {
      final content = _normalizePlainText(response.body);
      _ensureContentLength(content);
      return FetchedArticle(
        title: _titleFromUrl(uri),
        content: content,
        sourceUrl: uri.toString(),
      );
    }
    throw const ArticleFetchException('该链接不是可阅读的 HTML 或纯文本页面');
  }

  Future<FetchedFeed> fetchFeed(String rawUrl) async {
    final uri = normalizeArticleUrl(rawUrl);
    final response = await _get(uri);
    try {
      final document = XmlDocument.parse(response.body);
      final rssItems = document.findAllElements('item');
      final atomItems = document.findAllElements('entry');
      final itemElements = <XmlElement>[...rssItems, ...atomItems];
      if (itemElements.isEmpty) {
        throw const ArticleFetchException('订阅地址中没有找到文章条目');
      }
      final channel = document.findAllElements('channel').firstOrNull;
      final feedTitle =
          channel?.findElements('title').firstOrNull?.innerText.trim() ??
          document
              .findAllElements('feed')
              .firstOrNull
              ?.findElements('title')
              .firstOrNull
              ?.innerText
              .trim() ??
          _titleFromUrl(uri);
      final items = <FetchedFeedItem>[];
      for (final element in itemElements.take(50)) {
        final title =
            element.findElements('title').firstOrNull?.innerText.trim() ?? '';
        final link = _feedLink(element) ?? _feedLink(channel) ?? '';
        if (title.isEmpty || link.isEmpty) continue;
        items.add(
          FetchedFeedItem(
            title: title,
            link: link,
            summary: _feedSummary(element),
            publishedAt: _feedDate(element),
            author: _feedAuthor(element),
          ),
        );
      }
      if (items.isEmpty) {
        throw const ArticleFetchException('订阅地址中的文章缺少标题或链接');
      }
      return FetchedFeed(
        title: feedTitle.isEmpty ? _titleFromUrl(uri) : feedTitle,
        siteUrl: uri.toString(),
        items: items,
      );
    } on ArticleFetchException {
      rethrow;
    } catch (_) {
      throw const ArticleFetchException('无法解析该 RSS / Atom 订阅');
    }
  }

  Future<FetchedArticle> parseArticleHtml(
    String source, {
    required String sourceUrl,
  }) => Isolate.run(() => parseArticleHtmlSync(source, sourceUrl: sourceUrl));

  static FetchedArticle parseArticleHtmlSync(
    String source, {
    required String sourceUrl,
  }) {
    final document = html.parse(source);
    final title =
        _metaContent(document, 'og:title') ??
        _metaContent(document, 'twitter:title') ??
        document.querySelector('h1')?.text.trim() ??
        document.querySelector('title')?.text.trim() ??
        _titleFromUrl(Uri.parse(sourceUrl));
    final siteName = _metaContent(document, 'og:site_name');
    final root = _selectReadableRoot(document);
    if (root == null) {
      throw const ArticleFetchException('页面中没有可提取的正文');
    }
    final warnings = <String>[if (root == document.body) '未能定位文章正文容器，已从页面主体提取'];
    for (final element in root.querySelectorAll(_noiseSelector)) {
      element.remove();
    }
    final blocks = <String>[];
    for (final element in root.querySelectorAll(
      'h2, h3, h4, p, blockquote, li',
    )) {
      final text = _cleanText(element.text);
      if (text.length < 2 || _isNoiseBlock(element, text)) continue;
      final tag = element.localName;
      if (tag == 'h2' || tag == 'h3' || tag == 'h4') {
        final level = tag == 'h2'
            ? '##'
            : tag == 'h3'
            ? '###'
            : '####';
        blocks.add('$level $text');
      } else if (tag == 'blockquote') {
        blocks.add('> $text');
      } else {
        blocks.add(text);
      }
    }
    var content = _dedupeBlocks(blocks).join('\n\n');
    if (countReadableCharacters(content) < 200) {
      final fallback = _cleanText(root.text)
          .split(RegExp(r'[\n\r]+'))
          .map((line) => line.trim())
          .where((line) => line.length > 20)
          .join('\n\n');
      if (countReadableCharacters(fallback) >
          countReadableCharacters(content)) {
        content = fallback;
      }
    }
    content = _normalizePlainText(content);
    _ensureContentLength(content);
    if (countReadableCharacters(content) < 400) {
      warnings.add('正文较短，建议导入后检查是否完整');
    }
    final noiseMatches = RegExp(
      r'\b(subscribe|sign up|cookie|advertisement|sponsored)\b',
      caseSensitive: false,
    ).allMatches(content).length;
    if (noiseMatches >= 3) {
      warnings.add('正文可能包含订阅、广告或页面提示');
    }
    final author =
        _metaContent(document, 'author') ??
        document.querySelector('[rel="author"]')?.text.trim();
    final publishedRaw =
        _metaContent(document, 'article:published_time') ??
        _metaContent(document, 'datePublished') ??
        document.querySelector('time[datetime]')?.attributes['datetime'];
    final summary =
        _metaContent(document, 'og:description') ??
        _metaContent(document, 'description');
    return FetchedArticle(
      title: title.trim().isEmpty
          ? _titleFromUrl(Uri.parse(sourceUrl))
          : title.trim(),
      content: content,
      sourceUrl: sourceUrl,
      siteName: siteName,
      author: author == null || author.trim().isEmpty ? null : author.trim(),
      publishedAt: DateTime.tryParse(publishedRaw ?? ''),
      summary: summary == null || summary.trim().isEmpty
          ? null
          : summary.trim(),
      warnings: List<String>.unmodifiable(warnings),
    );
  }

  Future<ArticleHttpResponse> _get(Uri uri) async {
    try {
      final response = await (_httpGet ?? _defaultGet)(uri).timeout(timeout);
      if (response.statusCode != HttpStatus.ok) {
        throw ArticleFetchException('网站返回状态码 ${response.statusCode}');
      }
      return response;
    } on ArticleFetchException {
      rethrow;
    } on TimeoutException {
      throw const ArticleFetchException('抓取超时，请检查网络或稍后重试');
    } catch (_) {
      throw const ArticleFetchException('无法连接该网站，请检查链接和网络');
    }
  }

  Future<ArticleHttpResponse> _defaultGet(Uri uri) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    final proxy = proxyForUri(uri);
    if (proxy != null) {
      client.findProxy = (_) => proxy;
    }
    final credentials = proxyCredentials;
    final proxyUri = _validatedProxyUri();
    if (credentials != null && proxyUri != null) {
      client.addProxyCredentials(
        proxyUri.host,
        _proxyPort(proxyUri),
        '',
        HttpClientBasicCredentials(credentials.username, credentials.password),
      );
    }
    try {
      final request = await client.getUrl(uri);
      request.followRedirects = true;
      request.headers.set(
        HttpHeaders.userAgentHeader,
        'Mozilla/5.0 (Windows NT 10.0; Win64; x64) EnglishLearn/1.0',
      );
      request.headers.set(
        HttpHeaders.acceptHeader,
        'application/rss+xml, application/atom+xml, application/xml, '
        'text/xml, text/html, text/plain;q=0.9, */*;q=0.8',
      );
      final response = await request.close();
      final builder = BytesBuilder(copy: false);
      await for (final chunk in response) {
        builder.add(chunk);
        if (builder.length > 3 * 1024 * 1024) {
          await response.drain<void>();
          throw const ArticleFetchException('页面内容过大，无法导入');
        }
      }
      final bytes = builder.takeBytes();
      return ArticleHttpResponse(
        statusCode: response.statusCode,
        contentType: response.headers.contentType?.mimeType ?? '',
        body: decodeArticleBytes(
          bytes,
          contentType: response.headers.value(HttpHeaders.contentTypeHeader),
        ),
      );
    } finally {
      client.close(force: true);
    }
  }
}

const _noiseSelector =
    'script, style, noscript, nav, footer, header, aside, form, iframe, svg, '
    'button, input, select, textarea, [role="navigation"], [aria-hidden="true"]';

Uri normalizeArticleUrl(String rawUrl) {
  var value = rawUrl.trim();
  if (value.length >= 2 && value.startsWith('"') && value.endsWith('"')) {
    value = value.substring(1, value.length - 1).trim();
  }
  if (value.isEmpty) throw const ArticleFetchException('请输入文章或订阅链接');
  if (!value.startsWith('http://') && !value.startsWith('https://')) {
    value = 'https://$value';
  }
  final uri = Uri.tryParse(value);
  if (uri == null ||
      uri.host.isEmpty ||
      !['http', 'https'].contains(uri.scheme)) {
    throw const ArticleFetchException('链接格式不正确');
  }
  return uri;
}

html_dom.Element? _selectReadableRoot(html_dom.Document document) {
  final scored =
      <({html_dom.Element element, int score})>[
          for (final element in document.querySelectorAll(
            'article, main, body, div, section',
          ))
            (element: element, score: _rootScore(element)),
        ].where((candidate) => candidate.score > 0).toList(growable: false)
        ..sort((a, b) => b.score.compareTo(a.score));
  return scored.firstOrNull?.element;
}

int _rootScore(html_dom.Element element) {
  final blocks = element.querySelectorAll('p, h2, h3, h4, blockquote, li');
  if (blocks.isEmpty) return 0;
  final textLength = blocks.fold<int>(
    0,
    (sum, block) => sum + _cleanText(block.text).length,
  );
  if (textLength < 120) return 0;
  final linkLength = element
      .querySelectorAll('a')
      .fold<int>(0, (sum, link) => sum + _cleanText(link.text).length);
  final noiseLength = element
      .querySelectorAll(_noiseSelector)
      .fold<int>(0, (sum, noise) => sum + _cleanText(noise.text).length);
  final tagBonus = switch (element.localName) {
    'article' => 900,
    'main' => 500,
    'section' => 120,
    'div' => 60,
    _ => 0,
  };
  final linkPenalty = linkLength * 3;
  final noisePenalty = noiseLength * 2;
  final score =
      textLength + blocks.length * 45 + tagBonus - linkPenalty - noisePenalty;
  return score < 0 ? 0 : score;
}

bool _isNoiseBlock(html_dom.Element element, String text) {
  final linkLength = element
      .querySelectorAll('a')
      .fold<int>(0, (sum, link) => sum + _cleanText(link.text).length);
  if (text.length > 40 && linkLength / text.length > 0.68) return true;
  final normalized = text.toLowerCase();
  if (text.length < 320 &&
      RegExp(
        r'^(subscribe|sign up|read more|related articles|recommended|advertisement|share this|all rights reserved)',
      ).hasMatch(normalized)) {
    return true;
  }
  return false;
}

String? _metaContent(html_dom.Document document, String key) {
  final element =
      document.querySelector('meta[property="$key"]') ??
      document.querySelector('meta[name="$key"]');
  final content = element?.attributes['content']?.trim();
  return content == null || content.isEmpty ? null : content;
}

String _cleanText(String value) {
  return value.replaceAll(RegExp(r'\s+'), ' ').replaceAll('\u00a0', ' ').trim();
}

List<String> _dedupeBlocks(List<String> blocks) {
  final seen = <String>{};
  return [
    for (final block in blocks)
      if (block.isNotEmpty && seen.add(block)) block,
  ];
}

String _normalizePlainText(String value) {
  return value
      .replaceAll('\r\n', '\n')
      .replaceAll('\r', '\n')
      .replaceAll('\u00a0', ' ')
      .split('\n')
      .map((line) => line.replaceAll(RegExp(r'[ \t]+'), ' ').trim())
      .join('\n')
      .replaceAll(RegExp(r'\n{3,}'), '\n\n')
      .trim();
}

String decodeArticleBytes(List<int> bytes, {String? contentType}) {
  var charset = _charsetFromContentType(contentType);
  charset ??= _charsetFromHtmlMeta(bytes);
  final normalized = charset?.toLowerCase().replaceAll('_', '-') ?? '';
  if (normalized == 'latin1' ||
      normalized == 'latin-1' ||
      normalized == 'iso-8859-1' ||
      normalized == 'iso8859-1' ||
      normalized == 'windows-1252' ||
      normalized == 'cp1252' ||
      normalized == 'ascii' ||
      normalized == 'us-ascii') {
    return latin1.decode(bytes);
  }
  return utf8.decode(bytes, allowMalformed: true);
}

String? _charsetFromContentType(String? contentType) {
  if (contentType == null) return null;
  final match = RegExp(
    r'''charset\s*=\s*["']?([^;"'\s]+)''',
    caseSensitive: false,
  ).firstMatch(contentType);
  return match?.group(1);
}

String? _charsetFromHtmlMeta(List<int> bytes) {
  final limit = bytes.length < 8192 ? bytes.length : 8192;
  final prefix = latin1.decode(bytes.sublist(0, limit));
  final direct = RegExp(
    r'''<meta[^>]+charset\s*=\s*["']?\s*([a-zA-Z0-9._-]+)''',
    caseSensitive: false,
  ).firstMatch(prefix);
  if (direct != null) return direct.group(1);
  final content = RegExp(
    r'''<meta[^>]+content\s*=\s*["'][^"']*charset\s*=\s*([a-zA-Z0-9._-]+)''',
    caseSensitive: false,
  ).firstMatch(prefix);
  return content?.group(1);
}

int countReadableCharacters(String value) {
  return RegExp(r'[A-Za-z0-9]').allMatches(value).length;
}

void _ensureContentLength(String content) {
  if (countReadableCharacters(content) < 120) {
    throw const ArticleFetchException('正文过短或页面需要登录，暂时无法提取');
  }
}

String _titleFromUrl(Uri uri) {
  final segments = uri.pathSegments
      .where((segment) => segment.isNotEmpty)
      .toList();
  if (segments.isEmpty) return uri.host;
  final last = segments.last.replaceAll(
    RegExp(r'\.(html?|php|aspx)$', caseSensitive: false),
    '',
  );
  final decoded = Uri.decodeComponent(last)
      .replaceAll(RegExp(r'[-_]+'), ' ')
      .trim();
  return decoded.isEmpty ? uri.host : decoded;
}

String? _feedLink(XmlElement? element) {
  if (element == null) return null;
  for (final link in element.findElements('link')) {
    final href = link.getAttribute('href')?.trim();
    if (href != null && href.isNotEmpty) return href;
    final text = link.innerText.trim();
    if (text.isNotEmpty) return text;
  }
  return null;
}

String _feedSummary(XmlElement element) {
  final raw =
      element.findElements('description').firstOrNull?.innerText ??
      element.findElements('summary').firstOrNull?.innerText ??
      element.findElements('encoded').firstOrNull?.innerText ??
      element.findElements('content').firstOrNull?.innerText ??
      '';
  if (raw.trim().isEmpty) return '';
  return _cleanText(html.parse(raw).body?.text ?? raw);
}

String _feedDate(XmlElement element) {
  return element.findElements('pubDate').firstOrNull?.innerText.trim() ??
      element.findElements('published').firstOrNull?.innerText.trim() ??
      element.findElements('updated').firstOrNull?.innerText.trim() ??
      '';
}

String _feedAuthor(XmlElement element) {
  final creator = element.findElements('creator').firstOrNull?.innerText.trim();
  if (creator != null && creator.isNotEmpty) return creator;
  final author = element.findElements('author').firstOrNull;
  return author?.innerText.trim() ?? '';
}
