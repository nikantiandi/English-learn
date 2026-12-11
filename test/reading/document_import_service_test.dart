import 'dart:convert';
import 'dart:io' as io;

import 'package:archive/archive.dart';
import 'package:bilisub_studio/reading/services/document_import_service.dart';
import 'package:flutter_test/flutter_test.dart';

List<int> _epubBytes() {
  final archive = Archive();
  void add(String name, String content) {
    final bytes = utf8.encode(content);
    archive.addFile(ArchiveFile(name, bytes.length, bytes));
  }

  add('mimetype', 'application/epub+zip');
  add(
    'META-INF/container.xml',
    '''<?xml version="1.0"?><container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container"><rootfiles><rootfile full-path="OEBPS/content.opf" media-type="application/oebps-package+xml"/></rootfiles></container>''',
  );
  add(
    'OEBPS/content.opf',
    '''<?xml version="1.0"?><package xmlns="http://www.idpf.org/2007/opf" version="3.0"><metadata xmlns:dc="http://purl.org/dc/elements/1.1/"><dc:title>Test EPUB Book</dc:title></metadata><manifest><item id="c1" href="chapter1.xhtml" media-type="application/xhtml+xml"/><item id="c2" href="chapter2.xhtml" media-type="application/xhtml+xml"/></manifest><spine><itemref idref="c1"/><itemref idref="c2"/></spine></package>''',
  );
  add(
    'OEBPS/chapter1.xhtml',
    '''<html><body><h1>First Chapter</h1><p>This is the first chapter body with enough English text to be extracted from the EPUB file.</p><script>noise()</script></body></html>''',
  );
  add(
    'OEBPS/chapter2.xhtml',
    '''<html><body><h2>Second Chapter</h2><p>The second chapter continues the story and should appear after the first chapter in the imported article.</p></body></html>''',
  );
  return ZipEncoder().encode(archive);
}

List<int> _pdfBytes({required bool compressed}) {
  final content = compressed
      ? io.ZLibEncoder().convert(latin1.encode(_pdfContent))
      : latin1.encode(_pdfContent);
  final filter = compressed ? ' /Filter /FlateDecode' : '';
  final header = latin1.encode(
    '%PDF-1.4\n4 0 obj\n<< /Length ${content.length}$filter >>\nstream\n',
  );
  final footer = latin1.encode('\nendstream\nendobj\n%%EOF');
  return [...header, ...content, ...footer];
}

List<int> _pdfBytesWithText(String text) {
  final content = latin1.encode(text);
  final header = latin1.encode(
    '%PDF-1.4\n4 0 obj\n<< /Length ${content.length} >>\nstream\n',
  );
  final footer = latin1.encode('\nendstream\nendobj\n%%EOF');
  return [...header, ...content, ...footer];
}

const _pdfContent = '''
BT /F1 12 Tf 72 720 Td
(This is a readable PDF paragraph with enough text for the lightweight extractor.) Tj
0 -20 Td
(A second line confirms that text positioning operators are handled correctly.) Tj
ET
''';

