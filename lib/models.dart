import 'dart:convert';
import 'dart:io';

enum StudyMode { en, bilingual, blind }

enum LibrarySortMode { time, episode, name, custom }

extension LibrarySortModeLabel on LibrarySortMode {
  String get label => switch (this) {
    LibrarySortMode.time => '时间排序',
    LibrarySortMode.episode => '集数排序',
    LibrarySortMode.name => '名称排序',
    LibrarySortMode.custom => '自定义排序',
  };

  String get description => switch (this) {
    LibrarySortMode.time => '最近变更的分集在前',
    LibrarySortMode.episode => '按标题中的集号从小到大',
    LibrarySortMode.name => '按分集标题自然排序',
    LibrarySortMode.custom => '拖动分集右侧手柄调整顺序',
  };
}

const List<double> studySpeeds = [0.5, 0.6, 0.75, 0.9, 1.0, 1.15, 1.25, 1.5];

extension StudyModeLabel on StudyMode {
  String get label => switch (this) {
    StudyMode.en => '英文',
    StudyMode.bilingual => '中英',
    StudyMode.blind => '盲听',
  };
}

class Sentence {
  const Sentence({
    required this.index,
    required this.start,
    required this.end,
    required this.text,
    required this.zh,
  });

  final int index;
  final double start;
  final double end;
  final String text;
  final String zh;

  Duration get startTime => Duration(milliseconds: (start * 1000).round());
  Duration get endTime => Duration(milliseconds: (end * 1000).round());

  static Sentence? fromJson(Map<dynamic, dynamic> json, int fallbackIndex) {
    final start = (json['start'] as num?)?.toDouble();
    final end = (json['end'] as num?)?.toDouble();
    final text = (json['text'] as String?)?.trim();
    if (start == null || end == null || text == null || text.isEmpty) {
      return null;
    }
    return Sentence(
      index: (json['index'] as num?)?.toInt() ?? fallbackIndex,
      start: start,
      end: end > start ? end : start + 0.5,
      text: text,
      zh: (json['zh'] as String?)?.trim() ?? '',
    );
  }
}

class Episode {
  Episode({
    required this.dirPath,
    required this.series,
    required this.folder,
    required this.sentencesPath,
    required this.translatedPath,
    required this.audioPath,
    required this.updatedAt,
    this.sourceUrl,
    this.sourceGuid,
    this.clipStartSeconds,
    this.clipEndSeconds,
  });

  final String dirPath;
  final String series;
  final String folder;
  final String sentencesPath;
  final String translatedPath;
  final String? audioPath;
  final DateTime updatedAt;
  final String? sourceUrl;
  final String? sourceGuid;
  final double? clipStartSeconds;
  final double? clipEndSeconds;

  bool get isClip => clipStartSeconds != null || clipEndSeconds != null;

  static const int maxCachedSentenceEpisodes = 12;
  static final List<Episode> _lruCachedEpisodes = <Episode>[];

  List<Sentence>? _cache;

  List<Sentence>? get cachedSentences => _cache;

  void _touchSentenceCache(List<Sentence> sentences) {
    _cache = sentences;
    _lruCachedEpisodes.remove(this);
    _lruCachedEpisodes.add(this);
    while (_lruCachedEpisodes.length > maxCachedSentenceEpisodes) {
      final evicted = _lruCachedEpisodes.removeAt(0);
      if (!identical(evicted, this)) {
        evicted._cache = null;
      }
    }
  }

  String get title => folder;

  Future<List<Sentence>> loadSentences() async {
    if (_cache != null) {
      _touchSentenceCache(_cache!);
      return _cache!;
    }

    var best = <Sentence>[];
    var bestZh = -1;
    for (final path in [translatedPath, sentencesPath]) {
      final file = File(path);
      if (!await file.exists()) continue;
      try {
        final decoded = jsonDecode(await file.readAsString(encoding: utf8));
        if (decoded is! List) continue;
        final list = <Sentence>[];
        for (var i = 0; i < decoded.length; i++) {
          final item = decoded[i];
          if (item is Map) {
            final sentence = Sentence.fromJson(item, i + 1);
            if (sentence != null) list.add(sentence);
          }
        }
        if (list.isEmpty) continue;
        final zh = list.where((s) => s.zh.isNotEmpty).length;
        if (zh > bestZh) {
          best = list;
          bestZh = zh;
        }
        if (zh == list.length) break;
      } catch (_) {
        // 单个文件损坏时继续尝试另一个。
      }
    }
    _touchSentenceCache(best);
    return best;
  }
}

/// 一个 OpenAI 兼容的翻译服务（界面视图不包含 API Key）。
class AiProvider {
  const AiProvider({
    required this.id,
    required this.name,
    required this.baseUrl,
    required this.model,
    required this.hasKey,
  });

