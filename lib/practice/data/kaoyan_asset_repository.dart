import 'dart:collection';
import 'dart:convert';

import 'package:flutter/services.dart';

import '../domain/models.dart';

abstract interface class KaoyanAssetRepository {
  Future<KaoyanManifest> loadManifest();
  Future<ExamPaper> loadPaper(String paperAssetPath);
}

class BundleKaoyanAssetRepository implements KaoyanAssetRepository {
  BundleKaoyanAssetRepository({
    AssetBundle? bundle,
    this.maxCachedPapers = 6,
  }) : _bundle = bundle ?? rootBundle;

  final AssetBundle _bundle;
  final int maxCachedPapers;
  KaoyanManifest? _manifestCache;
  final LinkedHashMap<String, ExamPaper> _paperCache =
      LinkedHashMap<String, ExamPaper>();

  @override
  Future<KaoyanManifest> loadManifest() async {
    final cached = _manifestCache;
    if (cached != null) return cached;
    final raw = await _bundle.loadString('assets/practice/kaoyan/manifest.json');
    final decoded = jsonDecode(raw) as Map<String, dynamic>;
    final manifest = KaoyanManifest.fromJson(decoded);
    _manifestCache = manifest;
    return manifest;
  }

  @override
  Future<ExamPaper> loadPaper(String paperAssetPath) async {
    final cached = _paperCache.remove(paperAssetPath);
    if (cached != null) {
      _paperCache[paperAssetPath] = cached;
      return cached;
    }
    final raw = await _bundle.loadString(paperAssetPath);
    final decoded = jsonDecode(raw) as Map<String, dynamic>;
    final paper = ExamPaper.fromJson(decoded);
    _paperCache[paperAssetPath] = paper;
    while (_paperCache.length > maxCachedPapers) {
      _paperCache.remove(_paperCache.keys.first);
    }
    return paper;
  }
}
