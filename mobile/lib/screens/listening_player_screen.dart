// ignore: deprecated_member_use
import 'package:flutter/gestures.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/models.dart';
import '../state/mobile_app_state.dart';
import '../widgets/word_lookup_sheet.dart';

enum ListeningDisplayMode { bilingual, englishOnly, blind }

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
  ListeningDisplayMode _mode = ListeningDisplayMode.bilingual;
  bool _onlyStarred = false;
  bool _preparing = false;
  double? _downloadFraction;
  String? _loadError;

  @override
  void initState() {
    super.initState();
    if (widget.autoPrepare) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _prepareIfNeeded());
    }
  }

  Future<void> _prepareIfNeeded() async {
    final state = context.read<MobileAppState>();
    if (state.playback.currentEpisode?.id == widget.episode.id &&
        state.playback.subtitles.isNotEmpty) {
      return;
    }
    setState(() {
      _preparing = true;
      _loadError = null;
      _downloadFraction = null;
    });
    try {
      await state.openEpisodeInPlayer(
        widget.episode,
        onDownloadProgress: (received, total) {
          if (!mounted) return;
          setState(() {
            _downloadFraction = total > 0 ? (received / total).clamp(0.0, 1.0) : null;
          });
        },
      );
      if (mounted) {
        setState(() => _preparing = false);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _preparing = false;
          _loadError = '$e';
        });
      }
    }
  }

  String get _modeLabel => switch (_mode) {
        ListeningDisplayMode.bilingual => '双语',
        ListeningDisplayMode.englishOnly => '纯英',
        ListeningDisplayMode.blind => '盲听',
      };

  void _cycleMode() {
    setState(() {
      _mode = switch (_mode) {
        ListeningDisplayMode.bilingual => ListeningDisplayMode.englishOnly,
        ListeningDisplayMode.englishOnly => ListeningDisplayMode.blind,
        ListeningDisplayMode.blind => ListeningDisplayMode.bilingual,
      };
    });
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
      await context.read<MobileAppState>().deleteUserEpisode(widget.episode);
      if (mounted) {
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final playback = context.read<MobileAppState>().playback;
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.episode.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          TextButton(
            onPressed: _cycleMode,
            child: Text(_modeLabel),
          ),
          IconButton(
            tooltip: _onlyStarred ? '显示全部句子' : '仅看难句',
            onPressed: () => setState(() => _onlyStarred = !_onlyStarred),
            icon: Icon(
              _onlyStarred ? Icons.star : Icons.star_outline,
              color: _onlyStarred ? Colors.amber.shade700 : null,
            ),
          ),
          if (!widget.episode.isDemo)
            IconButton(
              tooltip: '删除云端剧集',
              onPressed: _confirmDelete,
              icon: const Icon(Icons.delete_outline),
            ),
        ],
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
                          ),
                          if (_downloadFraction != null) ...[
                            const SizedBox(height: 12),
                            LinearProgressIndicator(value: _downloadFraction),
                          ],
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
                              Icon(Icons.error_outline, size: 48, color: cs.error),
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
                    : Selector<
                        MobileAppState,
                        ({
                          bool isLoaded,
                          int subtitleCount,
                          int activeIndex,
                          int starHash,
                        })>(
                        selector: (_, s) {
                          final p = s.playback;
                          final loaded = p.currentEpisode?.id == widget.episode.id;
                          return (
                            isLoaded: loaded,
                            subtitleCount: loaded ? p.subtitles.length : 0,
                            activeIndex: loaded ? p.activeSentenceIndex : 0,
                            starHash: loaded
                                ? Object.hashAll(p.starredIndices)
                                : 0,
                          );
                        },
                        builder: (ctx, snap, _) {
                          final subs = snap.isLoaded
                              ? playback.subtitles
                              : const <MobileSubtitleItem>[];
                          final stars = snap.isLoaded
                              ? playback.starredIndices
                              : const <int>{};
                          return _buildSubtitleList(
                            ctx,
                            subtitles: subs,
                            activeIndex: snap.activeIndex,
                            stars: stars,
                            onJump: (i) => playback.jumpToSentence(i),
                            onToggleStar: (i) => playback.toggleStar(i),
                          );
                        },
                      ),
          ),
          Consumer<MobileAppState>(
            builder: (ctx, s, _) => _buildBottomControls(
              ctx,
              s.playback.currentEpisode?.id == widget.episode.id,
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
    required void Function(int) onJump,
    required void Function(int) onToggleStar,
  }) {
    final visibleIndices = <int>[
      for (var i = 0; i < subtitles.length; i++)
        if (!_onlyStarred || stars.contains(i)) i,
    ];
    if (visibleIndices.isEmpty) {
      return Center(
        child: Text(
          _onlyStarred ? '还没有标星难句，点击右侧星标收藏难句。' : '暂无字幕内容',
          style: Theme.of(context).textTheme.bodyMedium,
        ),
      );
    }

    final cs = Theme.of(context).colorScheme;
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 24),
      itemCount: visibleIndices.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, pos) {
        final idx = visibleIndices[pos];
        final item = subtitles[idx];
        final active = idx == activeIndex;
        final starred = stars.contains(idx);
        return Container(
          decoration: BoxDecoration(
            color: active
                ? cs.primaryContainer.withValues(alpha: 0.55)
                : cs.surfaceContainerLow,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: active ? cs.primary : cs.outlineVariant.withValues(alpha: 0.4),
              width: active ? 1.4 : 1.0,
            ),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => onJump(idx),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '#${item.index} · ${_clockText(Duration(milliseconds: (item.start * 1000).round()))}',
                          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                                color: active ? cs.primary : cs.onSurfaceVariant,
                              ),
                        ),
                        const SizedBox(height: 4),
                        if (_mode == ListeningDisplayMode.blind)
                          Text(
                            '（盲听模式 · 点击播放此句）',
                            style: TextStyle(
                              color: cs.onSurfaceVariant,
                              fontStyle: FontStyle.italic,
                            ),
                          )
                        else
                          _TappableSentenceText(
                            text: item.text,
                            style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                                  height: 1.45,
                                  fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                                ),
                            onWordTap: (word) {
                              showWordLookupSheet(
                                context: context,
                                word: word,
                                sourceType: 'listening',
                                sentence: item.text,
                                sentenceTranslation: item.zh,
                                sourceId: widget.episode.id,
                                sourceTitle: widget.episode.title,
                              );
                            },
                          ),
                        if (_mode == ListeningDisplayMode.bilingual &&
                            item.zh.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            item.zh,
                            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                  color: cs.onSurfaceVariant,
                                  height: 1.35,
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
                      color: starred ? Colors.amber.shade700 : cs.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildBottomControls(BuildContext context, bool isLoaded) {
    final playback = context.watch<MobileAppState>().playback;
    final cs = Theme.of(context).colorScheme;
    final durMs = playback.duration.inMilliseconds.clamp(1, 999999999);
    final posMs = playback.position.inMilliseconds.clamp(0, durMs);

    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        decoration: BoxDecoration(
          color: cs.surfaceContainer,
          border: Border(top: BorderSide(color: cs.outlineVariant)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Text(
                  _clockText(playback.position),
                  style: Theme.of(context).textTheme.labelSmall,
                ),
                Expanded(
                  child: Slider(
                    value: isLoaded ? posMs / durMs : 0.0,
                    onChanged: isLoaded
                        ? (v) => playback.seek(
                              Duration(milliseconds: (v * durMs).round()),
                            )
                        : null,
                  ),
                ),
                Text(
                  _clockText(playback.duration),
                  style: Theme.of(context).textTheme.labelSmall,
                ),
              ],
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                IconButton(
                  tooltip: '单句循环',
                  onPressed: playback.toggleSingleLoop,
                  icon: Icon(
                    Icons.repeat_one,
                    color: playback.singleSentenceLoop
                        ? cs.primary
                        : cs.onSurfaceVariant,
                  ),
                ),
                IconButton(
                  tooltip: '上一句',
                  onPressed: isLoaded ? playback.previousSentence : null,
                  icon: const Icon(Icons.skip_previous, size: 30),
                ),
                FilledButton(
                  onPressed: isLoaded ? playback.togglePlayPause : null,
                  style: FilledButton.styleFrom(
                    shape: const CircleBorder(),
                    padding: const EdgeInsets.all(14),
                  ),
                  child: Icon(
                    playback.isPlaying ? Icons.pause : Icons.play_arrow,
                    size: 30,
                  ),
                ),
                IconButton(
                  tooltip: '下一句',
                  onPressed: isLoaded ? playback.nextSentence : null,
                  icon: const Icon(Icons.skip_next, size: 30),
                ),
                TextButton(
                  onPressed: () {
                    final idx = _speeds.indexOf(playback.speed);
                    final next = _speeds[(idx + 1) % _speeds.length];
                    playback.setSpeed(next);
                  },
                  child: Text('${playback.speed}x'),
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
    this.style,
  });

  final String text;
  final TextStyle? style;
  final void Function(String word) onWordTap;

  @override
  State<_TappableSentenceText> createState() => _TappableSentenceTextState();
}

class _TappableSentenceTextState extends State<_TappableSentenceText> {
  static final _tokenRegex = RegExp(r"([A-Za-z]+(?:['-][A-Za-z]+)*)|([^A-Za-z]+)");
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
    if (oldWidget.text != widget.text) {
      _rebuildSpans();
    }
  }

  void _disposeRecognizers() {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
  }

  void _rebuildSpans() {
    _disposeRecognizers();
    final spans = <InlineSpan>[];
    for (final match in _tokenRegex.allMatches(widget.text)) {
      final word = match.group(1);
      final other = match.group(2);
      if (word != null) {
        final recognizer = TapGestureRecognizer()
          ..onTap = () => widget.onWordTap(word);
        _recognizers.add(recognizer);
        spans.add(TextSpan(text: word, recognizer: recognizer));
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
