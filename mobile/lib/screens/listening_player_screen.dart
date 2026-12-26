import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:provider/provider.dart';

import '../models/models.dart';
import '../services/listening_audio_handler.dart';
import '../services/mobile_cloud_client.dart';
import '../services/mobile_offline_dictionary.dart';
import '../state/mobile_app_state.dart';
import '../theme/mobile_theme.dart';
import '../widgets/cellular_download_guard.dart';
import '../widgets/word_lookup_sheet.dart';
import 'article_reader_screen.dart';

enum ListeningDisplayMode {
  bilingual('bilingual', '双语'),
  englishOnly('englishOnly', '纯英'),
  blind('blind', '盲听');

  const ListeningDisplayMode(this.code, this.label);

  final String code;
  final String label;

  static ListeningDisplayMode fromCode(String raw) {
    for (final m in values) {
      if (m.code == raw) return m;
    }
    return ListeningDisplayMode.bilingual;
  }
}

const _speeds = [0.5, 0.75, 0.85, 1.0, 1.15, 1.25, 1.5, 1.75, 2.0];

String formatSubtitlesAsArticleContent(List<MobileSubtitleItem> subtitles) {
  final sentences = [
    for (final s in subtitles)
      if (s.text.trim().isNotEmpty) s.text.trim(),
  ];
  if (sentences.isEmpty) return '';
  final paragraphs = <String>[];
  for (var i = 0; i < sentences.length; i += 4) {
    final end = i + 4 < sentences.length ? i + 4 : sentences.length;
    paragraphs.add(sentences.sublist(i, end).join(' '));
  }
  return paragraphs.join('\n\n');
}

String _clockText(Duration d) {
  final totalSec = d.inSeconds.clamp(0, 999999);
  final m = totalSec ~/ 60;
  final s = totalSec % 60;
  return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
}

class ListeningPlayerScreen extends StatefulWidget {
  const ListeningPlayerScreen({
    super.key,
    required this.episode,
    this.autoPrepare = true,
    this.initialSentenceIndex,
  });

  final MobileListeningEpisode episode;
  final bool autoPrepare;
  final int? initialSentenceIndex;

  @override
  State<ListeningPlayerScreen> createState() => _ListeningPlayerScreenState();
}

class _ListeningPlayerScreenState extends State<ListeningPlayerScreen> {
  final _scrollCtrl = ScrollController();
  final _searchCtrl = TextEditingController();
  final Map<int, GlobalKey> _sentenceKeys = {};
  late final ListeningPlaybackController _playback;
  late final MobileAppState _appState;

  late ListeningDisplayMode _mode;
  late bool _lookupEnabled;
  late bool _autoFollow;
  bool _onlyStarred = false;
  bool _preparing = false;
  double? _downloadFraction;
  String? _loadError;
  MobileDownloadCancelToken? _prepareCancelToken;

  bool _showSubtitleSearch = false;
  String _subtitleSearchQuery = '';
  List<int> _subtitleMatchIndices = const [];
  int _subtitleMatchCursor = 0;

  final Set<int> _peekedIndices = <int>{};
  int? _activeLookupSentenceIndex;
  String? _activeLookupWord;
  int _lastScrolledActiveIndex = -1;
  DateTime? _lastUserScrollAt;
  bool _showLocateButton = false;
  double? _draggingSliderFraction;

