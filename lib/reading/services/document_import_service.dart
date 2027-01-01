import 'dart:convert';
import 'dart:io' as io;
import 'dart:isolate';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:html/dom.dart' as html_dom;
import 'package:html/parser.dart' as html;
import 'package:path/path.dart' as p;
import 'package:xml/xml.dart';

import '../../config.dart';

typedef PdfExternalExtractor =
    Future<({String content, String engine})?> Function(List<int> bytes);

class DocumentImportException implements Exception {
  const DocumentImportException(this.message);

  final String message;

  @override
  String toString() => message;
}

class ExtractedDocument {
  const ExtractedDocument({
    required this.title,
    required this.content,
    this.warnings = const [],
  });

  final String title;
  final String content;
  final List<String> warnings;
}

class DocumentImportService {
  DocumentImportService({
    PdfExternalExtractor? externalExtractor,
    bool? enableExternalPdf,
  }) : _externalExtractor = externalExtractor ?? extractPdfWithPython,
       _enableExternalPdf =
           enableExternalPdf ??
           !io.Platform.environment.containsKey('FLUTTER_TEST');

  final PdfExternalExtractor _externalExtractor;
  final bool _enableExternalPdf;

  Future<ExtractedDocument> extractEpub(List<int> bytes) =>
      Isolate.run(() => parseEpub(bytes));

  /// 从本地 HTML/HTM 文件提取干净的正文段落与标题。
  static ExtractedDocument extractHtml(
    List<int> bytes, {
    String fallbackTitle = '未命名网页文档',
  }) {
    final raw = decodeTextBytes(bytes);
    final doc = html.parse(raw);
    for (final noisy in doc.querySelectorAll('script, style, noscript')) {
      noisy.remove();
    }
    final titleText = doc.querySelector('title')?.text.trim() ?? '';
    final root = doc.body ?? doc.documentElement;
    final blocks = <String>[];
    if (root != null) {
      final blockElements = root.querySelectorAll(
        'h1, h2, h3, h4, p, blockquote, li',
      );
      for (final element in blockElements) {
        if (_hasAncestorTag(element, 'p', stopAt: root) ||
            _hasAncestorTag(element, 'blockquote', stopAt: root) ||
            _hasAncestorTag(element, 'li', stopAt: root)) {
          continue;
        }
        final text = _cleanText(_directInlineText(element));
        if (text.isNotEmpty) {
          blocks.add(text);
        }
      }
      if (blocks.isEmpty) {
        final fallback = _cleanText(root.text);
        if (fallback.isNotEmpty) blocks.add(fallback);
      }
    }
    final content = _normalizeText(blocks.join('\n\n'));
    if (content.isEmpty) {
      throw const DocumentImportException('HTML 文档中未提取到有效正文。');
    }
    return ExtractedDocument(
      title: titleText.isNotEmpty ? titleText : fallbackTitle,
      content: content,
    );
  }

  static const int _maxEpubExtractedBytes = 32 * 1024 * 1024;

  static String decodeTextBytes(List<int> bytes) {
    if (bytes.isEmpty) return '';
    if (bytes.length >= 3 &&
        bytes[0] == 0xEF &&
        bytes[1] == 0xBB &&
        bytes[2] == 0xBF) {
      return utf8.decode(bytes.sublist(3), allowMalformed: true);
    }
    if (bytes.length >= 2 && bytes[0] == 0xFF && bytes[1] == 0xFE) {
      final units = <int>[
        for (var i = 2; i + 1 < bytes.length; i += 2)
          bytes[i] | (bytes[i + 1] << 8),
      ];
      return String.fromCharCodes(units);
    }
    if (bytes.length >= 2 && bytes[0] == 0xFE && bytes[1] == 0xFF) {
      final units = <int>[
        for (var i = 2; i + 1 < bytes.length; i += 2)
          (bytes[i] << 8) | bytes[i + 1],
      ];
      return String.fromCharCodes(units);
    }
    try {
      return utf8.decode(bytes);
    } on FormatException {
      final lenient = utf8.decode(bytes, allowMalformed: true);
      final hasValidMultibyte = lenient.runes.any(
        (rune) => rune >= 0x80 && rune != 0xFFFD,
      );
      if (hasValidMultibyte) return lenient;
      return latin1.decode(bytes);
    }
  }

