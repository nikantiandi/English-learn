import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:html/dom.dart' as html_dom;
import 'package:html/parser.dart' as html;
import 'package:xml/xml.dart';

import '../../models.dart' show ProxyMode;
import '../../services/app_http_client.dart';

class ArticleFetchException implements Exception {
  const ArticleFetchException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// 把非 200 的 HTTP 状态码转成面向用户、可操作的错误说明。
///
/// 403 / 429 在新闻站点上通常来自 WAF 反爬虫风控，提示中需给出可执行的排查动作，
/// 而不是只暴露裸状态码。
ArticleFetchException describeHttpStatusFailure(int statusCode) {
  return switch (statusCode) {
    401 || 402 => ArticleFetchException('该文章需要登录或订阅后才能访问（HTTP $statusCode）'),
    403 => const ArticleFetchException(
      '网站拒绝了本次访问（HTTP 403），可能触发了反爬虫风控。'
      '可切换网络或代理节点后重试，或用浏览器打开原文复制正文后粘贴导入',
    ),
    404 || 410 => ArticleFetchException('文章不存在或已被删除（HTTP $statusCode）'),
    429 => const ArticleFetchException('请求过于频繁（HTTP 429），请稍后再试'),
    451 => const ArticleFetchException('该内容在当前网络所在地区不可用（HTTP 451）'),
    >= 500 && <= 599 => ArticleFetchException('网站服务暂时不可用（HTTP $statusCode），请稍后重试'),
    _ => ArticleFetchException('网站返回状态码 $statusCode'),
  };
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
    this.listBased = false,
  });

  final String title;
  final String content;
  final String sourceUrl;
  final String? siteName;
  final String? author;
  final DateTime? publishedAt;
  final String? summary;
  final List<String> warnings;
  final bool listBased;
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

typedef HostLookup = Future<List<InternetAddress>> Function(String host);

bool isBlockedPrivateAddress(InternetAddress address) {
  final raw = address.rawAddress;
  if (address.type == InternetAddressType.IPv4 && raw.length == 4) {
    return _isBlockedIpv4Bytes(raw[0], raw[1], raw[2], raw[3]);
  }
  if (address.type == InternetAddressType.IPv6 && raw.length == 16) {
    final allZero = raw.every((b) => b == 0);
    if (allZero) return true; // ::
    final isLoopback =
        raw.sublist(0, 15).every((b) => b == 0) && raw[15] == 1;
    if (isLoopback) return true; // ::1
    // IPv4-mapped IPv6 ::ffff:a.b.c.d
    final isV4Mapped =
        raw.sublist(0, 10).every((b) => b == 0) &&
        raw[10] == 0xff &&
        raw[11] == 0xff;
    if (isV4Mapped) {
      return _isBlockedIpv4Bytes(raw[12], raw[13], raw[14], raw[15]);
    }
    final first = raw[0];
    if ((first & 0xfe) == 0xfc) return true; // fc00::/7 ULA
    if (first == 0xfe && (raw[1] & 0xc0) == 0x80) return true; // fe80::/10
    if (first == 0xff) return true; // ff00::/8 multicast
  }
  return false;
}

bool _isBlockedIpv4Bytes(int a, int b, int c, int d) {
  if (a == 0) return true; // 0.0.0.0/8
  if (a == 10) return true; // 10.0.0.0/8
  if (a == 100 && b >= 64 && b <= 127) return true; // 100.64.0.0/10 CGNAT
  if (a == 127) return true; // 127.0.0.0/8 loopback
  if (a == 169 && b == 254) return true; // 169.254.0.0/16 link-local/metadata
  if (a == 172 && b >= 16 && b <= 31) return true; // 172.16.0.0/12
  if (a == 192 && b == 168) return true; // 192.168.0.0/16
  if (a >= 224) return true; // multicast & reserved
  return false;
}