  @override
  void initState() {
    super.initState();
    _appState = context.read<MobileAppState>();
    _playback = _appState.playback;
    _mode = ListeningDisplayMode.fromCode(_appState.listeningDisplayMode);
    _lookupEnabled = _appState.listeningLookupEnabled;
    _autoFollow = _appState.listeningAutoFollow;
    _onlyStarred = _playback.currentEpisode?.id == widget.episode.id
        ? _playback.onlyStarredPlayback
        : false;
    _playback.addListener(_onPlaybackTick);
    if (widget.autoPrepare) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _prepareIfNeeded());
    } else if (widget.initialSentenceIndex != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _applyInitialSentenceIfNeeded();
      });
    }
  }

  bool _appliedInitialSentence = false;

  Future<void> _applyInitialSentenceIfNeeded() async {
    if (_appliedInitialSentence) return;
    final target = widget.initialSentenceIndex;
    if (target == null) return;
    if (_playback.currentEpisode?.id != widget.episode.id ||
        _playback.subtitles.isEmpty) {
      return;
    }
    _appliedInitialSentence = true;
    final clamped = target.clamp(0, _playback.subtitles.length - 1);
    await _playback.jumpToSentence(clamped, autoPlay: false);
    if (mounted) {
      await _scrollToSentence(clamped, animate: false);
    }
  }

  @override
  void dispose() {
    _prepareCancelToken?.cancel();
    _prepareCancelToken = null;
    _playback.removeListener(_onPlaybackTick);
    _scrollCtrl.dispose();
    _searchCtrl.dispose();
    _appState.scheduleAutoSync();
    super.dispose();
  }

  void _onPlaybackTick() {
    if (!mounted) return;
    if (_playback.currentEpisode?.id != widget.episode.id) return;
    final activeIdx = _playback.activeSentenceIndex;
    if (activeIdx != _lastScrolledActiveIndex) {
      _lastScrolledActiveIndex = activeIdx;
      final userRecentlyScrolled = _lastUserScrollAt != null &&
          DateTime.now().difference(_lastUserScrollAt!) <
              const Duration(seconds: 4);
      if (_autoFollow && !userRecentlyScrolled) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _scrollToSentence(activeIdx, animate: true);
        });
      } else if (!_showLocateButton) {
        setState(() => _showLocateButton = true);
      }
    }
  }

  GlobalKey _keyForSentence(int index) {
    return _sentenceKeys.putIfAbsent(
      index,
      () => GlobalKey(debugLabel: 'listen-sent-$index'),
    );
  }

  Future<void> _scrollToSentence(int index, {bool animate = true}) async {
    final key = _sentenceKeys[index];
    final ctx = key?.currentContext;
    if (ctx != null) {
      await Scrollable.ensureVisible(
        ctx,
        duration: animate ? const Duration(milliseconds: 260) : Duration.zero,
        curve: Curves.easeOutCubic,
        alignment: 0.25,
      );
      if (mounted && _showLocateButton) {
        setState(() => _showLocateButton = false);
      }
      return;
    }
    if (!_scrollCtrl.hasClients) return;
    final subs = _playback.subtitles;
    if (subs.isEmpty) return;
    double fraction;
    if (_onlyStarred) {
      final stars = _playback.starredIndices;
      final visible = <int>[
        for (var i = 0; i < subs.length; i++)
          if (stars.contains(i)) i,
      ];
      if (visible.length <= 1) return;
      final pos = visible.indexOf(index);
      if (pos < 0) return;
      fraction = pos / (visible.length - 1);
    } else {
      if (subs.length <= 1) return;
      fraction = index.clamp(0, subs.length - 1) / (subs.length - 1);
    }
    final targetOffset = fraction * _scrollCtrl.position.maxScrollExtent;
    if (animate) {
      await _scrollCtrl.animateTo(
        targetOffset,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
    } else {
      _scrollCtrl.jumpTo(targetOffset);
    }
    if (mounted && _showLocateButton) {
      setState(() => _showLocateButton = false);
    }
  }

  void _cancelPreparing() {
    _prepareCancelToken?.cancel();
  }

  Future<void> _prepareIfNeeded() async {
    if (_playback.currentEpisode?.id == widget.episode.id &&
        _playback.subtitles.isNotEmpty) {
      await _applyInitialSentenceIfNeeded();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _scrollToSentence(_playback.activeSentenceIndex, animate: false);
        }
      });
      return;
    }
    if (!_appState.isEpisodeCached(widget.episode)) {
      final proceed = await confirmCellularDownloadIfNeeded(
        context,
        _appState,
        totalBytes: widget.episode.audioSizeBytes,
        description: '缓存精听音频「${widget.episode.title}」',
      );
      if (!proceed) {
        if (mounted) {
          setState(() {
            _preparing = false;
            _loadError = '已取消移动数据下载，连接 Wi-Fi 后点击重试即可加载。';
          });
        }
        return;
      }
    }
    _prepareCancelToken?.cancel();
    final cancelToken = MobileDownloadCancelToken();
    _prepareCancelToken = cancelToken;
    setState(() {
      _preparing = true;
      _loadError = null;
      _downloadFraction = null;
    });
    try {
      await _appState.openEpisodeInPlayer(
        widget.episode,
        cancelToken: cancelToken,
        onDownloadProgress: (received, total) {
          if (!mounted || cancelToken.isCancelled) return;
          setState(() {
            _downloadFraction =
                total > 0 ? (received / total).clamp(0.0, 1.0) : null;
          });
        },
      );
      if (mounted && !cancelToken.isCancelled) {
        await _applyInitialSentenceIfNeeded();
        if (!mounted) return;
        setState(() => _preparing = false);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            _scrollToSentence(_playback.activeSentenceIndex, animate: false);
          }
        });
      }
    } on MobileDownloadCancelledException catch (e) {
      if (mounted && _prepareCancelToken == cancelToken) {
        setState(() {
          _preparing = false;
          _loadError = e.message;
        });
      }
    } catch (e) {
      if (mounted && _prepareCancelToken == cancelToken) {
        setState(() {
          _preparing = false;
          _loadError = '$e';
        });
      }
    } finally {
      if (_prepareCancelToken == cancelToken) {
        _prepareCancelToken = null;
      }
    }
  }

  void _cycleMode() {
    HapticFeedback.selectionClick();
    final next = switch (_mode) {
      ListeningDisplayMode.bilingual => ListeningDisplayMode.englishOnly,
      ListeningDisplayMode.englishOnly => ListeningDisplayMode.blind,
      ListeningDisplayMode.blind => ListeningDisplayMode.bilingual,
    };
    setState(() {
      _mode = next;
      _peekedIndices.clear();
    });
    _appState.setListeningDisplayMode(next.code);
  }

  void _toggleSubtitleSearch() {
    setState(() {
      _showSubtitleSearch = !_showSubtitleSearch;
      if (!_showSubtitleSearch) {
        _searchCtrl.clear();
        _subtitleSearchQuery = '';
        _subtitleMatchIndices = const [];
        _subtitleMatchCursor = 0;
      }
    });
  }

  void _onSubtitleSearchChanged(String raw) {
    final q = raw.trim().toLowerCase();
    final subs = _playback.currentEpisode?.id == widget.episode.id
        ? _playback.subtitles
        : const <MobileSubtitleItem>[];
    final matches = <int>[
      if (q.isNotEmpty)
        for (var i = 0; i < subs.length; i++)
          if (subs[i].text.toLowerCase().contains(q) ||
              subs[i].zh.toLowerCase().contains(q))
            i,
    ];
    setState(() {
      _subtitleSearchQuery = raw;
      _subtitleMatchIndices = matches;
      _subtitleMatchCursor = 0;
    });
    if (matches.isNotEmpty) {
      _scrollToSentence(matches.first, animate: true);
    }
  }

  void _stepSubtitleSearch(int delta) {
    if (_subtitleMatchIndices.isEmpty) return;
    final next = (_subtitleMatchCursor + delta + _subtitleMatchIndices.length) %
        _subtitleMatchIndices.length;
    setState(() => _subtitleMatchCursor = next);
    _scrollToSentence(_subtitleMatchIndices[next], animate: true);
  }

  Future<void> _convertTranscriptToArticle() async {
    final loaded = _playback.currentEpisode?.id == widget.episode.id;
    final subs = loaded ? _playback.subtitles : const <MobileSubtitleItem>[];
    final content = formatSubtitlesAsArticleContent(subs);
    if (content.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('当前剧集暂无可转换的英文字幕')),
      );
      return;
    }
    try {
      final created = await _appState.createArticle(
        title: widget.episode.title,
        content: content,
        sourceType: 'transcript',
        sourceName: widget.episode.series,
      );
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
        SnackBar(
          content: const Text('已将精听字幕转为精读文章'),
          action: SnackBarAction(
            label: '立即阅读',
            onPressed: () {
              if (!mounted) return;
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => ArticleReaderScreen(article: created),
                ),
              );
            },
          ),
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('转换失败：$e')),
        );
      }
    }
  }

  void _toggleAutoFollow() {
    final next = !_autoFollow;
    setState(() {
      _autoFollow = next;
      if (next) _lastUserScrollAt = null;
    });
    _appState.setListeningAutoFollow(next);
    if (next) {
      _scrollToSentence(_playback.activeSentenceIndex, animate: true);
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        duration: const Duration(milliseconds: 1400),
        content: Text(next ? '已开启字幕自动跟随' : '已暂停自动跟随（可随时点击定位当前句）'),
      ),
    );
  }

  void _toggleLookupEnabled() {
    final next = !_lookupEnabled;
    setState(() => _lookupEnabled = next);
    _appState.setListeningLookupEnabled(next);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        duration: const Duration(milliseconds: 1400),
        content: Text(
          next ? '已开启点词查词（点句首时间跳转播放）' : '已切换为整句点播（点击句子任意处即可跳转）',
        ),
      ),
    );
  }

  Future<void> _openWordLookup(
    MobileSubtitleItem item,
    int sentenceIndex,
    String word,
  ) async {
    if (_playback.isPlaying) {
      await _playback.pausePlayback();
    }
    if (!mounted) return;
    setState(() {
      _activeLookupSentenceIndex = sentenceIndex;
      _activeLookupWord = word;
    });
    try {
      await showWordLookupSheet(
        context: context,
        word: word,
        sourceType: 'listening',
        sentence: item.text,
        sentenceTranslation: item.zh,
        sourceId: widget.episode.id,
        sourceTitle: widget.episode.title,
        paragraphIndex: sentenceIndex,
      );
    } finally {
      if (mounted) {
        setState(() {
          _activeLookupSentenceIndex = null;
          _activeLookupWord = null;
        });
      }
    }
  }

  Future<void> _openSleepTimerSheet() async {
    final palette = MobileAppPalette.of(context);
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                child: Text(
                  '睡眠定时暂停',
                  style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                ),
              ),
              for (final (label, dur, endOfEp) in const [
                ('关闭定时', null, false),
                ('10 分钟后暂停', Duration(minutes: 10), false),
                ('20 分钟后暂停', Duration(minutes: 20), false),
                ('30 分钟后暂停', Duration(minutes: 30), false),
                ('播完本集后暂停', null, true),
              ])
                ListTile(
                  leading: Icon(
                    dur == null && !endOfEp
                        ? Icons.timer_off_outlined
                        : Icons.bedtime_outlined,
                    color: palette.greenDeep,
                  ),
                  title: Text(label),
                  onTap: () {
                    _playback.setSleepTimer(dur, stopAtEpisodeEnd: endOfEp);
                    Navigator.pop(ctx);
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _confirmDelete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('删除云端剧集'),
        content: const Text('确定从你的云端空间与本地缓存删除这一集精听吗？（不影响电脑端本地素材）'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await _appState.deleteUserEpisode(widget.episode);
      if (mounted) {
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('$e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = MobileAppPalette.of(context);
    final savedLemmas =
        context.select<MobileAppState, Set<String>>((s) => s.savedWordLemmas);

    return Scaffold(
      appBar: AppBar(
        backgroundColor: palette.panel,
        titleSpacing: 4,
        title: Text(
          widget.episode.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: palette.ink,
          ),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: OutlinedButton(
              onPressed: _cycleMode,
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                minimumSize: const Size(48, 48),
                tapTargetSize: MaterialTapTargetSize.padded,
                backgroundColor: palette.greenSoft,
                foregroundColor: palette.greenDeep,
                side: BorderSide(color: palette.greenBorder),
              ),
              child: Text(_mode.label),
            ),
          ),
          IconButton(
            tooltip: _onlyStarred ? '显示全部句子' : '仅看难句',
            onPressed: () {
              final next = !_onlyStarred;
              setState(() => _onlyStarred = next);
              _playback.setOnlyStarredPlayback(next);
            },
            icon: Icon(
              _onlyStarred ? Icons.star : Icons.star_outline,
              color: _onlyStarred ? palette.starActive : palette.inkSoft,
            ),
          ),
          PopupMenuButton<String>(
            tooltip: '更多操作',
            icon: Icon(Icons.more_vert, color: palette.inkSoft),
            onSelected: (action) {
              if (action == 'search') {
                _toggleSubtitleSearch();
              } else if (action == 'to_article') {
                _convertTranscriptToArticle();
              } else if (action == 'auto_follow') {
                _toggleAutoFollow();
              } else if (action == 'lookup') {
                _toggleLookupEnabled();
              } else if (action == 'delete') {
                _confirmDelete();
              }
            },
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 'search',
                child: Row(
                  children: [
                    Icon(
                      _showSubtitleSearch ? Icons.search_off : Icons.search,
                      size: 18,
                      color: palette.greenDeep,
                    ),
                    const SizedBox(width: 8),
                    Text(_showSubtitleSearch ? '关闭字幕搜索' : '搜索字幕'),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'to_article',
                child: Row(
                  children: [
                    Icon(
                      Icons.article_outlined,
                      size: 18,
                      color: palette.greenDeep,
                    ),
                    const SizedBox(width: 8),
                    const Text('转为精读文章'),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'auto_follow',
                child: Row(
                  children: [
                    Icon(
                      _autoFollow ? Icons.my_location : Icons.location_disabled,
                      size: 18,
                      color: _autoFollow ? palette.greenDeep : palette.muted,
                    ),
                    const SizedBox(width: 8),
                    Text(_autoFollow ? '关闭自动跟随' : '开启自动跟随'),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'lookup',
                child: Row(
                  children: [
                    Icon(
                      _lookupEnabled
                          ? Icons.translate
                          : Icons.touch_app_outlined,
                      size: 18,
                      color:
                          _lookupEnabled ? palette.greenDeep : palette.muted,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      _lookupEnabled ? '关闭点词查词' : '开启点词查词',
                    ),
                  ],
                ),
              ),
              if (!widget.episode.isDemo) ...[
                const PopupMenuDivider(),
                PopupMenuItem(
                  value: 'delete',
                  child: Row(
                    children: [
                      Icon(
                        Icons.delete_outline,
                        size: 18,
                        color: palette.danger,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '删除云端剧集',
                        style: TextStyle(color: palette.danger),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(height: 1, color: palette.cardBorder),
        ),
      ),
      body: Column(
        children: [
          if (_showSubtitleSearch)
            Container(
              padding: const EdgeInsets.fromLTRB(12, 6, 6, 6),
              decoration: BoxDecoration(
                color: palette.panel,
                border: Border(bottom: BorderSide(color: palette.cardBorder)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const ValueKey('listening_search_subtitle_field'),
                      controller: _searchCtrl,
                      autofocus: true,
                      onChanged: _onSubtitleSearchChanged,
                      decoration: const InputDecoration(
                        hintText: '搜索英文或中文译文…',
                        prefixIcon: Icon(Icons.search, size: 18),
                        isDense: true,
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                      ),
                    ),
                  ),
                  if (_subtitleSearchQuery.trim().isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: Text(
                        _subtitleMatchIndices.isEmpty
                            ? '0/0'
                            : '${_subtitleMatchCursor + 1}/${_subtitleMatchIndices.length}',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: palette.muted,
                        ),
                      ),
                    ),
                  IconButton(
                    tooltip: '上一处匹配',
                    onPressed: _subtitleMatchIndices.isEmpty
                        ? null
                        : () => _stepSubtitleSearch(-1),
                    icon: Icon(Icons.keyboard_arrow_up, color: palette.inkSoft),
                  ),
                  IconButton(
                    tooltip: '下一处匹配',
                    onPressed: _subtitleMatchIndices.isEmpty
                        ? null
                        : () => _stepSubtitleSearch(1),
                    icon:
                        Icon(Icons.keyboard_arrow_down, color: palette.inkSoft),
                  ),
                  IconButton(
                    tooltip: '关闭字幕搜索',
                    onPressed: _toggleSubtitleSearch,
                    icon: Icon(Icons.close, size: 18, color: palette.muted),
                  ),
                ],
              ),
            ),
          Expanded(
            child: _preparing
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(28),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const CircularProgressIndicator(),
                          const SizedBox(height: 16),
                          Text(
                            _downloadFraction != null
                                ? '正在缓存音频到本地 (${(_downloadFraction! * 100).round()}%)…\n缓存后离线播放零流量'
                                : '正在加载音频与字幕…',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: palette.inkSoft),
                          ),
                          if (_downloadFraction != null) ...[
                            const SizedBox(height: 12),
                            LinearProgressIndicator(value: _downloadFraction),
                          ],
                          const SizedBox(height: 16),
                          OutlinedButton.icon(
                            onPressed: _cancelPreparing,
                            icon: const Icon(Icons.close, size: 17),
                            label: const Text('取消下载'),
                          ),
                        ],
                      ),
                    ),
                  )
                : _loadError != null
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.error_outline,
                                size: 48,
                                color: palette.danger,
                              ),
                              const SizedBox(height: 12),
                              Text(_loadError!, textAlign: TextAlign.center),
                              const SizedBox(height: 16),
                              FilledButton(
                                onPressed: _prepareIfNeeded,
                                child: const Text('重试'),
                              ),
                            ],
                          ),
                        ),
                      )
                    : Stack(
                        children: [
                          ListenableBuilder(
                            listenable: _playback,
                            builder: (ctx, _) {
                              final loaded = _playback.currentEpisode?.id ==
                                  widget.episode.id;
                              final subs = loaded
                                  ? _playback.subtitles
                                  : const <MobileSubtitleItem>[];
                              final stars = loaded
                                  ? _playback.starredIndices
                                  : const <int>{};
                              final activeIdx =
                                  loaded ? _playback.activeSentenceIndex : 0;
                              return _buildSubtitleList(
                                ctx,
                                subtitles: subs,
                                activeIndex: activeIdx,
                                stars: stars,
                                savedLemmas: savedLemmas,
                                onJump: (i) => _playback.jumpToSentence(i),
                                onToggleStar: (i) => _playback.toggleStar(i),
                              );
                            },
                          ),
                          if (_showLocateButton)
                            Positioned(
                              right: 16,
                              bottom: 14,
                              child: FilledButton.tonalIcon(
                                onPressed: () {
                                  _lastUserScrollAt = null;
                                  _scrollToSentence(
                                    _playback.activeSentenceIndex,
                                    animate: true,
                                  );
                                },
                                icon: const Icon(Icons.my_location, size: 16),
                                label: const Text('定位当前句'),
                              ),
                            ),
                        ],
                      ),
          ),
          ListenableBuilder(
            listenable: _playback,
            builder: (ctx, _) => _buildBottomControls(
              ctx,
              _playback.currentEpisode?.id == widget.episode.id,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSubtitleList(
    BuildContext context, {
    required List<MobileSubtitleItem> subtitles,
    required int activeIndex,
    required Set<int> stars,
    required Set<String> savedLemmas,
    required void Function(int) onJump,
    required void Function(int) onToggleStar,
  }) {
    final palette = MobileAppPalette.of(context);
    final visibleIndices = <int>[
      for (var i = 0; i < subtitles.length; i++)
        if (!_onlyStarred || stars.contains(i)) i,
    ];
    if (visibleIndices.isEmpty) {
      return Center(
        child: Text(
          _onlyStarred ? '还没有标星难句，点击右侧星标收藏难句。' : '暂无字幕内容',
          style: TextStyle(color: palette.muted),
        ),
      );
    }

    return NotificationListener<UserScrollNotification>(
      onNotification: (notification) {
        if (notification.direction != ScrollDirection.idle) {
          _lastUserScrollAt = DateTime.now();
          if (!_showLocateButton) {
            setState(() => _showLocateButton = true);
          }
        }
        return false;
      },
      child: ListView.separated(
        controller: _scrollCtrl,
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 24),
        itemCount: visibleIndices.length,
        separatorBuilder: (_, _) => const SizedBox(height: 8),
        itemBuilder: (context, pos) {
          final idx = visibleIndices[pos];
          final item = subtitles[idx];
          final active = idx == activeIndex;
          final starred = stars.contains(idx);
          final isPeeked = _peekedIndices.contains(idx);
          final hideText =
              _mode == ListeningDisplayMode.blind && !isPeeked;
          final isSearchHit = _showSubtitleSearch &&
              _subtitleMatchIndices.isNotEmpty &&
              _subtitleMatchCursor < _subtitleMatchIndices.length &&
              _subtitleMatchIndices[_subtitleMatchCursor] == idx;
          final inAbLoop = _playback.abLoopStartIndex != null &&
              ((_playback.abLoopEndIndex == null &&
                      idx == _playback.abLoopStartIndex) ||
                  (_playback.abLoopEndIndex != null &&
                      idx >= _playback.abLoopStartIndex! &&
                      idx <= _playback.abLoopEndIndex!));

          return Container(
            key: _keyForSentence(idx),
            decoration: BoxDecoration(
              color: active
                  ? palette.greenSoft
                  : (isSearchHit || inAbLoop)
                      ? palette.highlight
                      : palette.panel,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: active
                    ? palette.greenBorder
                    : (isSearchHit || inAbLoop)
                        ? palette.highlightBorder
                        : palette.cardBorder,
                width: (active || isSearchHit) ? 1.4 : 1.0,
              ),
            ),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => onJump(idx),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 6, 11),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              InkWell(
                                borderRadius: BorderRadius.circular(8),
                                onTap: () => onJump(idx),
                                child: Padding(
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 2),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        active
                                            ? Icons.graphic_eq
                                            : Icons.play_arrow_rounded,
                                        size: 14,
                                        color: active
                                            ? palette.greenDeep
                                            : palette.muted,
                                      ),
                                      const SizedBox(width: 3),
                                      Text(
                                        '#${item.index} · ${_clockText(Duration(milliseconds: (item.start * 1000).round()))}',
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w600,
                                          fontFeatures: const [
                                            FontFeature.tabularFigures(),
                                          ],
                                          color: active
                                              ? palette.greenDeep
                                              : palette.muted,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              if (_mode == ListeningDisplayMode.blind) ...[
                                const SizedBox(width: 8),
                                InkWell(
                                  borderRadius: BorderRadius.circular(999),
                                  onTap: () {
                                    HapticFeedback.selectionClick();
                                    setState(() {
                                      if (isPeeked) {
                                        _peekedIndices.remove(idx);
                                      } else {
                                        _peekedIndices.add(idx);
                                      }
                                    });
                                  },
                                  child: ConstrainedBox(
                                    constraints: const BoxConstraints(
                                      minWidth: 48,
                                      minHeight: 48,
                                    ),
                                    child: Center(
                                      widthFactor: 1,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 3,
                                        ),
                                        decoration: BoxDecoration(
                                          color: palette.panelTint,
                                          borderRadius:
                                              BorderRadius.circular(999),
                                          border: Border.all(
                                            color: palette.cardBorder,
                                          ),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(
                                              isPeeked
                                                  ? Icons
                                                      .visibility_off_outlined
                                                  : Icons.visibility_outlined,
                                              size: 13,
                                              color: palette.greenDeep,
                                            ),
                                            const SizedBox(width: 3),
                                            Text(
                                              isPeeked ? '隐藏' : '偷看本句',
                                              style: TextStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.w600,
                                                color: palette.greenDeep,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 5),
                          if (hideText)
                            Text(
                              '（盲听模式 · 点击播放，点「偷看本句」核对原文）',
                              style: TextStyle(
                                color: palette.muted,
                                fontStyle: FontStyle.italic,
                              ),
                            )
                          else
                            _TappableSentenceText(
                              text: item.text,
                              lookupEnabled: _lookupEnabled,
                              savedLemmas: savedLemmas,
                              accentColor: palette.greenDeep,
                              activeHighlightWord:
                                  _activeLookupSentenceIndex == idx
                                      ? _activeLookupWord
                                      : null,
                              style: TextStyle(
                                fontSize: 16,
                                height: 1.5,
                                color: palette.ink,
                                fontWeight:
                                    active ? FontWeight.w600 : FontWeight.w400,
                              ),
                              onWordTap: (word) =>
                                  _openWordLookup(item, idx, word),
                            ),
                          if ((_mode == ListeningDisplayMode.bilingual ||
                                  (_mode == ListeningDisplayMode.blind &&
                                      isPeeked)) &&
                              item.zh.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(
                              item.zh,
                              style: TextStyle(
                                fontSize: 14,
                                color: palette.inkSoft,
                                height: 1.4,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: starred ? '取消难句' : '标为难句',
                      onPressed: () => onToggleStar(idx),
                      icon: Icon(
                        starred ? Icons.star : Icons.star_border,
                        color: starred ? palette.starActive : palette.muted,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildBottomControls(BuildContext context, bool isLoaded) {
    final palette = MobileAppPalette.of(context);
    final durMs = _playback.duration.inMilliseconds.clamp(1, 999999999);
    final posMs = _playback.position.inMilliseconds.clamp(0, durMs);
    final sliderValue = _draggingSliderFraction ?? (isLoaded ? posMs / durMs : 0.0);
    final displayPos = _draggingSliderFraction != null
        ? Duration(milliseconds: (_draggingSliderFraction! * durMs).round())
        : _playback.position;
    final abStart = _playback.abLoopStartIndex;
    final abEnd = _playback.abLoopEndIndex;
    final hasAb = abStart != null;
    final abLabel = abStart == null
        ? 'A-B'
        : abEnd == null
            ? 'A#${abStart + 1}'
            : '#${abStart + 1}-${abEnd + 1}';

    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 6, 14, 10),
        decoration: BoxDecoration(
          color: palette.panel,
          border: Border(top: BorderSide(color: palette.cardBorder)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (hasAb || _playback.pauseAfterEachSentence)
              Container(
                width: double.infinity,
                margin: const EdgeInsets.only(bottom: 4),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: hasAb ? palette.highlight : palette.greenSoft,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: hasAb ? palette.highlightBorder : palette.greenBorder,
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      hasAb ? Icons.repeat : Icons.record_voice_over_outlined,
                      size: 14,
                      color: hasAb ? palette.starActive : palette.greenDeep,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        hasAb
                            ? (abEnd == null
                                ? 'A-B 起点已设 (#${abStart + 1})，跳到终点后再点 A-B'
                                : 'A-B 区间循环中：第 ${abStart + 1} – ${abEnd + 1} 句')
                            : '跟读模式：每句播完自动停顿，点播放继续下一句',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: hasAb ? palette.starActive : palette.greenDeep,
                        ),
                      ),
                    ),
                    InkWell(
                      onTap: hasAb
                          ? _playback.clearAbLoop
                          : _playback.togglePauseAfterEachSentence,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        child: Text(
                          '关闭',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: hasAb
                                ? palette.starActive
                                : palette.greenDeep,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            Row(
              children: [
                Text(
                  _clockText(displayPos),
                  style: TextStyle(
                    fontSize: 11.5,
                    color: palette.muted,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                Expanded(
                  child: Slider(
                    value: sliderValue.clamp(0.0, 1.0),
                    onChangeStart: isLoaded
                        ? (v) => setState(() => _draggingSliderFraction = v)
                        : null,
                    onChanged: isLoaded
                        ? (v) => setState(() => _draggingSliderFraction = v)
                        : null,
                    onChangeEnd: isLoaded
                        ? (v) {
                            setState(() => _draggingSliderFraction = null);
                            _playback.seek(
                              Duration(milliseconds: (v * durMs).round()),
                            );
                          }
                        : null,
                  ),
                ),
                Text(
                  _clockText(_playback.duration),
                  style: TextStyle(
                    fontSize: 11.5,
                    color: palette.muted,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                IconButton(
                  tooltip: '后退 5 秒',
                  onPressed: isLoaded
                      ? () =>
                          _playback.seekRelative(const Duration(seconds: -5))
                      : null,
                  icon: Icon(
                    Icons.replay_5,
                    size: 24,
                    color: palette.inkSoft,
                  ),
                ),
                IconButton(
                  tooltip: '上一句',
                  onPressed: isLoaded ? _playback.previousSentence : null,
                  icon: Icon(
                    Icons.skip_previous,
                    size: 28,
                    color: palette.inkSoft,
                  ),
                ),
                Semantics(
                  button: true,
                  label: _playback.isPlaying ? '暂停播放' : '开始播放',
                  child: FilledButton(
                    onPressed: isLoaded ? _playback.togglePlayPause : null,
                    style: FilledButton.styleFrom(
                      shape: const CircleBorder(),
                      padding: const EdgeInsets.all(13),
                    ),
                    child: Icon(
                      _playback.isPlaying ? Icons.pause : Icons.play_arrow,
                      size: 28,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: '下一句',
                  onPressed: isLoaded ? _playback.nextSentence : null,
                  icon: Icon(
                    Icons.skip_next,
                    size: 28,
                    color: palette.inkSoft,
                  ),
                ),
                IconButton(
                  tooltip: '重播本句',
                  onPressed: isLoaded ? _playback.replayCurrentSentence : null,
                  icon: Icon(
                    Icons.replay,
                    size: 23,
                    color: palette.inkSoft,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            LayoutBuilder(
              builder: (context, constraints) {
                final textScale = MediaQuery.textScalerOf(context).scale(1.0);
                final compactScroll =
                    constraints.maxWidth < 360 || textScale > 1.15;

                Widget wrapChip(Widget child) {
                  if (compactScroll) {
                    return Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minWidth: 66),
                        child: child,
                      ),
                    );
                  }
                  return Expanded(child: child);
                }

                Widget gap() => compactScroll
                    ? const SizedBox.shrink()
                    : const SizedBox(width: 3);

                final rowChildren = <Widget>[
                  wrapChip(
                    Tooltip(
                      message: '单句循环',
                      child: InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: () {
                          HapticFeedback.selectionClick();
                          _playback.toggleSingleLoop();
                        },
                        child: Container(
                          constraints: const BoxConstraints(minHeight: 40),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: _playback.singleSentenceLoop
                                ? palette.greenSoft
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(10),
                            border: _playback.singleSentenceLoop
                                ? Border.all(color: palette.greenBorder)
                                : null,
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.repeat_one,
                                size: 16,
                                color: _playback.singleSentenceLoop
                                    ? palette.greenDeep
                                    : palette.muted,
                              ),
                              const SizedBox(width: 2),
                              Flexible(
                                child: Text(
                                  '单句',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: _playback.singleSentenceLoop
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                    color: _playback.singleSentenceLoop
                                        ? palette.greenDeep
                                        : palette.muted,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  gap(),
                  wrapChip(
                    Tooltip(
                      message: 'A-B 区间循环',
                      child: InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: isLoaded
                            ? () {
                                HapticFeedback.selectionClick();
                                _playback.cycleAbLoop();
                              }
                            : null,
                        child: Container(
                          constraints: const BoxConstraints(minHeight: 40),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: hasAb
                                ? palette.highlight
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(10),
                            border: hasAb
                                ? Border.all(color: palette.highlightBorder)
                                : null,
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.repeat,
                                size: 15,
                                color:
                                    hasAb ? palette.starActive : palette.muted,
                              ),
                              const SizedBox(width: 2),
                              Flexible(
                                child: Text(
                                  abLabel,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: hasAb
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                    color: hasAb
                                        ? palette.starActive
                                        : palette.muted,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  gap(),
                  wrapChip(
                    Tooltip(
                      message: '逐句停顿跟读',
                      child: InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: () {
                          HapticFeedback.selectionClick();
                          _playback.togglePauseAfterEachSentence();
                        },
                        child: Container(
                          constraints: const BoxConstraints(minHeight: 40),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: _playback.pauseAfterEachSentence
                                ? palette.greenSoft
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(10),
                            border: _playback.pauseAfterEachSentence
                                ? Border.all(color: palette.greenBorder)
                                : null,
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.pause_circle_outline,
                                size: 15,
                                color: _playback.pauseAfterEachSentence
                                    ? palette.greenDeep
                                    : palette.muted,
                              ),
                              const SizedBox(width: 2),
                              Flexible(
                                child: Text(
                                  '跟读',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight:
                                        _playback.pauseAfterEachSentence
                                            ? FontWeight.w700
                                            : FontWeight.w500,
                                    color: _playback.pauseAfterEachSentence
                                        ? palette.greenDeep
                                        : palette.muted,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  gap(),
                  wrapChip(
                    PopupMenuButton<double>(
                      tooltip: '调整语速',
                      onSelected: (spd) => _appState.setListeningSpeed(spd),
                      itemBuilder: (_) => [
                        for (final spd in _speeds)
                          PopupMenuItem(
                            value: spd,
                            child: Row(
                              children: [
                                if (_playback.speed == spd)
                                  Icon(
                                    Icons.check,
                                    size: 16,
                                    color: palette.greenDeep,
                                  )
                                else
                                  const SizedBox(width: 16),
                                const SizedBox(width: 8),
                                Text('${spd}x 语速'),
                              ],
                            ),
                          ),
                      ],
                      child: Container(
                        constraints: const BoxConstraints(minHeight: 40),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: _playback.speed != 1.0
                              ? palette.greenSoft
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(10),
                          border: _playback.speed != 1.0
                              ? Border.all(color: palette.greenBorder)
                              : null,
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.speed,
                              size: 15,
                              color: palette.greenDeep,
                            ),
                            const SizedBox(width: 2),
                            Flexible(
                              child: Text(
                                '${_playback.speed}x',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                  color: palette.greenDeep,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  gap(),
                  wrapChip(
                    ValueListenableBuilder<Duration?>(
                      valueListenable: _playback.sleepTimerListenable,
                      builder: (context, sleepRem, _) {
                        final hasSleep =
                            sleepRem != null || _playback.sleepAtEpisodeEnd;
                        final sleepLabel = hasSleep
                            ? (sleepRem != null
                                ? _clockText(sleepRem)
                                : '本集完')
                            : '定时';
                        return Semantics(
                          button: true,
                          label: hasSleep
                              ? '睡眠定时已开启：$sleepLabel'
                              : '设置睡眠定时暂停',
                          child: Tooltip(
                            message: '睡眠定时暂停',
                            child: InkWell(
                              borderRadius: BorderRadius.circular(10),
                              onTap: _openSleepTimerSheet,
                              child: Container(
                                constraints: const BoxConstraints(minHeight: 40),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: hasSleep
                                      ? palette.highlight
                                      : Colors.transparent,
                                  borderRadius: BorderRadius.circular(10),
                                  border: hasSleep
                                      ? Border.all(
                                          color: palette.highlightBorder,
                                        )
                                      : null,
                                ),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.bedtime_outlined,
                                      size: 15,
                                      color: hasSleep
                                          ? palette.starActive
                                          : palette.muted,
                                    ),
                                    const SizedBox(width: 2),
                                    Flexible(
                                      child: Text(
                                        sleepLabel,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: hasSleep
                                              ? FontWeight.w700
                                              : FontWeight.w500,
                                          fontFeatures: const [
                                            FontFeature.tabularFigures(),
                                          ],
                                          color: hasSleep
                                              ? palette.starActive
                                              : palette.muted,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ];

                if (compactScroll) {
                  return SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(children: rowChildren),
                  );
                }
                return Row(children: rowChildren);
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _TappableSentenceText extends StatefulWidget {
  const _TappableSentenceText({
    required this.text,
    required this.onWordTap,
    required this.lookupEnabled,
    required this.savedLemmas,
    required this.accentColor,
    this.activeHighlightWord,
    this.style,
  });

  final String text;
  final TextStyle? style;
  final bool lookupEnabled;
  final Set<String> savedLemmas;
  final Color accentColor;
  final String? activeHighlightWord;
  final void Function(String word) onWordTap;

  @override
  State<_TappableSentenceText> createState() => _TappableSentenceTextState();
}

class _TappableSentenceTextState extends State<_TappableSentenceText> {
  static final _tokenRegex =
      RegExp(r"([A-Za-z]+(?:['’-][A-Za-z]+)*)|([^A-Za-z]+)");
  final List<TapGestureRecognizer> _recognizers = [];
  List<InlineSpan> _spans = const [];

  @override
  void initState() {
    super.initState();
    _rebuildSpans();
  }

  @override
  void didUpdateWidget(covariant _TappableSentenceText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text != widget.text ||
        oldWidget.lookupEnabled != widget.lookupEnabled ||
        oldWidget.accentColor != widget.accentColor ||
        oldWidget.activeHighlightWord != widget.activeHighlightWord ||
        !setEquals(oldWidget.savedLemmas, widget.savedLemmas)) {
      _rebuildSpans();
    }
  }

  void _disposeRecognizers() {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
  }

  bool _isSavedWord(String word) {
    if (widget.savedLemmas.isEmpty) return false;
    for (final c in buildMobileWordCandidates(word)) {
      if (widget.savedLemmas.contains(c)) return true;
    }
    return false;
  }

  void _rebuildSpans() {
    _disposeRecognizers();
    final spans = <InlineSpan>[];
    for (final match in _tokenRegex.allMatches(widget.text)) {
      final word = match.group(1);
      final other = match.group(2);
      if (word != null) {
        TapGestureRecognizer? recognizer;
        if (widget.lookupEnabled) {
          recognizer = TapGestureRecognizer()
            ..onTap = () => widget.onWordTap(word);
          _recognizers.add(recognizer);
        }
        TextStyle? tokenStyle;
        final activeWord = widget.activeHighlightWord?.trim().toLowerCase();
        if (activeWord != null &&
            activeWord.isNotEmpty &&
            word.toLowerCase() == activeWord) {
          tokenStyle = TextStyle(
            backgroundColor: widget.accentColor.withValues(alpha: 0.22),
            fontWeight: FontWeight.w700,
          );
        }
        if (_isSavedWord(word)) {
          final savedStyle = TextStyle(
            decoration: TextDecoration.underline,
            decorationColor: widget.accentColor,
            decorationStyle: TextDecorationStyle.dotted,
            decorationThickness: 1.8,
          );
          tokenStyle = tokenStyle?.merge(savedStyle) ?? savedStyle;
        }
        spans.add(
          TextSpan(text: word, style: tokenStyle, recognizer: recognizer),
        );
      } else if (other != null) {
        spans.add(TextSpan(text: other));
      }
    }
    _spans = spans;
  }

  @override
  void dispose() {
    _disposeRecognizers();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Text.rich(TextSpan(style: widget.style, children: _spans));
  }
}
