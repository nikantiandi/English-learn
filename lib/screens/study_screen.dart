import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';
import 'package:provider/provider.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';

import '../models.dart';
import '../practice/services/practice_ai_service.dart';
import '../reading/application/reading_controller.dart';
import '../reading/domain/models.dart'
    show ReadingSourceType, SavedWordSourceType;
import '../reading/domain/text_utils.dart' show normalizeReadingLemma;
import '../services/app_http_client.dart';
import '../services/app_logger.dart';
import '../services/cloud_sync_service.dart';
import '../services/cloud_sync_store.dart';
import '../services/listening_progress_service.dart';
import '../services/offline_dictionary_service.dart';
import '../services/pronunciation_service.dart';
import '../services/word_lookup_service.dart';
import '../state/app_state.dart';
import '../study_playback.dart';
import '../theme.dart';
import '../utils.dart';
import '../widgets/study/study_header.dart';
import '../widgets/study/study_player_dock.dart';
import '../widgets/study/study_toolbar.dart';
import '../widgets/study/study_widgets.dart';
import '../widgets/study_word_popover.dart';
import '../widgets/ui_primitives.dart';

part 'study/study_word_lookup_mixin.dart';
part 'study/study_episode_loader_mixin.dart';
part 'study/study_playback_mixin.dart';
part 'study/study_shortcuts_mixin.dart';

bool shouldShowStudyBackToTop(Iterable<ItemPosition> positions) {
  if (positions.isEmpty) return false;
  for (final pos in positions) {
    if (pos.index == 0) {
      return pos.itemLeadingEdge < -0.05;
    }
  }
  return true;
}

class StudyScreen extends StatefulWidget {
  const StudyScreen({super.key, this.episode, this.wordLookupService});

  final Episode? episode;
  final WordLookupService? wordLookupService;

  @override
  State<StudyScreen> createState() => _StudyScreenState();
}

abstract class _StudyScreenStateBase extends State<StudyScreen> {
  static const _speeds = studySpeeds;

  final ItemScrollController _scroll = ItemScrollController();
  final ItemPositionsListener _itemPositions = ItemPositionsListener.create();
  final ValueNotifier<bool> _showBackToTop = ValueNotifier(false);
  final GlobalKey _listStackKey = GlobalKey();
  final ValueNotifier<Duration> _position = ValueNotifier(Duration.zero);
  final ValueNotifier<int> _positionSeconds = ValueNotifier(0);
  final ValueNotifier<Duration> _duration = ValueNotifier(Duration.zero);
  final ValueNotifier<bool> _playing = ValueNotifier(false);
  final ValueNotifier<bool> _ready = ValueNotifier(false);
  final ValueNotifier<int> _active = ValueNotifier(0);
  final List<StreamSubscription<dynamic>> _subscriptions = [];
  final Map<int, BlindRevealStage> _revealStages = {};
  final Set<int> _starred = {};
  final Map<int, StarredSentenceChange> _starredChanges = {};
  List<int>? _cachedSortedStarred;
  List<int>? _cachedVisibleIndices;

  late final AppState _app;
  ReadingController? _reading;
  late final PronunciationService _pronunciation;
  late final bool _ownsPronunciation;
  late final WordLookupService _wordLookupService;
  late final bool _ownsWordLookupService;
  Player? _player;
  Episode? _episode;
  List<Sentence>? _sentences;
  String? _loadError;
  String? _audioError;
  bool _disposed = false;
  bool _dragging = false;
  bool _progressLoaded = false;
  bool _progressDirty = false;
  bool _switchingAudio = false;
  bool _switchingEpisode = false;
  bool _retryingAudio = false;
  bool _importingReading = false;
  bool _restarting = false;
  bool _openingFiles = false;
  bool _pushingCloud = false;
  bool _cloudSyncLoggedIn = false;
  final CloudSyncStore _cloudSyncStore = CloudSyncStore();
  final CloudSyncService _cloudSyncService = CloudSyncService();
  Widget? _frozenListArea;
  int _loadSeq = 0;

  double _rate = 1.0;
  double _subtitleFontScale = 1.0;
  int _loopPauseMs = 0;
  Timer? _loopPauseTimer;
  double _volume = 100.0;
  bool _muted = false;
  int? _loopIndex;
  int? _stopAfterIndex;
  int? _holdActiveIndex;
  bool _stopAfterArmed = false;
  bool _preSeekInTailWindow = false;
  DateTime? _stopAfterStartedAt;
  DateTime? _lastLoopSeek;
  DateTime? _lastJumpSeek;
  int? _pendingJumpTarget;
  Duration? _pendingSeekTarget;
  Duration? _pendingSeekTargetEnd;
  DateTime? _pendingSeekSetAt;
  bool _pausedAtSentenceEnd = false;
  int? _playbackLastIndex;

  StudyMode _mode = StudyMode.en;
  bool _sentenceBySentence = false;
  bool _autoFollow = true;
  bool _onlyStarred = false;
  bool _showAllHints = false;

  int _maxReachedIndex = 0;
  bool _completed = false;
  int _savedListenedSeconds = 0;
  int _pendingListenedSeconds = 0;
  Timer? _listenTimer;
  int _ticksSinceSave = 0;
  bool _audioBuffering = false;
  Duration? _lastListenPosition;