  final String id;
  final String name;
  final String baseUrl;
  final String model;
  final bool hasKey;

  bool get isLocal {
    final host = Uri.tryParse(baseUrl)?.host ?? '';
    return host == 'localhost' || host == '127.0.0.1' || host == '::1';
  }
}

class AiModelSettings {
  const AiModelSettings({
    required this.whisperModel,
    required this.providers,
    required this.activeProviderId,
  });

  final String whisperModel;
  final List<AiProvider> providers;
  final String? activeProviderId;

  AiProvider? get activeProvider {
    for (final provider in providers) {
      if (provider.id == activeProviderId) return provider;
    }
    return providers.isEmpty ? null : providers.first;
  }
}

class AiProviderDraft {
  const AiProviderDraft({
    this.id,
    required this.name,
    required this.baseUrl,
    required this.model,
    this.apiKey,
  });

  final String? id;
  final String name;
  final String baseUrl;
  final String model;
  final String? apiKey;
}

class WhisperModelOption {
  const WhisperModelOption(this.id, this.description);

  final String id;
  final String description;
}

const List<WhisperModelOption> whisperModelOptions = [
  WhisperModelOption('tiny', '最快，约 75 MB，适合快速试听'),
  WhisperModelOption('base', '较轻量，约 145 MB'),
  WhisperModelOption('small', '速度与准确度平衡，约 500 MB'),
  WhisperModelOption('medium', '更准确，约 1.5 GB'),
  WhisperModelOption('large-v3', '当前推荐，约 3 GB，首次使用会下载'),
];

enum ProxyMode { none, system, custom }

extension ProxyModeLabel on ProxyMode {
  String get id => switch (this) {
    ProxyMode.none => 'none',
    ProxyMode.system => 'system',
    ProxyMode.custom => 'custom',
  };

  String get label => switch (this) {
    ProxyMode.none => '不使用',
    ProxyMode.system => '跟随系统',
    ProxyMode.custom => '自定义代理',
  };
}

enum CookieMode { none, browser, file }

extension CookieModeLabel on CookieMode {
  String get id => switch (this) {
    CookieMode.none => 'none',
    CookieMode.browser => 'browser',
    CookieMode.file => 'file',
  };

  String get label => switch (this) {
    CookieMode.none => '不使用',
    CookieMode.browser => '浏览器读取',
    CookieMode.file => 'cookies.txt',
  };
}

const List<String> supportedCookieBrowsers = [
  'edge',
  'chrome',
  'firefox',
  'brave',
];

class DownloadSettings {
  const DownloadSettings({
    this.proxyMode = ProxyMode.system,
    this.proxyUrl = '',
    this.hasProxyAuth = false,
    this.bypassCnDirect = true,
    this.cookieMode = CookieMode.none,
    this.cookieBrowser = 'edge',
    this.cookieFile = '',
    this.cookieFiles = const <String>[],
  });

  final ProxyMode proxyMode;
  final String proxyUrl;
  final bool hasProxyAuth;
  final bool bypassCnDirect;
  final CookieMode cookieMode;
  final String cookieBrowser;
  final String cookieFile;
  final List<String> cookieFiles;

  List<String> get effectiveCookieFiles {
    final result = <String>[];
    for (final path in cookieFiles) {
      final trimmed = path.trim();
      if (trimmed.isNotEmpty && !result.contains(trimmed)) {
        result.add(trimmed);
      }
    }
    final single = cookieFile.trim();
    if (single.isNotEmpty && !result.contains(single)) {
      result.insert(0, single);
    }
    return result;
  }

  DownloadSettings copyWith({
    ProxyMode? proxyMode,
    String? proxyUrl,
    bool? hasProxyAuth,
    bool? bypassCnDirect,
    CookieMode? cookieMode,
    String? cookieBrowser,
    String? cookieFile,
    List<String>? cookieFiles,
  }) {
    final nextFiles = cookieFiles ??
        (cookieFile != null
            ? (cookieFile.trim().isEmpty
                  ? const <String>[]
                  : <String>[cookieFile.trim()])
            : this.cookieFiles);
    final nextSingle = cookieFile ??
        (cookieFiles != null
            ? (cookieFiles.isEmpty ? '' : cookieFiles.first)
            : this.cookieFile);
    return DownloadSettings(
      proxyMode: proxyMode ?? this.proxyMode,
      proxyUrl: proxyUrl ?? this.proxyUrl,
      hasProxyAuth: hasProxyAuth ?? this.hasProxyAuth,
      bypassCnDirect: bypassCnDirect ?? this.bypassCnDirect,
      cookieMode: cookieMode ?? this.cookieMode,
      cookieBrowser: cookieBrowser ?? this.cookieBrowser,
      cookieFile: nextSingle,
      cookieFiles: nextFiles,
    );
  }
}