/// 桌面 Chrome 的 User-Agent。
///
/// 不再在末尾追加 `EnglishLearn/1.0` 之类的自定义产品标识：新闻站点的 WAF /
/// 反爬虫规则会把非浏览器 UA 直接判定为脚本流量并返回 403。
/// 主版本号需与 [buildArticleRequestHeaders] 中的 `sec-ch-ua` 保持一致。
const articleBrowserUserAgent =
    'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
    '(KHTML, like Gecko) Chrome/159.0.0.0 Safari/537.36';

const _secChUa =
    '"Chromium";v="159", "Not_A Brand";v="24", "Google Chrome";v="159"';
const _browserAcceptLanguage = 'en-US,en;q=0.9';
const _browserHtmlAccept =
    'text/html,application/xhtml+xml,application/xml;q=0.9,'
    'image/avif,image/webp,image/apng,*/*;q=0.8,'
    'application/signed-exchange;v=b3;q=0.7';
const _feedAccept =
    'application/rss+xml, application/atom+xml, application/xml;q=0.9, '
    'text/xml;q=0.8, */*;q=0.7';

/// 构造抓取文章正文或订阅源时发送的请求头。
///
/// - 文章正文按桌面浏览器地址栏导航的特征补齐 `Accept`、`Accept-Language`、
///   `Sec-Fetch-*`、`sec-ch-ua` 等头；`Accept` 必须以 `text/html` 开头，不能复用
///   订阅源优先的 `Accept`。
/// - 订阅源请求保留 RSS / Atom 的 `Accept`，便于服务端返回 XML 而不是网页。
/// - `Accept-Encoding` 只声明 `gzip`：Dart 的 [HttpClient] 仅自动解压 gzip，
///   声明 br / zstd 会导致响应体无法解码。
/// - [referer] 仅在同站重定向时传入；首次请求不带 Referer，与浏览器地址栏直接
///   打开链接的行为一致。
Map<String, String> buildArticleRequestHeaders({
  required bool forFeed,
  String? referer,
}) {
  final headers = <String, String>{
    HttpHeaders.userAgentHeader: articleBrowserUserAgent,
    HttpHeaders.acceptHeader: forFeed ? _feedAccept : _browserHtmlAccept,
    HttpHeaders.acceptLanguageHeader: _browserAcceptLanguage,
    HttpHeaders.acceptEncodingHeader: 'gzip',
  };
  if (forFeed) return headers;
  headers.addAll({
    'cache-control': 'max-age=0',
    'upgrade-insecure-requests': '1',
    'sec-fetch-dest': 'document',
    'sec-fetch-mode': 'navigate',
    'sec-fetch-site': 'none',
    'sec-fetch-user': '?1',
    'sec-ch-ua': _secChUa,
    'sec-ch-ua-mobile': '?0',
    'sec-ch-ua-platform': '"Windows"',
  });
  if (referer != null && referer.isNotEmpty) {
    headers[HttpHeaders.refererHeader] = referer;
  }
  return headers;
}

/// 计算重定向后下一跳请求应携带的 Referer，近似浏览器的
/// `strict-origin-when-cross-origin` 策略：同源保留完整地址，跨源只给 origin，
/// HTTPS 降级到 HTTP 时不带 Referer。
String? _refererForRedirect(Uri from, Uri to) {
  if (from.scheme == 'https' && to.scheme == 'http') return null;
  if (from.scheme == to.scheme && from.host == to.host) {
    return from.removeFragment().toString();
  }
  return '${from.scheme}://${from.host}/';
}

class ArticleFetchService {
  // ignore: prefer_initializing_formals
  ArticleFetchService({
    ArticleHttpGetter? httpGet,
    this.timeout = const Duration(seconds: 15),
    this.proxyUrl,
    this.allowPrivateHosts = false,
    HostLookup? hostLookup,
  }) : _httpGet = httpGet, // ignore: prefer_initializing_formals
       _hostLookup = hostLookup ?? InternetAddress.lookup;

  final ArticleHttpGetter? _httpGet;
  final Duration timeout;
  String? proxyUrl;
  final bool allowPrivateHosts;
  final HostLookup _hostLookup;
  bool _directConnection = false;
  bool _bypassCnDirect = true;
  static const _maxRedirects = 5;
  static const _maxResponseBytes = 3 * 1024 * 1024;

