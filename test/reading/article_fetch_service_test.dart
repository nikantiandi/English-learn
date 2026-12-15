import 'dart:convert';
import 'dart:io';

import 'package:bilisub_studio/reading/services/article_fetch_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('自动补全 https 并拒绝空链接', () {
    expect(
      normalizeArticleUrl('example.com/article').toString(),
      'https://example.com/article',
    );
    expect(
      () => normalizeArticleUrl(''),
      throwsA(isA<ArticleFetchException>()),
    );
  });

  test('从 HTML 提取标题、正文并移除导航和脚本', () async {
    final service = ArticleFetchService();
    final article = await service.parseArticleHtml(
      '''<html><head><title>Fallback title</title>
      <meta property="og:title" content="A Better Title">
      <meta name="author" content="Jane Doe">
      <meta property="article:published_time" content="2026-12-04T09:00:00Z">
      <meta name="description" content="A useful summary for the article."></head><body>
      <nav>Home About Contact</nav><article>
      <h1>A Better Title</h1>
      <p>This is the first long paragraph with enough readable content to pass the extraction threshold. It explains the main idea clearly and naturally.</p>
      <p>This is the second long paragraph with additional context and details. It should remain in the imported article body for the reader.</p>
      <script>alert('noise')</script></article></body></html>''',
      sourceUrl: 'https://example.com/article',
    );
    expect(article.title, 'A Better Title');
    expect(article.author, 'Jane Doe');
    expect(article.publishedAt, DateTime.utc(2026, 12, 4, 9));
    expect(article.summary, 'A useful summary for the article.');
    expect(article.content, contains('first long paragraph'));
    expect(article.content, contains('second long paragraph'));
    expect(article.content, isNot(contains('Home About Contact')));
    expect(article.content, isNot(contains('alert')));
  });

  test('正文密度评分过滤推荐列表与导航噪音', () async {
    final service = ArticleFetchService();
    final article = await service.parseArticleHtml(
      '''<html><head><title>Density test</title></head><body>
      <nav>Home News Sport Subscribe Login</nav>
      <main>
        <article>
          <p>This is the main article paragraph with enough readable content to be selected by the density score. It explains the subject clearly and provides useful context for learners.</p>
          <p>Another substantial paragraph continues the article with additional evidence and a natural conclusion. The text should remain in the imported reading material.</p>
        </article>
        <section class="recommended">
          <p><a href="/one">Recommended story one</a> <a href="/two">Recommended story two</a> <a href="/three">Recommended story three</a></p>
          <p><a href="/four">More related links</a> <a href="/five">Another link</a> <a href="/six">Read more</a></p>
        </section>
      </main></body></html>''',
      sourceUrl: 'https://example.com/density',
    );
    expect(article.content, contains('main article paragraph'));
    expect(article.content, contains('Another substantial paragraph'));
    expect(article.content, isNot(contains('Recommended story')));
    expect(article.content, isNot(contains('Home News Sport')));
  });

  test('过滤卫报等文章底部的主题标签列表与尾部孤立标题，并保留正文列表与锚点小标题', () async {
    final service = ArticleFetchService();
    final article = await service.parseArticleHtml(
      '''<html><head><title>Conservation in Kenya</title></head><body>
      <article>
        <h1>Arrest of wildlife reserve head sparks debate over conservation in Kenya</h1>
        <h2><a href="#background">Background</a></h2>
        <p>In an online statement, the LCA said it remained committed to its conservation ideals, including those of Ol Pejeta, which it called its "valued member".</p>
        <ul>
          <li>According to <a href="https://example.org/report">the biodiversity report</a>, wildlife reserves rely on transparent local governance and sustained funding.</li>
          <li>Community conservancies across Kenya continue to coordinate with national authorities.</li>
        </ul>
        <p>It said: "We stand in solidarity with Ol Pejeta Conservancy and ongoing investigations, in confidence that the relevant authorities will undertake the necessary process."</p>
        <h3>Explore more on these topics</h3>
        <ul>
          <li><a href="/environment/conservation">Conservation</a></li>
          <li><a href="/environment/series/the-age-of-extinction">The age of extinction</a></li>
          <li><a href="/environment/biodiversity">Biodiversity</a></li>
          <li><a href="/environment/endangeredspecies">Endangered species</a></li>
          <li><a href="/world/kenya">Kenya</a></li>
          <li><a href="/world/africa">Africa</a></li>
          <li><a href="/world/animals">Animals</a></li>
          <li><a href="/environment/wildlife">Wildlife</a></li>
          <li><a href="/tone/news">news</a></li>
        </ul>
        <div data-gu-name="submeta">
          <p><a href="/world/east-africa">East Africa</a></p>
        </div>
        <h3>More in Environment</h3>
      </article></body></html>''',
      sourceUrl: 'https://www.theguardian.com/environment/example',
    );
    expect(article.content, contains('## Background'));
    expect(article.content, contains('committed to its conservation ideals'));
    expect(article.content, contains('the biodiversity report'));
    expect(article.content, contains('Community conservancies across Kenya'));
    expect(article.content, contains('We stand in solidarity'));
    expect(article.content, isNot(contains('Explore more on these topics')));
    expect(article.content, isNot(contains('The age of extinction')));
    expect(article.content, isNot(contains('Endangered species')));
    expect(article.content, isNot(contains('East Africa')));
    expect(article.content, isNot(contains('More in Environment')));
    expect(article.content.split('\n\n'), isNot(contains('Conservation')));
    expect(article.content.split('\n\n'), isNot(contains('Kenya')));
    expect(article.content.split('\n\n'), isNot(contains('news')));
  });

  test('Isolate HTML 解析与同步纯函数结果一致', () async {
    const source = '''<html><head><title>Isolate parsing</title></head>
      <body><article>
      <p>This is a substantial article paragraph with enough readable content to verify that background parsing preserves the complete extraction result.</p>
      <p>A second paragraph adds more context and ensures the selected root remains stable across isolates.</p>
      </article></body></html>''';
    const sourceUrl = 'https://example.com/isolate';
    final sync = ArticleFetchService.parseArticleHtmlSync(
      source,
      sourceUrl: sourceUrl,
    );
    final background = await ArticleFetchService().parseArticleHtml(
      source,
      sourceUrl: sourceUrl,
    );
    expect(background.title, sync.title);
    expect(background.content, sync.content);
    expect(background.sourceUrl, sync.sourceUrl);
    expect(background.warnings, sync.warnings);
  });

  test('代理配置可生成 HttpClient findProxy 指令', () {
    final service = ArticleFetchService();
    expect(service.proxyForUri(Uri.parse('https://example.com')), isNull);
    service.configureProxy(proxyUrl: 'http://127.0.0.1:7890');
    expect(
      service.proxyForUri(Uri.parse('https://example.com')),
      'PROXY 127.0.0.1:7890',
    );
    service.configureProxy(direct: true);
    expect(service.proxyForUri(Uri.parse('https://example.com')), 'DIRECT');
  });

  test('带认证代理保留凭据给网络层且 SOCKS5 明确报错', () {
    final service = ArticleFetchService();
    service.configureProxy(proxyUrl: 'http://alice:s%40cret@127.0.0.1:8080');
    expect(
      service.proxyForUri(Uri.parse('https://example.com')),
      'PROXY 127.0.0.1:8080',
    );
    expect(service.proxyCredentials, (username: 'alice', password: 's@cret'));

    service.configureProxy(proxyUrl: 'socks5://127.0.0.1:1080');
    expect(
      () => service.proxyForUri(Uri.parse('https://example.com')),
      throwsA(isA<ArticleFetchException>()),
    );
  });

  test('按响应头或 HTML meta 字符集解码非 UTF-8 内容', () {
    final latin = latin1.encode('Café déjà vu');
    expect(
      decodeArticleBytes(latin, contentType: 'text/html; charset=iso-8859-1'),
      'Café déjà vu',
    );
    final meta = latin1.encode(
      '<html><head><meta charset="windows-1252"></head>'
      '<body>Café déjà vu</body></html>',
    );
    expect(decodeArticleBytes(meta), contains('Café déjà vu'));
    expect(
      decodeArticleBytes(
        utf8.encode('你好'),
        contentType: 'text/plain; charset=utf-8',
      ),
      '你好',
    );
  });

  test('支持纯文本文章', () async {
    final service = ArticleFetchService(
      httpGet: (uri) async => const ArticleHttpResponse(
        statusCode: 200,
        contentType: 'text/plain',
        body:
            'This is a plain text article with enough content to be imported. '
            'It has multiple sentences and provides a simple fallback for sites without HTML. '
            'The reader can still adjust the font size, look up words and save useful context.',
      ),
    );
    final article = await service.fetchArticle('example.com/article.txt');
    expect(article.content, contains('plain text article'));
    expect(article.sourceUrl, 'https://example.com/article.txt');
  });

  test('解析 RSS 订阅条目', () async {
    final service = ArticleFetchService(
      httpGet: (uri) async => const ArticleHttpResponse(
        statusCode: 200,
        contentType: 'application/rss+xml',
        body: '''<?xml version="1.0"?><rss version="2.0"><channel>
        <title>Reading Feed</title><link>https://example.com</link>
        <item><title>First Article</title><link>https://example.com/first</link>
        <description>First summary</description><pubDate>Fri, 04 Dec 2026</pubDate></item>
        </channel></rss>''',
      ),
    );
    final feed = await service.fetchFeed('https://example.com/feed.xml');
    expect(feed.title, 'Reading Feed');
    expect(feed.items, hasLength(1));
    expect(feed.items.single.title, 'First Article');
    expect(feed.items.single.link, 'https://example.com/first');
  });

  test('非 200 响应与过短正文会给出明确错误', () async {
    final badStatus = ArticleFetchService(
      httpGet: (uri) async => const ArticleHttpResponse(
        statusCode: 404,
        contentType: 'text/html',
        body: '',
      ),
    );
    await expectLater(
      badStatus.fetchArticle('https://example.com/missing'),
      throwsA(isA<ArticleFetchException>()),
    );

    final shortPage = ArticleFetchService(
      httpGet: (uri) async => const ArticleHttpResponse(
        statusCode: 200,
        contentType: 'text/html',
        body: '<html><body><article><p>Too short.</p></article></body></html>',
      ),
    );
    await expectLater(
      shortPage.fetchArticle('https://example.com/short'),
      throwsA(isA<ArticleFetchException>()),
    );
  });

  test('SSRF 校验拦截本机、内网、链路本地与 DNS 解析到的私网地址', () async {
    final service = ArticleFetchService(
      hostLookup: (host) async {
        if (host == 'evil-internal.example') {
          return [InternetAddress('10.0.0.8')];
        }
        return [InternetAddress('93.184.216.34')];
      },
    );

    for (final blocked in [
      'http://127.0.0.1/secret',
      'http://localhost:8080/admin',
      'http://169.254.169.254/latest/meta-data/',
      'http://192.168.1.1/',
      'http://[::1]/',
      'https://evil-internal.example/article',
    ]) {
      await expectLater(
        service.validateTargetUri(Uri.parse(blocked)),
        throwsA(
          isA<ArticleFetchException>().having(
            (e) => e.message,
            'message',
            contains('内网'),
          ),
        ),
      );
    }

    await service.validateTargetUri(Uri.parse('https://example.com/ok'));
  });

  test('blockquote 和 li 嵌套 p 不重复提取正文，代理模式跳过本机 DNS 预解析', () async {
    final service = ArticleFetchService(
      hostLookup: (_) async => [InternetAddress('198.18.0.10')],
    );
    final article = await service.parseArticleHtml(
      '''<html><head><title>Nested Blocks</title></head><body><article>
      <blockquote><p>Quoted wisdom with enough length to ensure extraction passes reliably.</p></blockquote>
      <ul>
        <li><p>First list point inside paragraph tag with sufficient readable words.</p></li>
        <li><p>Second list point inside paragraph tag with additional readable words.</p></li>
      </ul>
      </article></body></html>''',
      sourceUrl: 'https://example.com/nested',
    );
    expect(
      RegExp('Quoted wisdom').allMatches(article.content).length,
      1,
    );
    expect(article.content, contains('> Quoted wisdom'));
    expect(
      RegExp('First list point').allMatches(article.content).length,
      1,
    );

    service.configureProxy(proxyUrl: 'http://127.0.0.1:7890');
    await service.validateTargetUri(Uri.parse('https://www.nytimes.com/story'));
    await expectLater(
      service.validateTargetUri(Uri.parse('http://127.0.0.1/admin')),
      throwsA(isA<ArticleFetchException>()),
    );
  });

  test('文章请求头按桌面浏览器特征构造，订阅源请求保留 RSS Accept', () {
    final article = buildArticleRequestHeaders(forFeed: false);
    expect(article['user-agent'], articleBrowserUserAgent);
    expect(article['user-agent'], isNot(contains('EnglishLearn')));
    expect(article['accept'], startsWith('text/html,application/xhtml+xml'));
    expect(article['accept-language'], 'en-US,en;q=0.9');
    expect(article['accept-encoding'], 'gzip');
    expect(article['sec-fetch-dest'], 'document');
    expect(article['sec-fetch-mode'], 'navigate');
    expect(article['sec-fetch-site'], 'none');
    expect(article['sec-fetch-user'], '?1');
    expect(article['upgrade-insecure-requests'], '1');
    expect(article['sec-ch-ua'], contains('"Google Chrome";v="159"'));
    expect(article['sec-ch-ua-platform'], '"Windows"');
    expect(article['sec-ch-ua-mobile'], '?0');
    expect(article['referer'], isNull);
    // UA 与 sec-ch-ua 的主版本号必须一致，否则会形成明显的伪装特征。
    expect(articleBrowserUserAgent, contains('Chrome/159.0.0.0'));
    expect(
      buildArticleRequestHeaders(
        forFeed: false,
        referer: 'https://www.nytimes.com/',
      )['referer'],
      'https://www.nytimes.com/',
    );

    final feed = buildArticleRequestHeaders(forFeed: true);
    expect(feed['user-agent'], articleBrowserUserAgent);
    expect(feed['accept'], startsWith('application/rss+xml'));
    expect(feed['accept-language'], 'en-US,en;q=0.9');
    expect(feed.containsKey('sec-fetch-site'), isFalse);
    expect(feed.containsKey('referer'), isFalse);
  });

  test('非 200 状态码给出可操作的中文错误说明', () {
    expect(
      describeHttpStatusFailure(403).message,
      allOf(contains('403'), contains('反爬')),
    );
    expect(describeHttpStatusFailure(429).message, contains('频繁'));
    expect(describeHttpStatusFailure(401).message, contains('登录或订阅'));
    expect(describeHttpStatusFailure(404).message, contains('不存在'));
    expect(describeHttpStatusFailure(451).message, contains('地区'));
    expect(describeHttpStatusFailure(503).message, contains('暂时不可用'));
    expect(describeHttpStatusFailure(418).message, '网站返回状态码 418');
  });

  test('默认网络层实际发送浏览器请求头，重定向后续请求携带 Referer', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    final seen = <String, HttpHeaders>{};
    server.listen((request) async {
      seen[request.uri.path] = request.headers;
      if (request.uri.path == '/redirect') {
        request.response.statusCode = HttpStatus.found;
        request.response.headers.set(HttpHeaders.locationHeader, '/article');
        await request.response.close();
        return;
      }
      if (request.uri.path == '/feed.xml') {
        request.response.headers.contentType = ContentType(
          'application',
          'rss+xml',
          charset: 'utf-8',
        );
        request.response.write('''<?xml version="1.0"?><rss version="2.0">
          <channel><title>Feed</title>
          <item><title>Item</title><link>http://example.com/a</link></item>
          </channel></rss>''');
        await request.response.close();
        return;
      }
      request.response.headers.contentType = ContentType.html;
      request.response.write('''<html><head><title>Header check</title></head>
        <body><article>
        <p>This is a sufficiently long article paragraph used to verify that the
        fetch service sends browser-like request headers and follows the local
        redirect without tripping the extraction threshold in the parser.</p>
        <p>The second paragraph adds more readable content so that the imported
        article body stays complete and the fetch completes successfully.</p>
        </article></body></html>''');
      await request.response.close();
    });

    final service = ArticleFetchService(
      allowPrivateHosts: true,
      timeout: const Duration(seconds: 5),
    );
    final article = await service.fetchArticle(
      'http://127.0.0.1:${server.port}/redirect',
    );
    expect(article.content, contains('browser-like request headers'));

    final first = seen['/redirect']!;
    expect(first.value('user-agent'), articleBrowserUserAgent);
    expect(first.value('accept'), startsWith('text/html'));
    expect(first.value('accept-language'), 'en-US,en;q=0.9');
    expect(first.value('sec-fetch-site'), 'none');
    expect(first.value('referer'), isNull);

    final second = seen['/article']!;
    expect(second.value('referer'), 'http://127.0.0.1:${server.port}/redirect');
    expect(second.value('accept'), startsWith('text/html'));

    final feed = await service.fetchFeed(
      'http://127.0.0.1:${server.port}/feed.xml',
    );
    expect(feed.items, hasLength(1));
    final feedHeaders = seen['/feed.xml']!;
    expect(feedHeaders.value('accept'), startsWith('application/rss+xml'));
    expect(feedHeaders.value('user-agent'), articleBrowserUserAgent);
  });

  test('HTTP 403 抛出带排查建议的异常', () async {
    final service = ArticleFetchService(
      httpGet: (uri) async => const ArticleHttpResponse(
        statusCode: 403,
        contentType: 'text/html',
        body: 'Access Denied',
      ),
    );
    await expectLater(
      service.fetchArticle('https://www.nytimes.com/2026/12/15/world/example.html'),
      throwsA(
        isA<ArticleFetchException>().having(
          (e) => e.message,
          'message',
          allOf(contains('HTTP 403'), contains('反爬')),
        ),
      ),
    );
  });

  test('超过 3MB 的响应立即中止而不等待完整流传输', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen((request) async {
      request.response.headers.contentType = ContentType.text;
      final chunk = List<int>.filled(256 * 1024, 65);
      try {
        for (var i = 0; i < 40; i++) {
          request.response.add(chunk);
          await request.response.flush();
          await Future<void>.delayed(const Duration(milliseconds: 5));
        }
        await request.response.close();
      } catch (_) {
        // 客户端主动断开时会抛异常，属预期行为。
      }
    });

    final service = ArticleFetchService(
      allowPrivateHosts: true,
      timeout: const Duration(seconds: 5),
    );
    await expectLater(
      service.fetchArticle('http://127.0.0.1:${server.port}/huge'),
      throwsA(
        isA<ArticleFetchException>().having(
          (e) => e.message,
          'message',
          contains('过大'),
        ),
      ),
    );
  });
}