  static ExtractedDocument parseEpub(List<int> bytes) {
    final Archive archive;
    try {
      archive = ZipDecoder().decodeBytes(bytes, verify: false);
    } catch (_) {
      throw const DocumentImportException('无法解析 EPUB 文件，请确认文件完整且未加密。');
    }
    var extractedBytes = 0;
    List<int>? readArchiveEntry(String path) {
      final entry = archive.findFile(path);
      if (entry == null) return null;
      if (entry.size > _maxEpubExtractedBytes ||
          extractedBytes + entry.size > _maxEpubExtractedBytes) {
        throw const DocumentImportException('EPUB 解压内容过大（超过 32 MB 上限），已中止导入。');
      }
      final data = entry.readBytes();
      if (data == null) return null;
      extractedBytes += data.length;
      if (extractedBytes > _maxEpubExtractedBytes) {
        throw const DocumentImportException('EPUB 解压内容过大（超过 32 MB 上限），已中止导入。');
      }
      return data;
    }

    final containerBytes = readArchiveEntry('META-INF/container.xml');
    if (containerBytes == null) {
      throw const DocumentImportException('EPUB 缺少容器信息，无法定位章节。');
    }
    final XmlDocument containerXml;
    try {
      containerXml = XmlDocument.parse(
        utf8.decode(containerBytes, allowMalformed: true),
      );
    } catch (_) {
      throw const DocumentImportException('EPUB 容器 XML 已损坏，无法解析。');
    }
    final rootfile = containerXml
        .findAllElements('rootfile')
        .where((element) => element.getAttribute('full-path') != null)
        .firstOrNull;
    final rawOpfPath = rootfile?.getAttribute('full-path')?.trim();
    if (rawOpfPath == null || rawOpfPath.isEmpty) {
      throw const DocumentImportException('EPUB 容器信息无效。');
    }
    final opfPath = _decodeArchiveHref(rawOpfPath);
    final opfBytes =
        readArchiveEntry(opfPath) ?? readArchiveEntry(rawOpfPath);
    if (opfBytes == null) {
      throw const DocumentImportException('EPUB 缺少包定义文件。');
    }
    final XmlDocument opf;
    try {
      opf = XmlDocument.parse(utf8.decode(opfBytes, allowMalformed: true));
    } catch (_) {
      throw const DocumentImportException('EPUB 目录定义 XML 已损坏，无法解析。');
    }
    final title =
        _firstElementByLocalName(opf, 'title')?.innerText.trim() ?? '';
    final manifest = <String, ({String href, String? mediaType})>{};
    for (final item in opf.findAllElements('item')) {
      final id = item.getAttribute('id')?.trim();
      final href = item.getAttribute('href')?.trim();
      if (id == null || href == null || id.isEmpty || href.isEmpty) continue;
      manifest[id] = (href: href, mediaType: item.getAttribute('media-type'));
    }
    final spine = opf
        .findAllElements('itemref')
        .map((item) => item.getAttribute('idref')?.trim())
        .whereType<String>()
        .toList(growable: false);
    final blocks = <String>[];
    for (final id in spine) {
      final entry = manifest[id];
      if (entry == null) continue;
      final cleanHref = _decodeArchiveHref(entry.href);
      if (cleanHref.isEmpty) continue;
      final chapterPath = p.posix
          .normalize(p.posix.join(p.posix.dirname(opfPath), cleanHref))
          .replaceAll('\\', '/');
      final rawChapterPath = p.posix
          .normalize(
            p.posix.join(
              p.posix.dirname(opfPath),
              entry.href.split('#').first.split('?').first,
            ),
          )
          .replaceAll('\\', '/');
      final chapterBytes =
          readArchiveEntry(chapterPath) ??
          (rawChapterPath != chapterPath
              ? readArchiveEntry(rawChapterPath)
              : null);
      if (chapterBytes == null) continue;
      final document = html.parse(
        utf8.decode(chapterBytes, allowMalformed: true),
      );
      final body = document.body;
      if (body == null) continue;
      for (final noise in body.querySelectorAll(
        'script, style, nav, footer, header, aside, form, iframe, svg',
      )) {
        noise.remove();
      }
      final chapterBlocks = <String>[];
      for (final element in body.querySelectorAll(
        'h1, h2, h3, h4, p, blockquote, li',
      )) {
        final tag = element.localName ?? '';
        final hasNestedBlocks =
            (tag == 'blockquote' || tag == 'li') &&
            element.querySelector('h1, h2, h3, h4, p, blockquote, li') != null;
        final rawText = hasNestedBlocks
            ? _directInlineText(element)
            : element.text;
        final text = _cleanText(rawText);
        if (text.length < 2) continue;
        if (tag.startsWith('h')) {
          final level = tag == 'h1'
              ? '#'
              : tag == 'h2'
              ? '##'
              : tag == 'h3'
              ? '###'
              : '####';
          chapterBlocks.add('$level $text');
        } else if (tag == 'blockquote' ||
            _hasAncestorTag(element, 'blockquote', stopAt: body)) {
          chapterBlocks.add('> $text');
        } else {
          chapterBlocks.add(text);
        }
      }
      if (chapterBlocks.isEmpty) {
        final fallback = _cleanText(body.text);
        if (fallback.length > 20) chapterBlocks.add(fallback);
      }
      blocks.addAll(chapterBlocks);
    }
    final content = _normalizeText(blocks.join('\n\n'));
    if (content.length < 80) {
      throw const DocumentImportException('EPUB 中未提取到足够正文，可能仅包含图片或受版权保护。');
    }
    return ExtractedDocument(
      title: title.isEmpty ? '未命名 EPUB' : title,
      content: content,
      warnings: const ['EPUB 章节已按阅读顺序提取，图片与复杂排版不会保留。'],
    );
  }