  void configureProxy({
    String? proxyUrl,
    bool direct = false,
    bool bypassCnDirect = true,
  }) {
    this.proxyUrl = proxyUrl;
    _directConnection = direct;
    _bypassCnDirect = bypassCnDirect;
  }

  String? proxyForUri(Uri uri) {
    if (isLocalHostName(uri.host)) return 'DIRECT';
    if (_directConnection) return 'DIRECT';
    if (_bypassCnDirect && isCnDirectHostName(uri.host)) return 'DIRECT';
    final proxy = _validatedProxyUri();
    if (proxy == null) {
      final systemDirective = resolveDartProxyDirective(
        uri,
        proxyMode: ProxyMode.system,
        bypassCnDirect: _bypassCnDirect,
      );
      return systemDirective == 'DIRECT' ? null : systemDirective;
    }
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
    final response = await _get(uri, forFeed: false);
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
    final response = await _get(uri, forFeed: true);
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
    _pruneNoiseContainers(root);
    final blocks = <String>[];
    var listBlocks = 0;
    const blockSelector = 'h2, h3, h4, p, blockquote, li';
    for (final element in root.querySelectorAll(blockSelector)) {
      final tag = element.localName;
      final hasNestedBlocks =
          (tag == 'blockquote' || tag == 'li') &&
          element.querySelector('h1, h2, h3, h4, p, blockquote, li') != null;
      final rawText = hasNestedBlocks
          ? _directInlineText(element)
          : element.text;
      final text = _cleanText(rawText);
      if (text.length < 2 || _isNoiseBlock(element, text)) continue;
      if (tag == 'li' || _hasAncestorTag(element, 'li', stopAt: root)) {
        listBlocks++;
      }
      if (tag == 'h2' || tag == 'h3' || tag == 'h4') {
        final level = tag == 'h2'
            ? '##'
            : tag == 'h3'
            ? '###'
            : '####';
        blocks.add('$level $text');
      } else if (tag == 'blockquote' ||
          _hasAncestorTag(element, 'blockquote', stopAt: root)) {
        blocks.add('> $text');
      } else {
        blocks.add(text);
      }
    }
    final deduped = _dedupeBlocks(blocks);
    while (deduped.isNotEmpty && _isHeadingBlock(deduped.last)) {
      deduped.removeLast();
    }
    var content = deduped.join('\n\n');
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
      listBased: listBlocks >= 3 && listBlocks * 2 > blocks.length,
    );
  }

  Future<void> validateTargetUri(Uri uri) async {
    final scheme = uri.scheme.toLowerCase();
    if (scheme != 'http' && scheme != 'https') {
      throw const ArticleFetchException('仅支持 http:// 或 https:// 链接');
    }
    if (allowPrivateHosts) return;
    final host = uri.host.trim().toLowerCase();
    if (host.isEmpty) {
      throw const ArticleFetchException('链接格式不正确');
    }
    if (host == 'localhost' ||
        host.endsWith('.localhost') ||
        host.endsWith('.local')) {
      throw const ArticleFetchException('不允许抓取本机或内网地址');
    }
    final parsedIp = InternetAddress.tryParse(host);
    if (parsedIp != null) {
      if (isBlockedPrivateAddress(parsedIp)) {
        throw const ArticleFetchException('不允许抓取本机或内网地址');
      }
      return;
    }
    // 走 HTTP/HTTPS 代理（含系统代理）时由代理端解析目标域名；
    // 本机 DNS 可能不可达或返回 Fake-IP（如 198.18.x.x / 127.0.0.1），跳过本机预解析。
    final proxyDirective = proxyForUri(uri);
    final usesProxy = proxyDirective != null && proxyDirective != 'DIRECT';
    if (usesProxy) return;

    final List<InternetAddress> addresses;
    try {
      addresses = await _hostLookup(host);
    } catch (_) {
      throw const ArticleFetchException('无法解析该网站域名');
    }
    if (addresses.isEmpty) {
      throw const ArticleFetchException('无法解析该网站域名');
    }
    for (final addr in addresses) {
      if (isBlockedPrivateAddress(addr)) {
        throw const ArticleFetchException('不允许抓取本机或内网地址');
      }
    }
  }

  Future<ArticleHttpResponse> _get(Uri uri, {required bool forFeed}) async {
    try {
      final response = _httpGet != null
          ? await _httpGet(uri).timeout(timeout)
          : await _defaultGet(uri, forFeed: forFeed);
      if (response.statusCode != HttpStatus.ok) {
        throw describeHttpStatusFailure(response.statusCode);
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

  Future<ArticleHttpResponse> _defaultGet(
    Uri uri, {
    required bool forFeed,
  }) async {
    final deadline = DateTime.now().add(timeout);
    Duration remaining() {
      final left = deadline.difference(DateTime.now());
      if (left <= Duration.zero) {
        throw TimeoutException('article fetch timed out');
      }
      return left;
    }

    final client = HttpClient()
      ..connectionTimeout = timeout < const Duration(seconds: 8)
          ? timeout
          : const Duration(seconds: 8);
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
      var current = uri;
      String? referer;
      HttpClientResponse? response;
      for (var hop = 0; hop <= _maxRedirects; hop++) {
        await validateTargetUri(current).timeout(remaining());
        final request = await client.getUrl(current).timeout(remaining());
        request.followRedirects = false;
        final headers = buildArticleRequestHeaders(
          forFeed: forFeed,
          referer: referer,
        );
        headers.forEach(request.headers.set);
        final res = await request.close().timeout(remaining());
        final isRedirect =
            res.statusCode == HttpStatus.movedPermanently ||
            res.statusCode == HttpStatus.found ||
            res.statusCode == HttpStatus.seeOther ||
            res.statusCode == HttpStatus.temporaryRedirect ||
            res.statusCode == HttpStatus.permanentRedirect;
        if (isRedirect) {
          final location = res.headers.value(HttpHeaders.locationHeader);
          await res.drain<void>().timeout(remaining());
          if (location == null || location.trim().isEmpty) {
            throw const ArticleFetchException('网站返回了无效的重定向地址');
          }
          if (hop == _maxRedirects) {
            throw const ArticleFetchException('网站重定向次数过多');
          }
          final next = current.resolve(location.trim());
          referer = _refererForRedirect(current, next);
          current = next;
          continue;
        }
        response = res;
        break;
      }

      if (response == null) {
        throw const ArticleFetchException('网站重定向次数过多');
      }

      final builder = BytesBuilder(copy: false);
      await for (final chunk in response.timeout(remaining())) {
        builder.add(chunk);
        if (builder.length > _maxResponseBytes) {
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
    'button, input, select, textarea, '
    '[role="navigation"], [role="complementary"], [role="contentinfo"], '
    '[role="banner"], [role="search"], [aria-hidden="true"], '
    '[data-gu-name="submeta"], [data-component="submeta"], '
    '[data-component="tags"], [data-component="tag-list"], '
    '[data-component="topic-list"], [data-component="related-topics"], '
    '[data-testid="tags"], [data-testid="tag-list"], '
    '[data-testid="topic-list"], [data-testid="related-topics"], '
    '[data-testid="social-share"]';

final _noiseContainerTokenPattern = RegExp(
  r'(?:^|[\s_-])(?:submeta|tag-list|tags-list|topic-list|topics-list|'
  r'article-tags?|post-tags?|entry-tags?|related-topics?|related-articles?|'
  r'related-stories|related-posts?|related-content|share-buttons?|'
  r'social-share|breadcrumbs?|newsletter-signup)(?:$|[\s_-])',
  caseSensitive: false,
);

final _noiseAriaLabelPattern = RegExp(
  r'^(?:explore more on these topics|related topics?|topics?|tags?|'
  r'related articles?|related stories|share(?: this)?|breadcrumbs?)$',
  caseSensitive: false,
);

final _nonMeaningfulChars = RegExp(r'[\s,.;:·•|/\-#—–()\[\]<>]+');

void _pruneNoiseContainers(html_dom.Element root) {
  for (final element in root.querySelectorAll('div, section, ul, ol')) {
    if (element.parent == null) continue;
    final className = element.attributes['class'] ?? '';
    final id = element.attributes['id'] ?? '';
    final ariaLabel = _cleanText(element.attributes['aria-label'] ?? '');
    if ((className.isNotEmpty &&
            _noiseContainerTokenPattern.hasMatch(className)) ||
        (id.isNotEmpty && _noiseContainerTokenPattern.hasMatch(id)) ||
        (ariaLabel.isNotEmpty && _noiseAriaLabelPattern.hasMatch(ariaLabel))) {
      element.remove();
    }
  }
  for (final list in root.querySelectorAll('ul, ol')) {
    if (list.parent == null) continue;
    final items = list
        .querySelectorAll('li')
        .where((item) => _cleanText(item.text).isNotEmpty)
        .toList(growable: false);
    if (items.length < 2) continue;
    final linkOnlyCount = items.where((item) {
      final itemText = _cleanText(item.text);
      return _linkMeaningfulRatio(item, itemText) >= 0.75;
    }).length;
    if (linkOnlyCount / items.length >= 0.75) {
      list.remove();
    }
  }
}

double _linkMeaningfulRatio(html_dom.Element element, String text) {
  final meaningfulText = text.replaceAll(_nonMeaningfulChars, '');
  if (meaningfulText.isEmpty) return 0;
  final meaningfulLinkLength = element
      .querySelectorAll('a')
      .fold<int>(
        0,
        (sum, link) =>
            sum +
            _cleanText(link.text).replaceAll(_nonMeaningfulChars, '').length,
      );
  return meaningfulLinkLength / meaningfulText.length;
}

bool _isHeadingBlock(String block) =>
    block.startsWith('## ') ||
    block.startsWith('### ') ||
    block.startsWith('#### ');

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
  final meaningfulRatio = _linkMeaningfulRatio(element, text);
  final tag = element.localName;
  if (tag == 'li' && meaningfulRatio >= 0.85) return true;
  if (tag == 'p' &&
      text.length <= 40 &&
      meaningfulRatio >= 0.9 &&
      !RegExp(r'[.!?。！？]$').hasMatch(text)) {
    return true;
  }
  final normalized = text.toLowerCase();
  if (text.length < 320 &&
      RegExp(
        r'^(?:subscribe|sign up|read more|explore more on these topics|'
        r'more on this story|related (?:articles|topics|stories|content|posts)|'
        r'recommended|most (?:viewed|popular|read)|advertisement|'
        r'share this|follow us|all rights reserved)\b',
      ).hasMatch(normalized)) {
    return true;
  }
  if (text.length <= 24 &&
      RegExp(r'^(?:topics?|tags?|categories|share)\s*:?$').hasMatch(
        normalized,
      )) {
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

const _nestedBlockTags = {
  'h1',
  'h2',
  'h3',
  'h4',
  'p',
  'blockquote',
  'li',
  'ul',
  'ol',
};

bool _hasAncestorTag(
  html_dom.Element element,
  String tagName, {
  required html_dom.Element stopAt,
}) {
  var current = element.parent;
  while (current != null && current != stopAt) {
    if (current.localName == tagName) return true;
    current = current.parent;
  }
  return false;
}

String _directInlineText(html_dom.Element element) {
  final buffer = StringBuffer();
  for (final node in element.nodes) {
    if (node is html_dom.Element) {
      final tag = node.localName;
      if (tag != null && _nestedBlockTags.contains(tag)) continue;
      if (node.querySelector('h1, h2, h3, h4, p, blockquote, li') != null) {
        continue;
      }
      buffer.write(node.text);
    } else {
      buffer.write(node.text ?? '');
    }
  }
  return buffer.toString();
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
