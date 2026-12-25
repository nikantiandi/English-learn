enum PodcastCategory { all, subscribed, learning, daily, news, techCulture }

extension PodcastCategoryLabel on PodcastCategory {
  String get label => switch (this) {
    PodcastCategory.all => '全部',
    PodcastCategory.subscribed => '我的订阅',
    PodcastCategory.learning => '英语学习',
    PodcastCategory.daily => '日常对话',
    PodcastCategory.news => '每日新闻',
    PodcastCategory.techCulture => '科技人文',
  };

  static PodcastCategory fromName(Object? raw) {
    if (raw is String) {
      for (final value in PodcastCategory.values) {
        if (value.name == raw) return value;
      }
    }
    return PodcastCategory.learning;
  }
}

class PodcastShow {
  const PodcastShow({
    required this.id,
    required this.title,
    this.titleZh = '',
    required this.author,
    required this.feedUrl,
    this.artworkUrl = '',
    this.category = PodcastCategory.learning,
    this.levelTag = '',
    this.description = '',
    this.isCurated = false,
  });

  final String id;
  final String title;
  final String titleZh;
  final String author;
  final String feedUrl;
  final String artworkUrl;
  final PodcastCategory category;
  final String levelTag;
  final String description;
  final bool isCurated;

  /// 搜索结果优先展示中文译名（若已翻译），否则回退到英文原标题。
  String get displayTitle => titleZh.isNotEmpty ? titleZh : title;

  PodcastShow copyWith({
    String? id,
    String? title,
    String? titleZh,
    String? author,
    String? feedUrl,
    String? artworkUrl,
    PodcastCategory? category,
    String? levelTag,
    String? description,
    bool? isCurated,
  }) {
    return PodcastShow(
      id: id ?? this.id,
      title: title ?? this.title,
      titleZh: titleZh ?? this.titleZh,
      author: author ?? this.author,
      feedUrl: feedUrl ?? this.feedUrl,
      artworkUrl: artworkUrl ?? this.artworkUrl,
      category: category ?? this.category,
      levelTag: levelTag ?? this.levelTag,
      description: description ?? this.description,
      isCurated: isCurated ?? this.isCurated,
    );
  }

  Map<String, Object?> toJson() => {
    'id': id,
    'title': title,
    if (titleZh.isNotEmpty) 'titleZh': titleZh,
    'author': author,
    'feedUrl': feedUrl,
    'artworkUrl': artworkUrl,
    'category': category.name,
    'levelTag': levelTag,
    'description': description,
    'isCurated': isCurated,
  };

  static PodcastShow? fromJson(Map<dynamic, dynamic> json) {
    final feedUrl = (json['feedUrl'] ?? json['feed_url'] ?? '')
        .toString()
        .trim();
    if (feedUrl.isEmpty) return null;
    final title = (json['title'] ?? '').toString().trim();
    final id = (json['id'] ?? feedUrl).toString().trim();
    return PodcastShow(
      id: id.isEmpty ? feedUrl : id,
      title: title.isEmpty ? '未命名播客' : title,
      titleZh: (json['titleZh'] ?? json['title_zh'] ?? '').toString().trim(),
      author: (json['author'] ?? '').toString().trim(),
      feedUrl: feedUrl,
      artworkUrl: (json['artworkUrl'] ?? json['artwork_url'] ?? '')
          .toString()
          .trim(),
      category: PodcastCategoryLabel.fromName(json['category']),
      levelTag: (json['levelTag'] ?? json['genre'] ?? '').toString().trim(),
      description: (json['description'] ?? '').toString().trim(),
      isCurated: json['isCurated'] == true,
    );
  }
}

class PodcastEpisode {
  const PodcastEpisode({
    required this.index,
    required this.guid,
    required this.title,
    this.titleZh = '',
    required this.audioUrl,
    this.artworkUrl = '',
    required this.publishedAt,
    required this.durationSeconds,
    required this.summary,
    required this.showTitle,
    required this.feedUrl,
  });

  final int index;
  final String guid;
  final String title;
  final String titleZh;
  final String audioUrl;
  final String artworkUrl;
  final String publishedAt;
  final double durationSeconds;
  final String summary;
  final String showTitle;
  final String feedUrl;

  /// 搜索结果优先展示中文译名（若已翻译），否则回退到英文原标题。
  String get displayTitle => titleZh.isNotEmpty ? titleZh : title;

  Duration get duration => Duration(seconds: durationSeconds.round());

  Map<String, Object?> toJson() => {
    'index': index,
    'guid': guid,
    'title': title,
    if (titleZh.isNotEmpty) 'titleZh': titleZh,
    'audioUrl': audioUrl,
    'artworkUrl': artworkUrl,
    'publishedAt': publishedAt,
    'durationSeconds': durationSeconds,
    'summary': summary,
    'showTitle': showTitle,
    'feedUrl': feedUrl,
  };

