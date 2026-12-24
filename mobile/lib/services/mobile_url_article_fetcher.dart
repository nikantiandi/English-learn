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

class MobileUrlArticleFetcher {
  MobileUrlArticleFetcher({HttpClient Function()? httpClientFactory})
      : _httpClientFactory = httpClientFactory ?? _defaultClient;

  final HttpClient Function() _httpClientFactory;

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
    if (uri == null || !uri.hasScheme || uri.host.isEmpty) {
      throw const MobileArticleFetchException('请输入有效的文章网址（http/https）。');
    }

    final client = _httpClientFactory();
    try {
      final req = await client.getUrl(uri).timeout(const Duration(seconds: 15));
      req.headers.set(HttpHeaders.userAgentHeader, _userAgent);
      req.headers.set(
        HttpHeaders.acceptHeader,
        'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8',
      );
      req.headers.set(HttpHeaders.acceptLanguageHeader, 'en-US,en;q=0.9');
      req.headers.set(HttpHeaders.acceptEncodingHeader, 'gzip');
      final resp = await req.close().timeout(const Duration(seconds: 20));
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
        bytes.addAll(chunk);
        if (bytes.length > 4 * 1024 * 1024) break;
      }
      final body = decodeHtmlBytes(
        bytes,
        contentTypeHeader: resp.headers.value(HttpHeaders.contentTypeHeader),
      );
      return extractArticleFromHtml(body, uri);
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
