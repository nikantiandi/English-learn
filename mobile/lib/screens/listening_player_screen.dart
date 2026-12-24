import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:provider/provider.dart';

import '../models/models.dart';
import '../services/listening_audio_handler.dart';
import '../services/mobile_cloud_client.dart';
import '../services/mobile_offline_dictionary.dart';
import '../state/mobile_app_state.dart';
import '../theme/mobile_theme.dart';
import '../widgets/word_lookup_sheet.dart';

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

const _speeds = [0.75, 1.0, 1.15, 1.25, 1.5];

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
  });

  final MobileListeningEpisode episode;
  final bool autoPrepare;

  @override
  State<ListeningPlayerScreen> createState() => _ListeningPlayerScreenState();
}

class _ListeningPlayerScreenState extends State<ListeningPlayerScreen> {
  final _scrollCtrl = ScrollController();
  final Map<int, GlobalKey> _sentenceKeys = {};
  late final ListeningPlaybackController _playback;
  late final MobileAppState _appState;

  late ListeningDisplayMode _mode;
  late bool _lookupEnabled;
  bool _onlyStarred = false;
  bool _preparing = false;
  double? _downloadFraction;
  String? _loadError;
  MobileDownloadCancelToken? _prepareCancelToken;

  final Set<int> _peekedIndices = <int>{};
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
    _onlyStarred = _playback.currentEpisode?.id == widget.episode.id
        ? _playback.onlyStarredPlayback
        : false;
    _playback.addListener(_onPlaybackTick);
    if (widget.autoPrepare) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _prepareIfNeeded());
    }
  }

  @override
  void dispose() {
    _prepareCancelToken?.cancel();
    _prepareCancelToken = null;
    _playback.removeListener(_onPlaybackTick);
    _scrollCtrl.dispose();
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
      if (!userRecentlyScrolled) {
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
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _scrollToSentence(_playback.activeSentenceIndex, animate: false);
        }
      });
      return;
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

  Future<void> _openWordLookup(MobileSubtitleItem item, String word) async {
    if (_playback.isPlaying) {
      await _playback.pausePlayback();
    }
    if (!mounted) return;
    await showWordLookupSheet(
      context: context,
      word: word,
      sourceType: 'listening',
      sentence: item.text,
      sentenceTranslation: item.zh,
      sourceId: widget.episode.id,
      sourceTitle: widget.episode.title,
    );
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
            padding: const EdgeInsets.symmetric(vertical: 9),
            child: OutlinedButton(
              onPressed: _cycleMode,
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                minimumSize: const Size(48, 36),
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
              if (action == 'lookup') {
                _toggleLookupEnabled();
              } else if (action == 'delete') {
                _confirmDelete();
              }
            },
            itemBuilder: (_) => [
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

          return Container(
            key: _keyForSentence(idx),
            decoration: BoxDecoration(
              color: active ? palette.greenSoft : palette.panel,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: active ? palette.greenBorder : palette.cardBorder,
                width: active ? 1.4 : 1.0,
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
                                    setState(() {
                                      if (isPeeked) {
                                        _peekedIndices.remove(idx);
                                      } else {
                                        _peekedIndices.add(idx);
                                      }
                                    });
                                  },
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: palette.panelTint,
                                      borderRadius: BorderRadius.circular(999),
                                      border: Border.all(
                                        color: palette.cardBorder,
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          isPeeked
                                              ? Icons.visibility_off_outlined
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
                              style: TextStyle(
                                fontSize: 16,
                                height: 1.5,
                                color: palette.ink,
                                fontWeight:
                                    active ? FontWeight.w600 : FontWeight.w400,
                              ),
                              onWordTap: (word) => _openWordLookup(item, word),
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
    final sleepRem = _playback.sleepTimerRemaining;
    final hasSleep = sleepRem != null || _playback.sleepAtEpisodeEnd;

    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
        decoration: BoxDecoration(
          color: palette.panel,
          border: Border(top: BorderSide(color: palette.cardBorder)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Text(
                  _clockText(displayPos),
                  style: TextStyle(fontSize: 11.5, color: palette.muted),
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
                  style: TextStyle(fontSize: 11.5, color: palette.muted),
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
                FilledButton(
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
            Row(
              children: [
                Expanded(
                  child: Tooltip(
                    message: '单句循环',
                    child: InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: _playback.toggleSingleLoop,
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
                              size: 18,
                              color: _playback.singleSentenceLoop
                                  ? palette.greenDeep
                                  : palette.muted,
                            ),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                '单句循环',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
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
                const SizedBox(width: 6),
                Expanded(
                  child: PopupMenuButton<double>(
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
                            size: 17,
                            color: palette.greenDeep,
                          ),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              '${_playback.speed}x',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: palette.greenDeep,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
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
                              ? Border.all(color: palette.highlightBorder)
                              : null,
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.bedtime_outlined,
                              size: 17,
                              color: hasSleep
                                  ? palette.starActive
                                  : palette.muted,
                            ),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                hasSleep
                                    ? (sleepRem != null
                                        ? _clockText(sleepRem)
                                        : '本集完')
                                    : '定时',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: hasSleep
                                      ? FontWeight.w700
                                      : FontWeight.w500,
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
                ),
              ],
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
    this.style,
  });

  final String text;
  final TextStyle? style;
  final bool lookupEnabled;
  final Set<String> savedLemmas;
  final Color accentColor;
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
        final savedStyle = _isSavedWord(word)
            ? TextStyle(
                decoration: TextDecoration.underline,
                decorationColor: widget.accentColor,
                decorationStyle: TextDecorationStyle.dotted,
                decorationThickness: 1.8,
              )
            : null;
        spans.add(TextSpan(text: word, style: savedStyle, recognizer: recognizer));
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