  static PodcastEpisode? fromJson(Map<dynamic, dynamic> json) {
    final audioUrl = (json['audioUrl'] ?? json['audio_url'] ?? '')
        .toString()
        .trim();
    if (audioUrl.isEmpty) return null;
    final duration = (json['durationSeconds'] ?? json['duration_seconds']);
    return PodcastEpisode(
      index: (json['index'] as num?)?.toInt() ?? 1,
      guid: (json['guid'] ?? audioUrl).toString().trim(),
      title: (json['title'] ?? '未命名单集').toString().trim(),
      titleZh: (json['titleZh'] ?? json['title_zh'] ?? '').toString().trim(),
      audioUrl: audioUrl,
      artworkUrl: (json['artworkUrl'] ?? json['artwork_url'] ?? '')
          .toString()
          .trim(),
      publishedAt: (json['publishedAt'] ?? json['published_at'] ?? '')
          .toString()
          .trim(),
      durationSeconds: duration is num ? duration.toDouble() : 0,
      summary: (json['summary'] ?? '').toString().trim(),
      showTitle: (json['showTitle'] ?? json['show_title'] ?? '英文播客')
          .toString()
          .trim(),
      feedUrl: (json['feedUrl'] ?? json['feed_url'] ?? '').toString().trim(),
    );
  }
}

class PodcastFeedResult {
  const PodcastFeedResult({
    required this.kind,
    required this.show,
    required this.episodes,
    this.fromCache = false,
    this.fetchedAt,
    this.etag = '',
    this.lastModified = '',
  });

  final String kind;
  final PodcastShow show;
  final List<PodcastEpisode> episodes;
  final bool fromCache;
  final DateTime? fetchedAt;
  final String etag;
  final String lastModified;

  bool get isSingleAudio => kind == 'single_audio';

  PodcastFeedResult copyWith({
    String? kind,
    PodcastShow? show,
    List<PodcastEpisode>? episodes,
    bool? fromCache,
    DateTime? fetchedAt,
    String? etag,
    String? lastModified,
  }) {
    return PodcastFeedResult(
      kind: kind ?? this.kind,
      show: show ?? this.show,
      episodes: episodes ?? this.episodes,
      fromCache: fromCache ?? this.fromCache,
      fetchedAt: fetchedAt ?? this.fetchedAt,
      etag: etag ?? this.etag,
      lastModified: lastModified ?? this.lastModified,
    );
  }

  Map<String, Object?> toJson() => {
    'kind': kind,
    'show': show.toJson(),
    'episodes': episodes.map((episode) => episode.toJson()).toList(),
    if (etag.isNotEmpty) 'etag': etag,
    if (lastModified.isNotEmpty) 'lastModified': lastModified,
  };

  static PodcastFeedResult? fromJson(Map<dynamic, dynamic> json) {
    final rawShow = json['show'];
    final rawEpisodes = json['episodes'];
    if (rawShow is! Map || rawEpisodes is! List) return null;
    final show = PodcastShow.fromJson(rawShow);
    if (show == null) return null;
    final episodes = <PodcastEpisode>[];
    for (final item in rawEpisodes) {
      if (item is Map) {
        final episode = PodcastEpisode.fromJson(item);
        if (episode != null) episodes.add(episode);
      }
    }
    return PodcastFeedResult(
      kind: (json['kind'] ?? 'podcast').toString(),
      show: show,
      episodes: List<PodcastEpisode>.unmodifiable(episodes),
      etag: (json['etag'] ?? '').toString().trim(),
      lastModified: (json['lastModified'] ?? json['last_modified'] ?? '')
          .toString()
          .trim(),
    );
  }
}

class PodcastSearchResult {
  const PodcastSearchResult({
    this.query = '',
    this.shows = const [],
    this.episodes = const [],
    this.translatedTerms = const [],
  });

  final String query;
  final List<PodcastShow> shows;
  final List<PodcastEpisode> episodes;
  final List<String> translatedTerms;

  bool get isEmpty => shows.isEmpty && episodes.isEmpty;

  Map<String, Object?> toJson() => {
    'query': query,
    'translatedTerms': translatedTerms,
    'results': shows.map((show) => show.toJson()).toList(),
    'episodes': episodes.map((episode) => episode.toJson()).toList(),
  };
}

class ProbeEpisodeItem {
  const ProbeEpisodeItem({
    required this.index,
    required this.title,
    required this.durationSeconds,
    required this.url,
    this.page,
    this.audioUrl = '',
    this.series = '',
    this.guid = '',
    this.feedUrl = '',
    this.isDirectAudio = false,
  });

  final int index;
  final String title;
  final double durationSeconds;
  final String url;
  final int? page;
  final String audioUrl;
  final String series;
  final String guid;
  final String feedUrl;
  final bool isDirectAudio;

  Duration get duration => Duration(seconds: durationSeconds.round());
}

class ProbeEpisodesResult {
  const ProbeEpisodesResult({
    required this.kind,
    required this.title,
    required this.defaultIndex,
    required this.episodes,
  });

  final String kind;
  final String title;
  final int defaultIndex;
  final List<ProbeEpisodeItem> episodes;
}
