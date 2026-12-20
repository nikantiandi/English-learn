import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter/services.dart';

/// 离线内置词典查词结果。
class OfflineDictionaryEntry {
  const OfflineDictionaryEntry({
    required this.lemma,
    required this.definition,
    this.pronunciation,
  });

  final String lemma;
  final String definition;
  final String? pronunciation;
}

class _OfflineDictionaryIndex {
  const _OfflineDictionaryIndex({
    required this.entries,
    required this.lemmas,
  });

  static const empty = _OfflineDictionaryIndex(entries: {}, lemmas: {});

  /// key: lowercase headword; value: `displayWord\x1fphonetic\x1fdefinition`
  final Map<String, String> entries;

  /// key: lowercase inflected word; value: lowercase lemma key in [entries]
  final Map<String, String> lemmas;
}

_OfflineDictionaryIndex _parseGzippedTsv(Uint8List bytes) {
  if (bytes.isEmpty) return _OfflineDictionaryIndex.empty;
  final decompressed = gzip.decode(bytes);
  final text = utf8.decode(decompressed, allowMalformed: true);
  final entries = <String, String>{};
  final lemmas = <String, String>{};

  for (final rawLine in const LineSplitter().convert(text)) {
    if (rawLine.length < 3) continue;
    final kind = rawLine.codeUnitAt(0);
    if (rawLine.codeUnitAt(1) != 0x09 /* \t */) continue;

    if (kind == 0x45 /* E */) {
      final tab2 = rawLine.indexOf('\t', 2);
      if (tab2 < 0) continue;
      final tab3 = rawLine.indexOf('\t', tab2 + 1);
      if (tab3 < 0) continue;
      final headword = rawLine.substring(2, tab2);
      final phonetic = rawLine.substring(tab2 + 1, tab3);
      final definition = rawLine.substring(tab3 + 1);
      if (headword.isEmpty || definition.isEmpty) continue;
      entries[headword.toLowerCase()] = '$headword\x1f$phonetic\x1f$definition';
    } else if (kind == 0x4C /* L */) {
      final tab2 = rawLine.indexOf('\t', 2);
      if (tab2 < 0) continue;
      final inflected = rawLine.substring(2, tab2).toLowerCase();
      final lemma = rawLine.substring(tab2 + 1).toLowerCase();
      if (inflected.isEmpty || lemma.isEmpty) continue;
      lemmas.putIfAbsent(inflected, () => lemma);
    }
  }

  return _OfflineDictionaryIndex(entries: entries, lemmas: lemmas);
}

String _formatIpa(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return trimmed;
  if ((trimmed.startsWith('/') && trimmed.endsWith('/')) ||
      (trimmed.startsWith('[') && trimmed.endsWith(']'))) {
    return trimmed;
  }
  return '/$trimmed/';
}

/// 轻量内置离线英汉词典（基于 MIT 协议的 ECDICT 核心子集）。
///
/// 首次查询或调用 [warmUp] 时按单飞异步加载并解压；大资源自动在后台 Isolate
/// 解析以避免阻塞 UI 线程。资源缺失或损坏时静默降级为空索引。
class OfflineDictionary {
  OfflineDictionary({
    Future<Uint8List> Function()? assetLoader,
    this.assetPath = 'assets/dictionary/ecdict_core.tsv.gz',
    // ignore: prefer_initializing_formals
  }) : _assetLoader = assetLoader;

  final Future<Uint8List> Function()? _assetLoader;
  final String assetPath;

  _OfflineDictionaryIndex? _index;
  Future<_OfflineDictionaryIndex>? _loadFuture;

  bool get isLoaded => _index != null;

  void warmUp() {
    if (_index != null || _loadFuture != null) return;
    unawaited(_ensureLoaded());
  }

  Future<_OfflineDictionaryIndex> _ensureLoaded() {
    final loaded = _index;
    if (loaded != null) return Future.value(loaded);
    final pending = _loadFuture;
    if (pending != null) return pending;

    final future = _load().then((index) {
      _index = index;
      return index;
    });
    _loadFuture = future;
    return future;
  }

  Future<_OfflineDictionaryIndex> _load() async {
    try {
      final Uint8List bytes;
      if (_assetLoader != null) {
        bytes = await _assetLoader();
      } else {
        final data = await rootBundle.load(assetPath);
        bytes = data.buffer.asUint8List(
          data.offsetInBytes,
          data.lengthInBytes,
        );
      }
      if (bytes.isEmpty) return _OfflineDictionaryIndex.empty;
      if (bytes.length >= 64 * 1024) {
        return await Isolate.run(() => _parseGzippedTsv(bytes));
      }
      return _parseGzippedTsv(bytes);
    } catch (_) {
      return _OfflineDictionaryIndex.empty;
    }
  }

  /// 同步查词：仅在索引已加载完成时返回结果。
  OfflineDictionaryEntry? lookupSync(List<String> normalizedCandidates) {
    final index = _index;
    if (index == null || normalizedCandidates.isEmpty) return null;
    return _lookupInIndex(index, normalizedCandidates);
  }

  /// 异步查词：确保词典已加载后按候选词优先级查询。
  Future<OfflineDictionaryEntry?> lookup(
    List<String> normalizedCandidates,
  ) async {
    if (normalizedCandidates.isEmpty) return null;
    final index = await _ensureLoaded();
    return _lookupInIndex(index, normalizedCandidates);
  }

  OfflineDictionaryEntry? _lookupInIndex(
    _OfflineDictionaryIndex index,
    List<String> normalizedCandidates,
  ) {
    final first = normalizedCandidates.first.trim().toLowerCase();
    if (first.isNotEmpty) {
      final exact = _resolveKey(index, first);
      if (exact != null) return exact;
    }
    for (var i = 1; i < normalizedCandidates.length; i++) {
      final candidate = normalizedCandidates[i].trim().toLowerCase();
      if (candidate.isEmpty) continue;
      final hit = _resolveKey(index, candidate);
      if (hit != null) return hit;
    }
    return null;
  }

  OfflineDictionaryEntry? _resolveKey(
    _OfflineDictionaryIndex index,
    String key,
  ) {
    // 优先检查精确重定向（例如 opens -> open 的词形映射可能优先于存根词条）
    final direct = index.entries[key];
    if (direct != null) {
      final redirected = index.lemmas[key];
      if (redirected != null) {
        final target = index.entries[redirected];
        if (target != null) return _decodeEntry(target);
      }
      return _decodeEntry(direct);
    }
    final lemmaKey = index.lemmas[key];
    if (lemmaKey != null) {
      final target = index.entries[lemmaKey];
      if (target != null) return _decodeEntry(target);
    }
    return null;
  }

  OfflineDictionaryEntry? _decodeEntry(String packed) {
    final sep1 = packed.indexOf('\x1f');
    if (sep1 < 0) return null;
    final sep2 = packed.indexOf('\x1f', sep1 + 1);
    if (sep2 < 0) return null;
    final headword = packed.substring(0, sep1);
    final rawPhone = packed.substring(sep1 + 1, sep2).trim();
    final rawDef = packed.substring(sep2 + 1).replaceAll(r'\n', '\n').trim();
    if (headword.isEmpty || rawDef.isEmpty) return null;
    return OfflineDictionaryEntry(
      lemma: headword,
      definition: rawDef,
      pronunciation: rawPhone.isEmpty ? null : _formatIpa(rawPhone),
    );
  }
}