  bool _wordLookupEnabled = true;
  int? _lookupLineIndex;
  int? _lookupTokenIndex;
  String? _lookupQuery;
  Offset? _lookupAnchorGlobal;
  Offset _lookupDragDelta = Offset.zero;
  bool _lookupPinned = false;
  bool _lookupLoading = false;
  WordLookupResult? _lookupResult;
  String? _lookupError;
  bool _lookupCanRetry = false;
  bool _lookupSaved = false;
  bool _lookupSaving = false;
  String? _lookupContextMeaning;
  bool _lookupContextLoading = false;
  String? _lookupContextError;
  bool _lookupContextSaved = false;
  AiCancelToken? _lookupContextCancelToken;
  int _lookupRequestSeq = 0;
  Timer? _hoverOpenTimer;
  Timer? _hoverCloseTimer;
  bool _pointerOverPopover = false;

  bool _searchOpen = false;
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  List<int> _searchMatches = const [];
  int _searchMatchCursor = 0;

  void _cancelLoopPauseTimer() {
    _loopPauseTimer?.cancel();
    _loopPauseTimer = null;
  }

  void _onPosition(Duration position);
  void _onPlaybackCompleted();
  void _openSearch();
  void _closeSearch();

  void _invalidateIndexCaches() {
    _cachedSortedStarred = null;
    _cachedVisibleIndices = null;
  }

  void _setPosition(Duration value, {bool force = false}) {
    if (force || (value - _position.value).inMilliseconds.abs() >= 80) {
      _position.value = value;
    }
    final seconds = value.inSeconds;
    if (_positionSeconds.value != seconds) {
      _positionSeconds.value = seconds;
    }
  }

  void _onItemPositionsChanged() {
    if (_disposed) return;
    final next = shouldShowStudyBackToTop(_itemPositions.itemPositions.value);
    if (_showBackToTop.value != next) {
      _showBackToTop.value = next;
    }
  }

  void _armPendingSeek(Duration target, {Duration? sentenceEnd}) {
    _pendingSeekTarget = target;
    _pendingSeekTargetEnd = sentenceEnd;
    _pendingSeekSetAt = DateTime.now();
  }

  void _clearPendingSeek() {
    _pendingSeekTarget = null;
    _pendingSeekTargetEnd = null;
    _pendingSeekSetAt = null;
  }

  List<int>? get _restrictedStarredIndices {
    if (!_onlyStarred || _starred.isEmpty) return null;
    return _cachedSortedStarred ??= List<int>.unmodifiable(
      _starred.toList()..sort(),
    );
  }

  List<int> _visibleIndices(List<Sentence> sentences) {
    final cached = _cachedVisibleIndices;
    if (cached != null) return cached;
    final built = !_onlyStarred
        ? List<int>.generate(sentences.length, (i) => i, growable: false)
        : List<int>.unmodifiable([
            for (var i = 0; i < sentences.length; i++)
              if (_starred.contains(i)) i,
          ]);
    _cachedVisibleIndices = built;
    return built;
  }

  void _scrollToRaw(
    int rawIndex, {
    bool jump = false,
    double alignment = 0.28,
  }) {
    final sentences = _sentences;
    if (sentences == null || sentences.isEmpty || !_scroll.isAttached) return;
    final visible = _visibleIndices(sentences);
    if (visible.isEmpty) return;

    var visualIndex = visible.indexOf(rawIndex);
    if (visualIndex < 0) {
      visualIndex = 0;
      for (var i = 0; i < visible.length; i++) {
        if (visible[i] <= rawIndex) {
          visualIndex = i;
        } else {
          break;
        }
      }
    }

    try {
      if (jump) {
        _scroll.jumpTo(index: visualIndex, alignment: alignment);
      } else {
        _scroll.scrollTo(
          index: visualIndex,
          alignment: alignment,
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOutCubic,
        );
      }
    } catch (_) {
      // 列表尚未完成布局时忽略。
    }
  }

  void _scrollToTop() {
    final sentences = _sentences;
    if (sentences == null || sentences.isEmpty || !_scroll.isAttached) return;
    if (_visibleIndices(sentences).isEmpty) return;
    try {
      _scroll.scrollTo(
        index: 0,
        alignment: 0.0,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOutCubic,
      );
    } catch (_) {
      // 列表尚未完成布局时忽略。
    }
  }
}

