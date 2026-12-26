import 'dart:convert';
import 'dart:io';

import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html_parser;

class MobileArticleFetchException implements Exception {
  const MobileArticleFetchException(this.message);

  final String message;

  @override
  String toString() => message;
}

class FetchedMobileArticle {
  const FetchedMobileArticle({
    required this.title,
    required this.content,
    required this.sourceUrl,
    this.siteName = '',
    this.author = '',
    this.summary = '',
  });

  final String title;
  final String content;
  final String sourceUrl;
  final String siteName;
  final String author;
  final String summary;

  int get wordCount =>
      content.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length;
}

typedef MobileHostLookup = Future<List<InternetAddress>> Function(String host);

bool isBlockedMobilePrivateAddress(InternetAddress address) {
  final raw = address.rawAddress;
  if (address.type == InternetAddressType.IPv4 && raw.length == 4) {
    return _isBlockedIpv4Bytes(raw[0], raw[1], raw[2], raw[3]);
  }
  if (address.type == InternetAddressType.IPv6 && raw.length == 16) {
    if (raw.every((b) => b == 0)) return true; // ::
    if (raw.sublist(0, 15).every((b) => b == 0) && raw[15] == 1) {
      return true; // ::1
    }
    final isV4Mapped = raw.sublist(0, 10).every((b) => b == 0) &&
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
  if (a == 0) return true;
  if (a == 10) return true;
  if (a == 100 && b >= 64 && b <= 127) return true;
  if (a == 127) return true;
  if (a == 169 && b == 254) return true;
  if (a == 172 && b >= 16 && b <= 31) return true;
  if (a == 192 && b == 168) return true;
  if (a >= 224) return true;
  return false;
}

class MobileUrlArticleFetcher {
  MobileUrlArticleFetcher({
    HttpClient Function()? httpClientFactory,
    MobileHostLookup? hostLookup,
  })  : _httpClientFactory = httpClientFactory ?? _defaultClient,
        _hostLookup = hostLookup ?? InternetAddress.lookup;

  final HttpClient Function() _httpClientFactory;
  final MobileHostLookup _hostLookup;

  static const _maxRedirects = 5;
  static const _maxResponseBytes = 4 * 1024 * 1024;

  static const _userAgent =
      'Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/130.0.0.0 Mobile Safari/537.36';

  static HttpClient _defaultClient() {
    return HttpClient()
      ..connectionTimeout = const Duration(seconds: 15)
      ..idleTimeout = const Duration(seconds: 15);
  }

  Future<FetchedMobileArticle> fetchArticle(String rawUrl) async {
    final trimmed = rawUrl.trim();
    final uri = Uri.tryParse(
      trimmed.startsWith('http://') || trimmed.startsWith('https://')
          ? trimmed
          : 'https://$trimmed',
    );
    if (uri == null ||
        (uri.scheme != 'http' && uri.scheme != 'https') ||
        uri.host.isEmpty) {
      throw const MobileArticleFetchException('请输入有效的文章网址（http/https）。');
    }

    final client = _httpClientFactory();
    try {
      var current = uri;
      HttpClientResponse? resp;
      for (var hop = 0; hop <= _maxRedirects; hop++) {
        if (current.scheme != 'http' && current.scheme != 'https') {
          throw const MobileArticleFetchException('仅支持 http/https 文章链接。');
        }
        if (current.userInfo.isNotEmpty) {
          throw const MobileArticleFetchException('文章网址不允许包含用户名或密码信息。');
        }
        await _assertPublicHost(current);
        final req =
            await client.getUrl(current).timeout(const Duration(seconds: 15));
        req.followRedirects = false;
        req.headers.set(HttpHeaders.userAgentHeader, _userAgent);
        req.headers.set(
          HttpHeaders.acceptHeader,
          'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8',
        );
        req.headers.set(HttpHeaders.acceptLanguageHeader, 'en-US,en;q=0.9');
        req.headers.set(HttpHeaders.acceptEncodingHeader, 'gzip');
        final candidate =
            await req.close().timeout(const Duration(seconds: 20));
        if (_isRedirectStatus(candidate.statusCode)) {
          final location = candidate.headers.value(HttpHeaders.locationHeader);
          await candidate.drain<void>();
          if (location == null || location.trim().isEmpty) {
            throw const MobileArticleFetchException('目标网站返回了无效的重定向响应。');
          }
          if (hop == _maxRedirects) {
            throw const MobileArticleFetchException('目标网站重定向次数过多，已停止抓取。');
          }
          current = current.resolve(location.trim());
          continue;
        }
        resp = candidate;
        break;
      }
      if (resp == null) {
        throw const MobileArticleFetchException('目标网站重定向次数过多，已停止抓取。');
      }
      if (resp.statusCode == 403) {
        throw const MobileArticleFetchException(
          '目标网站拒绝访问（HTTP 403，反爬虫限制），建议在手机浏览器打开后复制正文，切换到「粘贴文本」导入。',
        );
      }
      if (resp.statusCode == 404 || resp.statusCode == 410) {
        throw MobileArticleFetchException('文章不存在或已删除（HTTP ${resp.statusCode}）。');
      }
      if (resp.statusCode == 429) {
        throw const MobileArticleFetchException('请求过于频繁（HTTP 429），请稍后再试。');
      }
      if (resp.statusCode < 200 || resp.statusCode >= 300) {
        throw MobileArticleFetchException('抓取失败（HTTP ${resp.statusCode}）。');
      }

      final bytes = <int>[];
      await for (final chunk in resp.timeout(const Duration(seconds: 20))) {
        if (bytes.length + chunk.length > _maxResponseBytes) {
          throw const MobileArticleFetchException('目标网页内容超过 4MB 上限，已中止抓取。');
        }
        bytes.addAll(chunk);
      }
      final body = decodeHtmlBytes(
        bytes,
        contentTypeHeader: resp.headers.value(HttpHeaders.contentTypeHeader),
      );
      return extractArticleFromHtml(body, current);
    } on MobileArticleFetchException {
      rethrow;
    } on SocketException catch (e) {
      throw MobileArticleFetchException('无法连接目标网站（${e.message}），请检查手机网络或代理。');
    } catch (e) {
      throw MobileArticleFetchException('网页抓取失败：$e');
    } finally {
      client.close(force: true);
    }
  }

  bool _isRedirectStatus(int statusCode) =>
      statusCode == HttpStatus.movedPermanently ||
      statusCode == HttpStatus.found ||
      statusCode == HttpStatus.seeOther ||
      statusCode == HttpStatus.temporaryRedirect ||
      statusCode == HttpStatus.permanentRedirect;

  Future<void> _assertPublicHost(Uri uri) async {
    final host = uri.host.trim().toLowerCase();
    if (host.isEmpty ||
        host == 'localhost' ||
        host.endsWith('.localhost') ||
        host.endsWith('.local')) {
      throw const MobileArticleFetchException('不允许抓取本机或局域网地址。');
    }
    final literal = InternetAddress.tryParse(host);
    if (literal != null) {
      if (isBlockedMobilePrivateAddress(literal)) {
        throw const MobileArticleFetchException('不允许抓取本机或内网 IP 地址。');
      }
      return;
    }
    final List<InternetAddress> resolved;
    try {
      resolved = await _hostLookup(host).timeout(const Duration(seconds: 10));
    } catch (_) {
      throw MobileArticleFetchException('无法解析目标域名：$host');
    }
    if (resolved.isEmpty) {
      throw MobileArticleFetchException('无法解析目标域名：$host');
    }
    for (final addr in resolved) {
      if (isBlockedMobilePrivateAddress(addr)) {
        throw const MobileArticleFetchException('目标域名解析到内网或保留地址，已拒绝抓取。');
      }
    }
  }

  String decodeHtmlBytes(List<int> bytes, {String? contentTypeHeader}) {
    String? detectCharset(String? raw) {
      if (raw == null) return null;
      final m = RegExp(
        r'''charset\s*=\s*["']?([A-Za-z0-9._-]+)''',
        caseSensitive: false,
      ).firstMatch(raw);
      return m?.group(1)?.toLowerCase();
    }

    var charset = detectCharset(contentTypeHeader);
    if (charset == null && bytes.isNotEmpty) {
      final headLen = bytes.length < 4096 ? bytes.length : 4096;
      final asciiHead = latin1.decode(bytes.sublist(0, headLen));
      charset = detectCharset(asciiHead);
    }
    if (charset == 'iso-8859-1' ||
        charset == 'latin1' ||
        charset == 'latin-1' ||
        charset == 'windows-1252' ||
        charset == 'cp1252') {
      return latin1.decode(bytes);
    }
    return utf8.decode(bytes, allowMalformed: true);
  }

  FetchedMobileArticle extractArticleFromHtml(String htmlText, Uri sourceUri) {
    final doc = html_parser.parse(htmlText);

    // Extract metadata before pruning DOM
    String metaContent(List<String> selectors) {
      for (final sel in selectors) {
        final el = doc.querySelector(sel);
        final val = el?.attributes['content']?.trim() ?? '';
        if (val.isNotEmpty) return val;
      }
      return '';
    }

    final siteName = metaContent([
      'meta[property="og:site_name"]',
      'meta[name="application-name"]',
    ]);
    final author = metaContent([
      'meta[name="author"]',
      'meta[property="article:author"]',
    ]);
    final summary = metaContent([
      'meta[property="og:description"]',
      'meta[name="description"]',
    ]);

    var title = doc.querySelector('article h1')?.text.trim() ??
        doc.querySelector('main h1')?.text.trim() ??
        doc.querySelector('h1')?.text.trim() ??
        metaContent(['meta[property="og:title"]', 'meta[name="twitter:title"]']);
    if (title.isEmpty) {
      title = doc.querySelector('title')?.text.trim() ?? sourceUri.host;
    }
    title = title.replaceAll(RegExp(r'\s+'), ' ').trim();

    // Strip non-content elements
    for (final el in doc.querySelectorAll(
      'script, style, noscript, svg, iframe, nav, header, footer, aside, form, button',
    )) {
      el.remove();
    }

    final dom.Element? container = doc.querySelector('article') ??
        doc.querySelector('main') ??
        doc.querySelector('[role="main"]') ??
        doc.body;

    final blocks = <String>[];
    if (container != null) {
      final nodes = container.querySelectorAll('h2, h3, h4, p, blockquote, li');
      bool hasAncestorInSet(dom.Element node, Set<String> tags) {
        var parent = node.parent;
        while (parent != null && parent != container) {
          final tag = parent.localName?.toLowerCase();
          if (tag != null && tags.contains(tag)) return true;
          parent = parent.parent;
        }
        return false;
      }

      for (final node in nodes) {
        final tag = node.localName?.toLowerCase() ?? '';
        // Avoid duplicating <p> nested inside <blockquote> or <li>
        if (tag == 'p' && hasAncestorInSet(node, const {'blockquote', 'li'})) {
          continue;
        }
        final text = node.text.replaceAll(RegExp(r'\s+'), ' ').trim();
        if (text.isEmpty) continue;
        if (tag == 'h2' || tag == 'h3' || tag == 'h4') {
          if (text.length >= 3 && text != title) {
            final hashes = tag == 'h2' ? '##' : (tag == 'h3' ? '###' : '####');
            blocks.add('$hashes $text');
          }
        } else if (tag == 'blockquote') {
          if (text.length >= 15) {
            blocks.add('> $text');
          }
        } else if (tag == 'li') {
          if (text.length >= 15) {
            blocks.add('- $text');
          }
        } else if (tag == 'p') {
          if (text.length >= 15) {
            blocks.add(text);
          }
        }
      }
      if (blocks.isEmpty) {
        final fallback = container.text
            .split(RegExp(r'\n+'))
            .map((s) => s.replaceAll(RegExp(r'\s+'), ' ').trim())
            .where((s) => s.length >= 20);
        blocks.addAll(fallback);
      }
    }

    final content = blocks.join('\n\n').trim();
    if (content.isEmpty) {
      throw const MobileArticleFetchException(
        '未能从该网页提取到有效正文段落，建议复制正文后用「粘贴文本」导入。',
      );
    }

    return FetchedMobileArticle(
      title: title.isEmpty ? sourceUri.host : title,
      content: content,
      sourceUrl: sourceUri.toString(),
      siteName: siteName.isNotEmpty ? siteName : sourceUri.host,
      author: author,
      summary: summary,
    );
  }
}