  static String _decodeArchiveHref(String href) {
    final cleaned = href.split('#').first.split('?').first.trim();
    if (cleaned.isEmpty) return '';
    try {
      return Uri.decodeFull(cleaned);
    } catch (_) {
      return cleaned;
    }
  }

  static const _nestedBlockTags = {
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

  static bool _hasAncestorTag(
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

  static String _directInlineText(html_dom.Element element) {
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

  Future<ExtractedDocument> extractPdf(List<int> bytes) async {
    if (_enableExternalPdf) {
      try {
        final external = await _externalExtractor(bytes);
        final content = external?.content.trim() ?? '';
        if (content.isNotEmpty && assessPdfTextQuality(content).isReadable) {
          return ExtractedDocument(
            title: 'PDF 导入文章',
            content: _normalizeText(content),
            warnings: ['PDF 已使用 ${external!.engine} 提取高质量文本。'],
          );
        }
      } catch (_) {
        // 外部工具不可用或提取失败时继续使用纯 Dart 回退。
      }
    }
    return Isolate.run(() => parsePdf(bytes));
  }

  static ExtractedDocument parsePdf(List<int> bytes) {
    final source = latin1.decode(bytes);
    final streamPattern = RegExp(r'stream\r?\n');
    final output = StringBuffer();
    var foundText = false;
    for (final match in streamPattern.allMatches(source)) {
      final end = source.indexOf('endstream', match.end);
      if (end < 0) continue;
      final dictionaryStart = source.lastIndexOf('<<', match.start);
      final dictionary = dictionaryStart >= 0
          ? source.substring(dictionaryStart, match.start)
          : '';
      if (_isNonTextPdfStreamDictionary(dictionary)) continue;
      var data = Uint8List.fromList(bytes.sublist(match.end, end));
      if (dictionary.contains('/FlateDecode')) {
        try {
          data = Uint8List.fromList(io.ZLibDecoder().convert(data));
        } catch (_) {
          continue;
        }
      }
      final decodedStream = latin1.decode(data);
      if (_isMetadataStreamContent(decodedStream)) continue;
      final text = _extractPdfStreamText(decodedStream);
      if (text.trim().isEmpty) continue;
      foundText = true;
      output.writeln(text);
    }
    final content = _normalizeText(output.toString());
    if (!foundText || content.length < 40) {
      throw const DocumentImportException(
        'PDF 未提取到可读文本，可能是扫描件或复杂排版。请先使用 OCR，或改用 TXT / EPUB。',
      );
    }
    if (!assessPdfTextQuality(content).isReadable) {
      throw const DocumentImportException(
        '该 PDF 可能使用自定义字体编码或为扫描件，建议转为 TXT / EPUB，'
        '或安装 pypdf / PyMuPDF 后重试。',
      );
    }
    return ExtractedDocument(
      title: 'PDF 导入文章',
      content: content,
      warnings: const ['PDF 按文本层提取，扫描件、表格与双栏排版可能需要手动整理。'],
    );
  }

  static String _extractPdfStreamText(String stream) {
    final output = StringBuffer();
    final pending = <String>[];
    var index = 0;
    while (index < stream.length) {
      final code = stream.codeUnitAt(index);
      if (code == 0x28) {
        final parsed = _readLiteralString(stream, index);
        pending.add(parsed.text);
        index = parsed.next;
        continue;
      }
      if (code == 0x3c &&
          index + 1 < stream.length &&
          stream.codeUnitAt(index + 1) != 0x3c) {
        final end = stream.indexOf('>', index + 1);
        if (end > index) {
          final candidate = stream.substring(index + 1, end);
          final decodedHex = _tryDecodeHexString(candidate);
          if (decodedHex != null) {
            pending.add(decodedHex);
            index = end + 1;
            continue;
          }
        }
      }
      if (_isPdfTokenStart(code)) {
        final start = index;
        index++;
        while (index < stream.length &&
            _isPdfTokenStart(stream.codeUnitAt(index))) {
          index++;
        }
        final token = stream.substring(start, index);
        if (token == 'Tj' || token == 'TJ' || token == "'" || token == '"') {
          if (pending.isNotEmpty) output.write(pending.join(''));
          pending.clear();
        } else if (token == 'Td' ||
            token == 'TD' ||
            token == 'T*' ||
            token == 'ET') {
          if (pending.isNotEmpty) output.write(pending.join(''));
          pending.clear();
          output.write('\n');
        } else {
          pending.clear();
        }
        continue;
      }
      index++;
    }
    if (pending.isNotEmpty) output.write(pending.join(''));
    return output.toString();
  }

  static ({String text, int next}) _readLiteralString(
    String source,
    int start,
  ) {
    final buffer = StringBuffer();
    var depth = 1;
    var index = start + 1;
    while (index < source.length && depth > 0) {
      final code = source.codeUnitAt(index);
      if (code == 0x5c) {
        index++;
        if (index >= source.length) break;
        final escaped = source.codeUnitAt(index);
        const escapes = {
          0x6e: '\n',
          0x72: '\r',
          0x74: '\t',
          0x62: '\b',
          0x66: '\f',
          0x28: '(',
          0x29: ')',
          0x5c: '\\',
        };
        if (escapes.containsKey(escaped)) {
          buffer.write(escapes[escaped]);
          index++;
          continue;
        }
        if (escaped >= 0x30 && escaped <= 0x37) {
          final octalStart = index;
          while (index < source.length &&
              index - octalStart < 3 &&
              source.codeUnitAt(index) >= 0x30 &&
              source.codeUnitAt(index) <= 0x37) {
            index++;
          }
          buffer.writeCharCode(
            int.parse(source.substring(octalStart, index), radix: 8),
          );
          continue;
        }
        if (escaped == 0x0d || escaped == 0x0a) {
          if (escaped == 0x0d &&
              index + 1 < source.length &&
              source.codeUnitAt(index + 1) == 0x0a) {
            index++;
          }
          index++;
          continue;
        }
        buffer.writeCharCode(escaped);
        index++;
        continue;
      }
      if (code == 0x28) depth++;
      if (code == 0x29) {
        depth--;
        if (depth == 0) break;
      }
      buffer.writeCharCode(code);
      index++;
    }
    return (text: buffer.toString(), next: index + 1);
  }

  static final _hexOnlyPattern = RegExp(r'^[0-9a-fA-F\s]+$');

  static bool _isNonTextPdfStreamDictionary(String dictionary) {
    return dictionary.contains('/Type /Metadata') ||
        dictionary.contains('/Type/Metadata') ||
        dictionary.contains('/Subtype /Image') ||
        dictionary.contains('/Subtype/Image') ||
        dictionary.contains('/Subtype /XML') ||
        dictionary.contains('/Subtype/XML') ||
        dictionary.contains('/Type /XRef') ||
        dictionary.contains('/Type/XRef');
  }

  static bool _isMetadataStreamContent(String content) {
    final head = content.trimLeft();
    return head.startsWith('<?xpacket') ||
        head.startsWith('<x:xmpmeta') ||
        head.startsWith('<?xml');
  }

  static String? _tryDecodeHexString(String value) {
    if (value.isEmpty || !_hexOnlyPattern.hasMatch(value)) return null;
    var hex = value.replaceAll(RegExp(r'\s+'), '');
    if (hex.isEmpty) return '';
    if (hex.length.isOdd) hex = '${hex}0';
    final bytes = <int>[];
    for (var i = 0; i < hex.length; i += 2) {
      final parsed = int.tryParse(hex.substring(i, i + 2), radix: 16);
      if (parsed == null) return null;
      bytes.add(parsed);
    }
    if (bytes.length >= 2 && bytes[0] == 0xfe && bytes[1] == 0xff) {
      return String.fromCharCodes([
        for (var i = 2; i + 1 < bytes.length; i += 2)
          (bytes[i] << 8) | bytes[i + 1],
      ]);
    }
    return latin1.decode(bytes);
  }

  static bool _isPdfTokenStart(int code) {
    return code == 0x54 || // T
        code == 0x74 || // t
        code == 0x6a || // j
        code == 0x4a || // J
        code == 0x45 || // E
        code == 0x44 || // D
        code == 0x64; // d
  }

  static XmlElement? _firstElementByLocalName(XmlNode node, String localName) {
    if (node is XmlElement && node.name.local == localName) return node;
    for (final child in node.children) {
      final found = _firstElementByLocalName(child, localName);
      if (found != null) return found;
    }
    return null;
  }

  static String _cleanText(String value) =>
      value.replaceAll(RegExp(r'\s+'), ' ').trim();

  static String _normalizeText(String value) {
    return value
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n')
        .split('\n')
        .map((line) => line.replaceAll(RegExp(r'[ \t]+'), ' ').trim())
        .join('\n')
        .replaceAll(RegExp(r'\n{3,}'), '\n\n')
        .trim();
  }
}

class PdfTextQuality {
  const PdfTextQuality({
    required this.readableRatio,
    required this.garbledRatio,
  });

  final double readableRatio;
  final double garbledRatio;

  bool get isReadable => readableRatio >= 0.78 && garbledRatio <= 0.02;
}

PdfTextQuality assessPdfTextQuality(String text) {
  var visible = 0;
  var readable = 0;
  var garbled = 0;
  final letterOrNumber = RegExp(r'^[\p{L}\p{N}]$', unicode: true);
  for (final rune in text.runes) {
    if (rune == 9 || rune == 10 || rune == 13 || rune == 32) continue;
    visible++;
    final isAsciiPrintable = rune >= 0x20 && rune <= 0x7e;
    final isUnicodeText =
        rune >= 0xa0 &&
        (letterOrNumber.hasMatch(String.fromCharCode(rune)) ||
            (rune >= 0x2000 && rune <= 0x206f) ||
            (rune >= 0x3000 && rune <= 0x303f));
    if (isAsciiPrintable || isUnicodeText) {
      readable++;
    } else if (rune == 0xfffd ||
        (rune < 0x20) ||
        (rune >= 0x7f && rune <= 0x9f) ||
        (rune >= 0xe000 && rune <= 0xf8ff)) {
      garbled++;
    }
  }
  if (visible == 0) {
    return const PdfTextQuality(readableRatio: 0, garbledRatio: 1);
  }
  return PdfTextQuality(
    readableRatio: readable / visible,
    garbledRatio: garbled / visible,
  );
}

Future<({String content, String engine})?> extractPdfWithPython(
  List<int> bytes,
) async {
  if (bytes.isEmpty) return null;
  final AppConfig config;
  try {
    config = await AppConfig.load();
  } catch (_) {
    return null;
  }
  final python = config.pythonExe;
  if (!await io.File(python).exists()) return null;
  final temp = await io.Directory.systemTemp.createTemp('english-learn-pdf-');
  try {
    final pdf = io.File(p.join(temp.path, 'input.pdf'));
    await pdf.writeAsBytes(bytes, flush: true);
    final process = await io.Process.start(python, [
      '-c',
      _pythonPdfScript,
      pdf.path,
    ]);
    final stdoutFuture = process.stdout.transform(utf8.decoder).join();
    final stderrFuture = process.stderr.transform(utf8.decoder).join();
    var timedOut = false;
    final exitCode = await process.exitCode.timeout(
      const Duration(seconds: 25),
      onTimeout: () {
        timedOut = true;
        process.kill();
        return -1;
      },
    );
    final stdout = await stdoutFuture;
    await stderrFuture;
    if (timedOut || exitCode != 0) return null;
    final decoded = jsonDecode(stdout);
    if (decoded is! Map) return null;
    final content = decoded['content'];
    final engine = decoded['engine'];
    if (content is! String || engine is! String) return null;
    if (content.trim().length < 40 ||
        !assessPdfTextQuality(content).isReadable) {
      return null;
    }
    return (content: content, engine: engine);
  } catch (_) {
    return null;
  } finally {
    try {
      await temp.delete(recursive: true);
    } catch (_) {
      // 临时目录清理失败不影响已完成的提取。
    }
  }
}

const _pythonPdfScript = r'''
import json
import sys

sys.stdout.reconfigure(encoding="utf-8")
path = sys.argv[1]
try:
    import fitz
except Exception:
    try:
        from pypdf import PdfReader
    except Exception:
        sys.exit(3)
    engine = "pypdf"
    reader = PdfReader(path)
    text = "\n\n".join((page.extract_text() or "") for page in reader.pages)
else:
    engine = "PyMuPDF"
    document = fitz.open(path)
    text = "\n\n".join(page.get_text("text") for page in document)
    document.close()
if not text.strip():
    sys.exit(4)
print(json.dumps({"engine": engine, "content": text}, ensure_ascii=False))
''';