class _StudyScreenState extends _StudyScreenStateBase
    with
        _StudyWordLookupMixin,
        _StudyEpisodeLoaderMixin,
        _StudyPlaybackMixin,
        _StudyShortcutsMixin {
  @override
  void initState() {
    super.initState();
    _app = context.read<AppState>();
    try {
      _reading = context.read<ReadingController>();
    } catch (_) {
      _reading = null;
    }
    AppHttpClientFactory? httpClientFactory;
    try {
      httpClientFactory = context.read<AppHttpClientFactory>();
    } catch (_) {
      httpClientFactory = null;
    }
    OfflineDictionary? offlineDictionary;
    try {
      offlineDictionary = context.read<OfflineDictionary>();
    } catch (_) {
      offlineDictionary = null;
    }
    PronunciationService? sharedPronunciation;
    try {
      sharedPronunciation = context.read<PronunciationService>();
    } catch (_) {
      sharedPronunciation = null;
    }
    _ownsPronunciation = sharedPronunciation == null;
    _pronunciation = sharedPronunciation ?? SystemPronunciationService();
    WordLookupService? sharedWordLookupService;
    if (widget.wordLookupService == null) {
      try {
        sharedWordLookupService = context.read<WordLookupService>();
      } catch (_) {
        sharedWordLookupService = null;
      }
    }
    _ownsWordLookupService =
        widget.wordLookupService == null && sharedWordLookupService == null;
    _wordLookupService =
        widget.wordLookupService ??
        sharedWordLookupService ??
        WordLookupService(
          localLookup: _reading?.lookupSavedWordByCandidates,
          localLookupSync: _reading?.lookupSavedWordByCandidatesSync,
          offlineDictionary: offlineDictionary,
          persistentCacheRead: _reading?.getCachedWordLookup,
          persistentCacheWrite: _reading?.cacheWordLookup,
          httpClientFactory: httpClientFactory,
        );
    _mode = _app.preferences.mode;
    _rate = _app.preferences.speed;
    _sentenceBySentence = _app.preferences.sentenceBySentence;
    _autoFollow = _app.preferences.autoFollow;
    _wordLookupEnabled = _app.preferences.wordLookupEnabled;
    _subtitleFontScale = _app.preferences.subtitleFontScale;
    _loopPauseMs = _app.preferences.loopPauseMs;
    _volume = _app.preferences.studyVolume;
    _app.addListener(_onAppStateChanged);
    unawaited(_refreshCloudSyncLoginState());
    _beginEpisodeLoad(widget.episode ?? _app.activeEpisode, initial: true);
    _itemPositions.itemPositions.addListener(_onItemPositionsChanged);
    HardwareKeyboard.instance.addHandler(_onHardwareKey);
  }

  Future<void> _refreshCloudSyncLoginState() async {
    try {
      final settings = await _cloudSyncStore.load();
      final token = await _cloudSyncStore.readToken();
      final loggedIn =
          settings.isConfigured && token != null && token.trim().isNotEmpty;
      if (!_disposed && mounted && loggedIn != _cloudSyncLoggedIn) {
        setState(() => _cloudSyncLoggedIn = loggedIn);
      }
    } catch (_) {
      // 忽略读取失败，默认不显示云推送入口。
    }
  }

  void _onAppStateChanged() {
    if (_disposed || !mounted) return;
    _consumeSameEpisodePendingJump();
  }

  void _consumeSameEpisodePendingJump() {
    final episode = _episode;
    final sentences = _sentences;
    if (episode == null ||
        sentences == null ||
        sentences.isEmpty ||
        _switchingEpisode) {
      return;
    }
    final pendingJump = _app.takePendingStudySentenceIndex(episode.dirPath);
    if (pendingJump == null) return;
    final target = pendingJump.clamp(0, sentences.length - 1);
    if (_onlyStarred && !_starred.contains(target)) {
      setState(() {
        _onlyStarred = false;
        _invalidateIndexCaches();
      });
    }
    final sentence = sentences[target];
    _loopIndex = null;
    _stopAfterIndex = null;
    _stopAfterArmed = false;
    _stopAfterStartedAt = null;
    _holdActiveIndex = null;
    _pausedAtSentenceEnd = false;
    _pendingJumpTarget = null;
    _playbackLastIndex = target;
    _active.value = target;
    _setPosition(sentence.startTime, force: true);
    _progressDirty = true;
    _recordReached(target);
    _scrollToRaw(target);
    final player = _player;
    if (player != null && _ready.value) {
      _armPendingSeek(sentence.startTime, sentenceEnd: sentence.endTime);
      player.seek(sentence.startTime);
    }
    unawaited(_flushProgress());
  }

  void _speakLookedUpWord(String word) {
    final target = word.trim();
    if (target.isEmpty) return;
    final player = _player;
    if (player != null && _playing.value) {
      unawaited(player.pause());
    }
    unawaited(_pronunciation.speak(target));
  }

  @override
  void didUpdateWidget(covariant StudyScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    final nextEpisode = widget.episode ?? _app.activeEpisode;
    if (nextEpisode?.dirPath != _episode?.dirPath) {
      _flushProgressDeferred();
      _beginEpisodeLoad(nextEpisode, initial: false);
    } else {
      _consumeSameEpisodePendingJump();
    }
  }

  @override
  void dispose() {
    _app.removeListener(_onAppStateChanged);
    HardwareKeyboard.instance.removeHandler(_onHardwareKey);
    _itemPositions.itemPositions.removeListener(_onItemPositionsChanged);
    _disposed = true;
    _cancelLoopPauseTimer();
    _lookupContextCancelToken?.cancel();
    _lookupContextCancelToken = null;
    _listenTimer?.cancel();
    _hoverOpenTimer?.cancel();
    _hoverCloseTimer?.cancel();
    _searchController.dispose();
    _searchFocusNode.dispose();
    if (_ownsWordLookupService) {
      _wordLookupService.dispose();
    }
    if (_ownsPronunciation) {
      _pronunciation.dispose();
    } else {
      unawaited(_pronunciation.stop());
    }
    _flushProgressDeferred();
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
    unawaited(_player?.dispose());
    _position.dispose();
    _positionSeconds.dispose();
    _duration.dispose();
    _playing.dispose();
    _ready.dispose();
    _active.dispose();
    _showBackToTop.dispose();
    super.dispose();
  }

  Future<void> _importToReading() async {
    if (_importingReading) return;
    final episode = _episode;
    final sentences = _sentences;
    if (episode == null || sentences == null || sentences.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('当前分集还没有可导入的英文文本'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    setState(() => _importingReading = true);
    try {
      _dismissWordLookup();
      await _player?.pause();
      await _flushProgress();
      if (!mounted) return;
      final reading = context.read<ReadingController>();
      await reading.importOrOpenText(
        sourceKey: 'transcript:${episode.dirPath}',
        title: episode.folder,
        content: sentences.map((sentence) => sentence.text).join('\n\n'),
        sourceType: ReadingSourceType.transcript,
        siteName: episode.series,
        folder: '精听转入',
        tags: ['精听', episode.series],
      );
      if (!mounted) return;
      _app.openReading();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('转入文本阅读失败：$error'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (!_disposed && mounted) {
        setState(() => _importingReading = false);
      }
    }
  }

  Future<void> _openEpisodeFiles(Episode episode) async {
    if (_openingFiles) return;
    setState(() => _openingFiles = true);
    try {
      final audioPath = episode.audioPath;
      if (audioPath != null) {
        await revealInExplorer(audioPath);
      } else {
        await openInExplorer(episode.dirPath);
      }
    } finally {
      if (!_disposed && mounted) {
        setState(() => _openingFiles = false);
      }
    }
  }

  Future<void> _pushToCloud() async {
    if (_pushingCloud) return;
    final episode = _episode;
    final sentences = _sentences;
    if (episode == null || sentences == null || sentences.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('当前精听集尚未加载完成，无法推送。'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    setState(() => _pushingCloud = true);
    try {
      final settings = await _cloudSyncStore.load();
      final token = await _cloudSyncStore.readToken();
      if (!settings.isConfigured || token == null || token.isEmpty) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('请先前往「档案 → 多端云同步」登录账号后再推送到手机。'),
            behavior: SnackBarBehavior.floating,
          ),
        );
        return;
      }
      final summary = await _cloudSyncService.pushEpisode(
        serverUrl: settings.serverUrl,
        token: token,
        episode: episode,
        sentences: sentences,
        starredIndices: Set<int>.from(_starred),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '已推送「${summary.title}」到手机复习站（${summary.sentenceCount} 句）。',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('推送到云端失败：$error'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (!_disposed && mounted) {
        setState(() => _pushingCloud = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final episode = _episode;
    if (episode == null) {
      return Center(
        child: Text(
          '没有选中的精听内容',
          style: TextStyle(fontSize: 13, color: context.palette.muted),
        ),
      );
    }

    final listArea = _switchingEpisode && _frozenListArea != null
        ? _frozenListArea!
        : (_frozenListArea = _listArea());
    return Column(
      children: [
        _header(episode),
        Expanded(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 920),
              child: Column(
                children: [
                  if (_audioError != null) _audioBanner(),
                  _studyToolbar(),
                  if (_searchOpen) _searchBar(),
                  if (_mode == StudyMode.blind) _blindHint(),
                  Expanded(child: RepaintBoundary(child: listArea)),
                  RepaintBoundary(child: _playerDock()),
                  _hints(),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  void _openAdjacentEpisode(int delta) {
    final episode = _episode;
    if (episode == null) return;
    final list = _app.episodes;
    final idx = list.indexWhere((e) => e.dirPath == episode.dirPath);
    if (idx < 0) return;
    final targetIdx = idx + delta;
    if (targetIdx < 0 || targetIdx >= list.length) return;
    _dismissWordLookup();
    _closeSearch();
    unawaited(_flushProgress());
    _app.openEpisode(list[targetIdx]);
  }

  @override
  void _openSearch() {
    if (!_searchOpen) {
      setState(() => _searchOpen = true);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _searchFocusNode.requestFocus();
    });
  }

  @override
  void _closeSearch() {
    if (!_searchOpen && _searchController.text.isEmpty && _searchMatches.isEmpty) {
      return;
    }
    _searchController.clear();
    setState(() {
      _searchOpen = false;
      _searchMatches = const [];
      _searchMatchCursor = 0;
    });
  }

  void _onSearchQueryChanged(String raw) {
    final query = raw.trim().toLowerCase();
    final sentences = _sentences;
    if (query.isEmpty || sentences == null || sentences.isEmpty) {
      setState(() {
        _searchMatches = const [];
        _searchMatchCursor = 0;
      });
      return;
    }
    final matches = <int>[
      for (var i = 0; i < sentences.length; i++)
        if (sentences[i].text.toLowerCase().contains(query) ||
            sentences[i].zh.toLowerCase().contains(query))
          i,
    ];
    setState(() {
      _searchMatches = matches;
      _searchMatchCursor = 0;
    });
    if (matches.isNotEmpty) {
      _jumpToSearchMatch(0);
    }
  }

  void _stepSearchMatch(int delta) {
    if (_searchMatches.isEmpty) return;
    final next =
        (_searchMatchCursor + delta + _searchMatches.length) %
        _searchMatches.length;
    setState(() => _searchMatchCursor = next);
    _jumpToSearchMatch(next);
  }

  void _jumpToSearchMatch(int cursor) {
    if (cursor < 0 || cursor >= _searchMatches.length) return;
    final sentenceIndex = _searchMatches[cursor];
    if (_onlyStarred && !_starred.contains(sentenceIndex)) {
      setState(() {
        _onlyStarred = false;
        _invalidateIndexCaches();
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!_disposed && mounted) _scrollToRaw(sentenceIndex);
      });
    } else {
      _scrollToRaw(sentenceIndex);
    }
  }

  Widget _searchBar() {
    final hasQuery = _searchController.text.trim().isNotEmpty;
    final countText = !hasQuery
        ? ''
        : _searchMatches.isEmpty
        ? '0 / 0'
        : '${_searchMatchCursor + 1} / ${_searchMatches.length}';
    return Container(
      key: const ValueKey('study-search-bar'),
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 6),
      padding: const EdgeInsets.fromLTRB(10, 4, 6, 4),
      decoration: BoxDecoration(
        color: context.palette.panel,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: context.palette.border),
      ),
      child: Row(
        children: [
          Icon(Icons.search_rounded, size: 16, color: context.palette.muted),
          const SizedBox(width: 8),
          Expanded(
            child: Focus(
              onKeyEvent: (_, event) {
                if (event is KeyDownEvent &&
                    event.logicalKey == LogicalKeyboardKey.escape) {
                  _closeSearch();
                  return KeyEventResult.handled;
                }
                if (event is KeyDownEvent &&
                    (event.logicalKey == LogicalKeyboardKey.enter ||
                        event.logicalKey == LogicalKeyboardKey.numpadEnter)) {
                  final reverse = HardwareKeyboard.instance.isShiftPressed;
                  _stepSearchMatch(reverse ? -1 : 1);
                  return KeyEventResult.handled;
                }
                return KeyEventResult.ignored;
              },
              child: TextField(
                key: const ValueKey('study-search-field'),
                controller: _searchController,
                focusNode: _searchFocusNode,
                onChanged: _onSearchQueryChanged,
                style: TextStyle(fontSize: 13, color: context.palette.ink),
                decoration: InputDecoration(
                  isDense: true,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  hintText: '搜索本集英文或中文译文…（Enter 下一个，Esc 关闭）',
                  hintStyle: TextStyle(
                    fontSize: 12.5,
                    color: context.palette.muted,
                  ),
                ),
              ),
            ),
          ),
          if (countText.isNotEmpty) ...[
            const SizedBox(width: 6),
            Text(
              countText,
              key: const ValueKey('study-search-count'),
              style: TextStyle(
                fontSize: 12,
                color: _searchMatches.isEmpty
                    ? context.palette.danger
                    : context.palette.muted,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
          const SizedBox(width: 4),
          AppIconButton(
            key: const ValueKey('study-search-prev'),
            icon: Icons.keyboard_arrow_up_rounded,
            tooltip: '上一处匹配 (Shift+Enter)',
            size: AppControlSizes.iconButtonCompact,
            iconSize: 17,
            onPressed: _searchMatches.isEmpty
                ? null
                : () => _stepSearchMatch(-1),
          ),
          AppIconButton(
            key: const ValueKey('study-search-next'),
            icon: Icons.keyboard_arrow_down_rounded,
            tooltip: '下一处匹配 (Enter)',
            size: AppControlSizes.iconButtonCompact,
            iconSize: 17,
            onPressed: _searchMatches.isEmpty ? null : () => _stepSearchMatch(1),
          ),
          AppIconButton(
            key: const ValueKey('study-search-close'),
            icon: Icons.close_rounded,
            tooltip: '关闭搜索 (Esc)',
            size: AppControlSizes.iconButtonCompact,
            iconSize: 16,
            iconColor: context.palette.muted,
            onPressed: _closeSearch,
          ),
        ],
      ),
    );
  }

  Widget _header(Episode episode) {
    final sentences = _switchingEpisode
        ? const <Sentence>[]
        : (_sentences ?? const <Sentence>[]);
    final episodes = _app.episodes;
    final epIdx = episodes.indexWhere((e) => e.dirPath == episode.dirPath);
    final hasPrevEpisode = epIdx > 0;
    final hasNextEpisode = epIdx >= 0 && epIdx < episodes.length - 1;
    return AnimatedBuilder(
      animation: Listenable.merge([_active, _duration]),
      builder: (context, _) {
        final duration = _switchingEpisode
            ? Duration.zero
            : (_duration.value > Duration.zero
                  ? _duration.value
                  : (sentences.isNotEmpty
                        ? sentences.last.endTime
                        : Duration.zero));
        final progressRatio = _switchingEpisode
            ? 0.0
            : _completed
            ? 1.0
            : sentences.isNotEmpty &&
                  (_maxReachedIndex > 0 || _position.value > Duration.zero)
            ? ((_maxReachedIndex + 1) / sentences.length).clamp(0.0, 1.0)
            : 0.0;
        final progressPercent = (progressRatio * 100).round();
        final hasProgress =
            !_switchingEpisode &&
            (_completed ||
                _maxReachedIndex > 0 ||
                _position.value > const Duration(seconds: 2));
        return StudyHeader(
          episode: episode,
          sentenceCount: sentences.length,
          duration: duration,
          progressPercent: progressPercent,
          completed: _completed,
          starredCount: _starred.length,
          onlyStarred: _onlyStarred,
          hasProgress: hasProgress,
          switching: _switchingEpisode,
          restarting: _restarting,
          importingReading: _importingReading,
          openingFiles: _openingFiles,
          pushingCloud: _pushingCloud,
          onBack: _app.leaveStudy,
          onPreviousEpisode: hasPrevEpisode
              ? () => _openAdjacentEpisode(-1)
              : null,
          onNextEpisode: hasNextEpisode ? () => _openAdjacentEpisode(1) : null,
          onToggleStarFilter: _toggleStarFilter,
          onRestart: () => unawaited(_restartFromBeginning()),
          onImportReading: () => unawaited(_importToReading()),
          onOpenFiles: () => unawaited(_openEpisodeFiles(episode)),
          onPushCloud: _cloudSyncLoggedIn
              ? () => unawaited(_pushToCloud())
              : null,
        );
      },
    );
  }

  Widget _audioBanner() {
    return Semantics(
      liveRegion: true,
      child: Container(
        margin: const EdgeInsets.fromLTRB(16, 8, 16, 2),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: context.palette.dangerSoft,
          borderRadius: BorderRadius.circular(AppRadii.md),
          border: Border.all(color: context.palette.dangerBorder),
        ),
        child: Row(
          children: [
            Icon(Icons.error_outline, size: 15, color: context.palette.danger),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                _audioError!,
                style: TextStyle(fontSize: 12.5, color: context.palette.danger),
              ),
            ),
            if (_episode?.audioPath != null) ...[
              const SizedBox(width: 8),
              AppButton(
                key: const ValueKey('study-audio-retry'),
                label: '重试',
                icon: Icons.refresh,
                variant: AppButtonVariant.danger,
                size: AppButtonSize.compact,
                loading: _retryingAudio,
                onPressed: _retryingAudio ? null : _retryAudio,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _studyToolbar() {
    return StudyToolbar(
      mode: _mode,
      rate: _rate,
      speeds: _StudyScreenStateBase._speeds,
      wordLookupEnabled: _wordLookupEnabled,
      sentenceBySentence: _sentenceBySentence,
      autoFollow: _autoFollow,
      subtitleFontScale: _subtitleFontScale,
      loopPauseMs: _loopPauseMs,
      searchOpen: _searchOpen,
      onModeChanged: (mode) {
        if (mode == StudyMode.blind) _dismissWordLookup();
        setState(() => _mode = mode);
      },
      onRateChanged: _changeRate,
      onToggleWordLookup: _toggleWordLookup,
      onToggleSentenceBySentence: _toggleSentenceBySentence,
      onToggleAutoFollow: _toggleAutoFollow,
      onSubtitleFontScaleChanged: (scale) {
        setState(() => _subtitleFontScale = scale);
        unawaited(_app.setSubtitleFontScale(scale));
      },
      onLoopPauseMsChanged: (ms) {
        _cancelLoopPauseTimer();
        setState(() => _loopPauseMs = ms);
        unawaited(_app.setLoopPauseMs(ms));
      },
      onToggleSearch: () {
        if (_searchOpen) {
          _closeSearch();
        } else {
          _openSearch();
        }
      },
    );
  }

  void _changeVolume(double next) {
    final clamped = next.clamp(0.0, 100.0).toDouble();
    setState(() {
      _volume = clamped;
      _muted = clamped <= 0.1;
    });
    unawaited(_player?.setVolume(clamped));
    unawaited(_app.setStudyVolume(clamped));
  }

  void _toggleMute() {
    final nextMuted = !_muted;
    setState(() {
      _muted = nextMuted;
      if (!nextMuted && _volume <= 0.1) {
        _volume = 80.0;
      }
    });
    final effective = nextMuted ? 0.0 : _volume;
    unawaited(_player?.setVolume(effective));
  }

  Widget _playerDock() {
    final total = (_sentences ?? const <Sentence>[]).length;
    return StudyPlayerDock(
      hasAudio: _episode?.audioPath != null && _audioError == null,
      playing: _playing,
      ready: _ready,
      position: _position,
      positionSeconds: _positionSeconds,
      duration: _duration,
      active: _active,
      total: total,
      volume: _volume,
      muted: _muted,
      onVolumeChanged: _changeVolume,
      onToggleMute: _toggleMute,
      onTogglePlay: _togglePlay,
      onSeekStart: () => _dragging = true,
      onPositionChanged: (value) =>
          _setPosition(Duration(milliseconds: value.round()), force: true),
      onSeekEnd: (value) {
        _dragging = false;
        _seekTo(Duration(milliseconds: value.round()));
      },
      onPrevious: () => _stepSentence(-1),
      onReplay: () => _playLine(_active.value),
      onNext: () => _stepSentence(1),
      onCurrentSentence: () => _scrollToRaw(_active.value),
    );
  }

  Widget _blindHint() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 2, 16, 4),
      child: Row(
        children: [
          Icon(
            Icons.visibility_off_outlined,
            size: 14,
            color: context.palette.muted,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              '盲听模式：第一下先看英文「英」，第二下再看中文「中」（快捷键 V）',
              style: TextStyle(fontSize: 12, color: context.palette.muted),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (_revealStages.isNotEmpty) ...[
            const SizedBox(width: 8),
            AppButton(
              key: const ValueKey('study-reset-reveals'),
              label: '全部重藏',
              variant: AppButtonVariant.ghost,
              size: AppButtonSize.compact,
              foregroundColor: context.palette.greenDeep,
              onPressed: _resetAllReveals,
            ),
          ],
        ],
      ),
    );
  }

  Widget _listArea() {
    if (_loadError != null) {
      return Center(
        child: Text(
          _loadError!,
          style: TextStyle(fontSize: 12.5, color: context.palette.danger),
        ),
      );
    }
    final sentences = _sentences;
    if (sentences == null) {
      return Center(
        child: SizedBox(
          width: 18,
          height: 18,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            color: context.palette.green,
          ),
        ),
      );
    }
    if (sentences.isEmpty) {
      return Center(
        child: Text(
          '这集还没有句子数据',
          style: TextStyle(fontSize: 12.5, color: context.palette.muted),
        ),
      );
    }

    final visibleIndices = _visibleIndices(sentences);
    if (visibleIndices.isEmpty && _onlyStarred) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.star_border_rounded,
              size: 28,
              color: context.palette.muted,
            ),
            const SizedBox(height: 8),
            Text(
              '还没有收藏难句，点击句子右侧 ★ 可加入本集难句清单',
              style: TextStyle(fontSize: 12.5, color: context.palette.muted),
            ),
            const SizedBox(height: 10),
            TextButton(
              onPressed: _toggleStarFilter,
              child: const Text('显示全部句子'),
            ),
          ],
        ),
      );
    }

    final activeVisual = visibleIndices.indexOf(_active.value);
    final reading = _reading;
    final savedLemmas = reading != null
        ? context.select<ReadingController, Set<String>>(
            (value) => value.savedLemmaSet,
          )
        : const <String>{};
    return LayoutBuilder(
      builder: (context, constraints) {
        double? popoverLeft;
        double? popoverTop;
        double? popoverBottom;
        final query = _lookupQuery;
        final anchorGlobal = _lookupAnchorGlobal;
        if (query != null && anchorGlobal != null) {
          final box =
              _listStackKey.currentContext?.findRenderObject() as RenderBox?;
          final local = box != null
              ? box.globalToLocal(anchorGlobal)
              : Offset(constraints.maxWidth / 2, constraints.maxHeight / 2);
          final popoverWidth = math.min(
            320.0,
            math.max(200.0, constraints.maxWidth - 24.0),
          );
          final maxLeft = math.max(
            12.0,
            constraints.maxWidth - popoverWidth - 12.0,
          );
          popoverLeft = (local.dx - 40 + _lookupDragDelta.dx)
              .clamp(12.0, maxLeft)
              .toDouble();
          final belowTop = local.dy + 16;
          if (belowTop + 220 <= constraints.maxHeight - 8) {
            popoverTop = (belowTop + _lookupDragDelta.dy)
                .clamp(12.0, math.max(12.0, constraints.maxHeight - 120.0))
                .toDouble();
          } else {
            final maxBottom = math.max(12.0, constraints.maxHeight - 120.0);
            popoverBottom =
                (constraints.maxHeight - local.dy + 14 - _lookupDragDelta.dy)
                    .clamp(12.0, maxBottom)
                    .toDouble();
          }
        }

        return Stack(
          key: _listStackKey,
          children: [
            NotificationListener<UserScrollNotification>(
              onNotification: (notification) {
                if (notification.direction != ScrollDirection.idle &&
                    _lookupQuery != null) {
                  _dismissWordLookup();
                }
                return false;
              },
              child: ScrollablePositionedList.builder(
                itemScrollController: _scroll,
                itemPositionsListener: _itemPositions,
                initialScrollIndex: activeVisual >= 0 ? activeVisual : 0,
                initialAlignment: activeVisual > 0 ? 0.28 : 0.0,
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 60),
                itemCount: visibleIndices.length,
                itemBuilder: (context, visualIndex) {
                  final rawIndex = visibleIndices[visualIndex];
                  return _buildLine(sentences, rawIndex, savedLemmas);
                },
              ),
            ),
            Positioned(
              right: 16,
              bottom: 14,
              child: ValueListenableBuilder<bool>(
                valueListenable: _showBackToTop,
                builder: (context, visible, _) {
                  return AnimatedSwitcher(
                    duration: const Duration(milliseconds: 180),
                    switchInCurve: Curves.easeOutCubic,
                    switchOutCurve: Curves.easeInCubic,
                    transitionBuilder: (child, animation) => FadeTransition(
                      opacity: animation,
                      child: ScaleTransition(
                        scale: Tween<double>(
                          begin: 0.92,
                          end: 1.0,
                        ).animate(animation),
                        child: child,
                      ),
                    ),
                    child: visible
                        ? StudyBackToTopButton(
                            key: const ValueKey('study-scroll-to-top'),
                            onTap: _scrollToTop,
                          )
                        : const SizedBox.shrink(),
                  );
                },
              ),
            ),
            if (query != null && popoverLeft != null)
              Positioned(
                left: popoverLeft,
                top: popoverTop,
                bottom: popoverBottom,
                child: StudyWordPopover(
                  key: const ValueKey('study-word-popover'),
                  query: query,
                  loading: _lookupLoading,
                  result: _lookupResult,
                  error: _lookupError,
                  saved: _lookupSaved,
                  saving: _lookupSaving,
                  contextMeaning: _lookupContextMeaning,
                  contextMeaningLoading: _lookupContextLoading,
                  contextMeaningError: _lookupContextError,
                  contextMeaningSaved: _lookupContextSaved,
                  onSpeak: () =>
                      _speakLookedUpWord(_lookupResult?.lemma ?? query),
                  onSave: () => unawaited(_saveLookedUpWord()),
                  onUnsave: _reading != null
                      ? () => unawaited(_unsaveLookedUpWord())
                      : null,
                  onExplainContext: _reading != null
                      ? () => unawaited(_explainLookedUpContext())
                      : null,
                  onSaveContextMeaning: _reading != null
                      ? () => unawaited(_saveLookedUpContextMeaning())
                      : null,
                  onDragUpdate: (details) {
                    setState(() => _lookupDragDelta += details.delta);
                  },
                  onRetry:
                      _lookupCanRetry &&
                          _lookupLineIndex != null &&
                          _lookupTokenIndex != null &&
                          _lookupAnchorGlobal != null
                      ? () => unawaited(
                          _openWordLookup(
                            lineIndex: _lookupLineIndex!,
                            tokenIndex: _lookupTokenIndex!,
                            word: query,
                            globalPosition: _lookupAnchorGlobal!,
                            pinned: _lookupPinned,
                          ),
                        )
                      : null,
                  onClose: _dismissWordLookup,
                  onPointerEnter: () {
                    _pointerOverPopover = true;
                    _hoverCloseTimer?.cancel();
                  },
                  onPointerExit: () {
                    _pointerOverPopover = false;
                    if (!_lookupPinned) {
                      _scheduleHoverDismiss();
                    }
                  },
                ),
              ),
          ],
        );
      },
    );
  }

  Future<void> _copySentence(Sentence sentence, {required bool showChinese}) async {
    final text = showChinese && sentence.zh.trim().isNotEmpty
        ? '${sentence.text}\n${sentence.zh}'
        : sentence.text;
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text('已复制本句文本'),
          behavior: SnackBarBehavior.floating,
          duration: Duration(seconds: 2),
        ),
      );
  }

  Widget _buildLine(
    List<Sentence> sentences,
    int index,
    Set<String> savedLemmas,
  ) {
    final sentence = sentences[index];
    final stage = _revealStages[index] ?? BlindRevealStage.hidden;
    final visibility = resolveLineVisibility(
      mode: _mode,
      stage: stage,
      hasChinese: sentence.zh.isNotEmpty,
    );
    final activeSearchQuery = _searchOpen ? _searchController.text.trim() : '';
    final isSearchCurrent =
        _searchOpen &&
        _searchMatches.isNotEmpty &&
        _searchMatchCursor < _searchMatches.length &&
        _searchMatches[_searchMatchCursor] == index;
    return StudyActiveLineScope(
      key: ValueKey('study-line-scope-$index'),
      activeListenable: _active,
      index: index,
      builder: (context, active) {
        return StudyLineTile(
          key: ValueKey('study-line-$index'),
          index: index,
          sentence: sentence,
          active: active,
          hidden: !visibility.showEnglish,
          showChinese: visibility.showChinese,
          looping: _loopIndex == index,
          starred: _starred.contains(index),
          showReveal: visibility.showRevealButton,
          revealLabel: visibility.revealLabel,
          revealTooltip: visibility.revealTooltip,
          revealActive: visibility.revealActive,
          wordLookupEnabled: _wordLookupEnabled && visibility.showEnglish,
          activeLookupTokenIndex: _lookupLineIndex == index
              ? _lookupTokenIndex
              : null,
          savedLemmas: savedLemmas,
          highlightQuery: activeSearchQuery.isEmpty ? null : activeSearchQuery,
          isSearchCurrent: isSearchCurrent,
          fontScale: _subtitleFontScale,
          onWordHoverEnter: (tokenIndex, word, globalPosition) =>
              _onWordHoverEnter(index, tokenIndex, word, globalPosition),
          onWordHoverExit: (tokenIndex) => _onWordHoverExit(index, tokenIndex),
          onWordTap: (tokenIndex, word, globalPosition) =>
              _onWordTap(index, tokenIndex, word, globalPosition),
          onTap: () {
            _dismissWordLookup();
            _playLine(index);
          },
          onStar: () => _toggleStar(index),
          onLoop: () => _toggleLoop(index),
          onReveal: () => _cycleReveal(index),
          onCopy: () => unawaited(
            _copySentence(sentence, showChinese: visibility.showChinese),
          ),
        );
      },
    );
  }

  Widget _hints() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
      child: Center(
        child: Wrap(
          spacing: 12,
          runSpacing: 5,
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            const StudyHintItem(keys: ['空格'], label: '播 / 停'),
            const StudyHintItem(keys: ['↑', '↓'], label: '上 / 下一句'),
            const StudyHintItem(keys: ['R'], label: '重播'),
            const StudyHintItem(keys: ['L'], label: '循环'),
            const StudyHintItem(keys: ['1/2/3'], label: '模式'),
            if (_showAllHints) ...const [
              StudyHintItem(keys: ['←', '→'], label: '快退进 5 秒'),
              StudyHintItem(keys: ['P'], label: '逐句'),
              StudyHintItem(keys: ['F'], label: '跟随'),
              StudyHintItem(keys: ['V'], label: '显隐'),
              StudyHintItem(keys: ['S'], label: '难句'),
              StudyHintItem(keys: ['D'], label: '查词'),
              StudyHintItem(keys: ['Ctrl+F'], label: '搜索'),
              StudyHintItem(keys: ['[', ']'], label: '倍速'),
              StudyHintItem(keys: ['Home'], label: '回顶部'),
            ],
            Semantics(
              button: true,
              toggled: _showAllHints,
              label: _showAllHints ? '收起更多快捷键' : '展开全部快捷键',
              child: AppButton(
                key: const ValueKey('study-hints-toggle'),
                label: _showAllHints ? '收起' : '更多快捷键',
                trailingIcon: _showAllHints
                    ? Icons.keyboard_arrow_up_rounded
                    : Icons.keyboard_arrow_down_rounded,
                variant: AppButtonVariant.ghost,
                size: AppButtonSize.compact,
                foregroundColor: context.palette.greenDeep,
                onPressed: () => setState(() => _showAllHints = !_showAllHints),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