void main() {
  test('EPUB 按 spine 顺序提取 XHTML 正文与标题', () async {
    final result = await DocumentImportService().extractEpub(_epubBytes());
    expect(result.title, 'Test EPUB Book');
    expect(result.content, contains('First Chapter'));
    expect(result.content, contains('first chapter body'));
    expect(result.content, contains('Second Chapter'));
    expect(
      result.content.indexOf('first chapter body'),
      lessThan(result.content.indexOf('second chapter')),
    );
    expect(result.content, isNot(contains('noise')));
  });

  test('PDF 支持未压缩与 Flate 压缩文本层', () async {
    final service = DocumentImportService();
    final plain = await service.extractPdf(_pdfBytes(compressed: false));
    final compressed = await service.extractPdf(_pdfBytes(compressed: true));
    expect(plain.content, contains('readable PDF paragraph'));
    expect(plain.content, contains('second line'));
    expect(compressed.content, contains('readable PDF paragraph'));
    expect(compressed.content, contains('second line'));
  });

  test('Isolate 文档解析与同步纯函数结果一致', () async {
    final service = DocumentImportService();
    final epubBytes = _epubBytes();
    final syncEpub = DocumentImportService.parseEpub(epubBytes);
    final backgroundEpub = await service.extractEpub(epubBytes);
    expect(backgroundEpub.title, syncEpub.title);
    expect(backgroundEpub.content, syncEpub.content);
    expect(backgroundEpub.warnings, syncEpub.warnings);

    final pdfBytes = _pdfBytes(compressed: true);
    final syncPdf = DocumentImportService.parsePdf(pdfBytes);
    final backgroundPdf = await service.extractPdf(pdfBytes);
    expect(backgroundPdf.title, syncPdf.title);
    expect(backgroundPdf.content, syncPdf.content);
    expect(backgroundPdf.warnings, syncPdf.warnings);
  });

  test('PDF 外部工具优先且失败时回退纯 Dart 提取', () async {
    final external = DocumentImportService(
      enableExternalPdf: true,
      externalExtractor: (_) async => (
        content: 'High quality text extracted by the injected Python engine.',
        engine: 'fake-python',
      ),
    );
    final result = await external.extractPdf(_pdfBytes(compressed: false));
    expect(result.content, contains('High quality text'));
    expect(result.warnings.single, contains('fake-python'));

    final fallback = DocumentImportService(
      enableExternalPdf: true,
      externalExtractor: (_) async => null,
    );
    final fallbackResult = await fallback.extractPdf(
      _pdfBytes(compressed: false),
    );
    expect(fallbackResult.content, contains('readable PDF paragraph'));
  });

  test('PDF 乱码率检测会拒绝不可打印内容', () async {
    final normal = assessPdfTextQuality(
      'This is a readable English paragraph.',
    );
    expect(normal.isReadable, isTrue);
    final garbled = assessPdfTextQuality(List.filled(80, '\u0001').join());
    expect(garbled.isReadable, isFalse);
    expect(garbled.garbledRatio, greaterThan(0.9));

    await expectLater(
      DocumentImportService().extractPdf(
        _pdfBytesWithText('(${List.filled(80, '\u0001').join()}) Tj'),
      ),
      throwsA(isA<DocumentImportException>()),
    );
  });

  test('扫描版 PDF 给出清晰提示', () async {
    await expectLater(
      DocumentImportService().extractPdf(latin1.encode('%PDF-1.4\n%%EOF')),
      throwsA(isA<DocumentImportException>()),
    );
  });

  test('含 XMP XML 元数据流和非十六进制尖括号的 PDF 回退解析不崩溃', () async {
    final pdfWithXmp = '''%PDF-1.4
1 0 obj
<< /Type /Metadata /Subtype /XML /Length 92 >>
stream
<?xpacket begin="" id="W5M0MpCehiHzreSzNTczkc9d"?><x:xmpmeta><dc:title>Demo</dc:title></x:xmpmeta>
endstream
endobj
2 0 obj
<< /Length 120 >>
stream
BT
/F1 12 Tf
<not-hex-xml-tag>
(Modern English reading requires steady practice across real articles and podcasts every single day.) Tj
ET
endstream
endobj
%%EOF''';

    final doc = DocumentImportService.parsePdf(latin1.encode(pdfWithXmp));
    expect(doc.content, contains('Modern English reading requires steady practice'));
    expect(doc.content, isNot(contains('xmpmeta')));
  });

  test('EPUB 支持 URL 编码章节路径与锚点，损坏 XML 抛可读异常', () {
    final archive = Archive();
    void add(String name, String content) {
      final bytes = utf8.encode(content);
      archive.addFile(ArchiveFile(name, bytes.length, bytes));
    }

    add('mimetype', 'application/epub+zip');
    add(
      'META-INF/container.xml',
      '''<?xml version="1.0"?><container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container"><rootfiles><rootfile full-path="OEBPS/content.opf" media-type="application/oebps-package+xml"/></rootfiles></container>''',
    );
    add(
      'OEBPS/content.opf',
      '''<?xml version="1.0"?><package xmlns="http://www.idpf.org/2007/opf" version="3.0"><metadata xmlns:dc="http://purl.org/dc/elements/1.1/"><dc:title>Encoded EPUB</dc:title></metadata><manifest><item id="c1" href="Chapter%201.xhtml#top" media-type="application/xhtml+xml"/></manifest><spine><itemref idref="c1"/></spine></package>''',
    );
    add(
      'OEBPS/Chapter 1.xhtml',
      '''<html><body><h1>Encoded Chapter</h1><p>This chapter lives at a percent-encoded path with spaces and a fragment identifier, yet extracts cleanly.</p></body></html>''',
    );
    final extracted = DocumentImportService.parseEpub(ZipEncoder().encode(archive));
    expect(extracted.title, 'Encoded EPUB');
    expect(extracted.content, contains('percent-encoded path with spaces'));

    final broken = Archive()
      ..addFile(ArchiveFile('META-INF/container.xml', 8, utf8.encode('<broken>')));
    expect(
      () => DocumentImportService.parseEpub(ZipEncoder().encode(broken)),
      throwsA(
        isA<DocumentImportException>().having(
          (e) => e.message,
          'message',
          contains('XML 已损坏'),
        ),
      ),
    );
  });

  test('EPUB 嵌套 blockquote/li 不重复文本且 decodeTextBytes 兼容多编码', () {
    final archive = Archive();
    void add(String name, String content) {
      final bytes = utf8.encode(content);
      archive.addFile(ArchiveFile(name, bytes.length, bytes));
    }

    add('mimetype', 'application/epub+zip');
    add(
      'META-INF/container.xml',
      '''<?xml version="1.0"?><container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container"><rootfiles><rootfile full-path="OEBPS/content.opf" media-type="application/oebps-package+xml"/></rootfiles></container>''',
    );
    add(
      'OEBPS/content.opf',
      '''<?xml version="1.0"?><package xmlns="http://www.idpf.org/2007/opf" version="3.0"><metadata xmlns:dc="http://purl.org/dc/elements/1.1/"><dc:title>Nested EPUB</dc:title></metadata><manifest><item id="c1" href="ch1.xhtml" media-type="application/xhtml+xml"/></manifest><spine><itemref idref="c1"/></spine></package>''',
    );
    add(
      'OEBPS/ch1.xhtml',
      '''<html><body><blockquote><p>Quoted chapter passage with plenty of readable words for verification.</p></blockquote><ul><li><p>Bullet point inside paragraph tag with enough text to pass threshold.</p></li></ul></body></html>''',
    );
    final extracted = DocumentImportService.parseEpub(
      ZipEncoder().encode(archive),
    );
    expect(RegExp('Quoted chapter passage').allMatches(extracted.content).length, 1);
    expect(extracted.content, contains('> Quoted chapter passage'));
    expect(RegExp('Bullet point inside').allMatches(extracted.content).length, 1);

    // UTF-8 BOM
    expect(
      DocumentImportService.decodeTextBytes([0xEF, 0xBB, 0xBF, ...utf8.encode('Hello 世界')]),
      'Hello 世界',
    );
    // UTF-16 LE BOM
    expect(
      DocumentImportService.decodeTextBytes([0xFF, 0xFE, 0x48, 0x00, 0x69, 0x00]),
      'Hi',
    );
    // Latin-1 without throwing
    expect(
      DocumentImportService.decodeTextBytes(latin1.encode('Café déjà vu')),
      'Café déjà vu',
    );
  });
}
