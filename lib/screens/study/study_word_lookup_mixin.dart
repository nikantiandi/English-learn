part of '../study_screen.dart';

mixin _StudyWordLookupMixin on _StudyScreenStateBase {
  void _toggleWordLookup() {
    final next = !_wordLookupEnabled;
    if (!next) {
      _dismissWordLookup();
    }
    setState(() => _wordLookupEnabled = next);
    unawaited(_app.setWordLookupEnabled(next));
  }

  void _dismissWordLookup() {
    _hoverOpenTimer?.cancel();
    _hoverCloseTimer?.cancel();
    _lookupContextCancelToken?.cancel();
    _lookupContextCancelToken = null;
    _lookupRequestSeq++;
    if (_lookupQuery == null &&
        _lookupLineIndex == null &&
        _lookupTokenIndex == null &&
        !_lookupPinned &&
        !_lookupLoading &&
        _lookupResult == null &&
        _lookupError == null) {
      _pointerOverPopover = false;
      return;
    }
    setState(() {
      _lookupLineIndex = null;
      _lookupTokenIndex = null;
      _lookupQuery = null;
      _lookupAnchorGlobal = null;
      _lookupDragDelta = Offset.zero;
      _lookupPinned = false;
      _lookupLoading = false;
      _lookupResult = null;
      _lookupError = null;
      _lookupCanRetry = false;
      _lookupSaved = false;
      _lookupSaving = false;
      _lookupContextMeaning = null;
      _lookupContextLoading = false;
      _lookupContextError = null;
      _lookupContextSaved = false;
      _pointerOverPopover = false;
    });
  }

  void _onWordHoverEnter(
    int lineIndex,
    int tokenIndex,
    String word,
    Offset globalPosition,
  ) {
    if (!_wordLookupEnabled) return;
    _hoverCloseTimer?.cancel();
    if (_lookupPinned) return;
    if (_lookupLineIndex == lineIndex && _lookupTokenIndex == tokenIndex) {
      return;
    }
    _hoverOpenTimer?.cancel();
    _hoverOpenTimer = Timer(const Duration(milliseconds: 280), () {
      if (_disposed || !mounted || !_wordLookupEnabled || _lookupPinned) {
        return;
      }
      unawaited(
        _openWordLookup(
          lineIndex: lineIndex,
          tokenIndex: tokenIndex,
          word: word,
          globalPosition: globalPosition,
          pinned: false,
        ),
      );
    });
  }

  void _onWordHoverExit(int lineIndex, int tokenIndex) {
    _hoverOpenTimer?.cancel();
    if (_lookupPinned || _pointerOverPopover) return;
    _scheduleHoverDismiss();
  }

  void _scheduleHoverDismiss() {
    _hoverCloseTimer?.cancel();
    _hoverCloseTimer = Timer(const Duration(milliseconds: 220), () {
      if (_disposed || !mounted || _lookupPinned || _pointerOverPopover) {
        return;
      }
      _dismissWordLookup();
    });
  }

  void _onWordTap(
    int lineIndex,
    int tokenIndex,
    String word,
    Offset globalPosition,
  ) {
    if (!_wordLookupEnabled) return;
    _hoverOpenTimer?.cancel();
    _hoverCloseTimer?.cancel();
    if (_lookupPinned &&
        _lookupLineIndex == lineIndex &&
        _lookupTokenIndex == tokenIndex) {
      _dismissWordLookup();
      return;
    }
    unawaited(
      _openWordLookup(
        lineIndex: lineIndex,
        tokenIndex: tokenIndex,
        word: word,
        globalPosition: globalPosition,
        pinned: true,
      ),
    );
  }

  Future<void> _openWordLookup({
    required int lineIndex,
    required int tokenIndex,
    required String word,
    required Offset globalPosition,
    required bool pinned,
  }) async {
    final seq = ++_lookupRequestSeq;
    _lookupContextCancelToken?.cancel();
    _lookupContextCancelToken = null;
    final instant = _wordLookupService.peekSync(word);
    final existingSaved = _reading?.savedWordFor(instant?.lemma ?? word);
    final instantContext = existingSaved?.contextMeaning?.trim();
    setState(() {
      _lookupLineIndex = lineIndex;
      _lookupTokenIndex = tokenIndex;
      _lookupQuery = word;
      _lookupAnchorGlobal = globalPosition;
      _lookupDragDelta = Offset.zero;
      _lookupPinned = pinned;
      _lookupLoading = instant == null;
      _lookupResult = instant;
      _lookupError = null;
      _lookupCanRetry = false;
      _lookupSaved =
          existingSaved != null ||
          (instant != null &&
              instant.source == WordLookupSource.localWordbook);
      _lookupSaving = false;
      _lookupContextMeaning = instantContext?.isNotEmpty == true
          ? instantContext
          : null;
      _lookupContextLoading = false;
      _lookupContextError = null;
      _lookupContextSaved = instantContext?.isNotEmpty == true;
    });
    if (instant != null) return;

    try {
      final result = await _wordLookupService.lookup(word);
      if (_disposed || !mounted || seq != _lookupRequestSeq) return;
      if (result == null) {
        setState(() {
          _lookupLoading = false;
          _lookupError = '暂未查到 “$word” 的释义';
          _lookupCanRetry = false;
        });
        return;
      }
      final savedRecord = _reading?.savedWordFor(result.lemma);
      final savedContext = savedRecord?.contextMeaning?.trim();
      setState(() {
        _lookupLoading = false;
        _lookupResult = result;
        _lookupError = null;
        _lookupCanRetry = false;
        _lookupSaved =
            savedRecord != null ||
            result.source == WordLookupSource.localWordbook;
        _lookupContextMeaning = savedContext?.isNotEmpty == true
            ? savedContext
            : null;
        _lookupContextSaved = savedContext?.isNotEmpty == true;
      });
    } on WordLookupNetworkException catch (error) {
      if (_disposed || !mounted || seq != _lookupRequestSeq) return;
      setState(() {
        _lookupLoading = false;
        _lookupError = error.message;
        _lookupCanRetry = true;
      });
    } catch (error) {
      if (_disposed || !mounted || seq != _lookupRequestSeq) return;
      setState(() {
        _lookupLoading = false;
        _lookupError = '查词失败：$error';
        _lookupCanRetry = true;
      });
    }
  }

  Future<void> _saveLookedUpWord() async {
    final result = _lookupResult;
    if (result == null || _lookupSaving || _lookupSaved) return;
    final sentences = _sentences;
    final lineIdx = _lookupLineIndex;
    final sentence =
        sentences != null &&
            lineIdx != null &&
            lineIdx >= 0 &&
            lineIdx < sentences.length
        ? sentences[lineIdx]
        : null;
    final example = sentence?.text ?? result.example;
    final exampleTranslation = sentence != null
        ? (sentence.zh.trim().isNotEmpty ? sentence.zh : null)
        : result.exampleTranslation;

    final reading = _reading;
    if (reading == null) return;
    final episode = _episode;
    final sourceId = episode?.dirPath ?? 'listening';
    final sourceTitle = episode == null
        ? '听力精听'
        : episode.series == episode.title
        ? episode.title
        : '${episode.series} · ${episode.title}';

    setState(() => _lookupSaving = true);
    try {
      final saved = await reading.saveExternalWord(
        sourceType: SavedWordSourceType.listening,
        sourceId: sourceId,
        sourceTitle: sourceTitle,
        lemma: result.lemma,
        definition: result.definition,
        pronunciation: result.pronunciation,
        contextMeaning: _lookupContextMeaning,
        sentence: example ?? '',
        sentenceTranslation: exampleTranslation,
        paragraphIndex: lineIdx ?? 0,
      );
      final mergedExamples = mergeWordLookupExamples(
        primaryExample: example,
        primaryTranslation: exampleTranslation,
        dictionaryExamples: result.examples
            .where((item) => item.source != 'saved')
            .toList(growable: false),
        fallbackExample: result.example,
        fallbackTranslation: result.exampleTranslation,
      );
      final updated = result.copyWith(
        source: WordLookupSource.localWordbook,
        localWordId: saved.id,
        example: mergedExamples.isNotEmpty ? mergedExamples.first.en : example,
        exampleTranslation: mergedExamples.isNotEmpty
            ? mergedExamples.first.zh
            : exampleTranslation,
        examples: mergedExamples,
      );
      _wordLookupService.putCache(updated);
      if (_disposed || !mounted) return;
      setState(() {
        _lookupSaving = false;
        if (_lookupResult == result) {
          _lookupResult = updated;
          _lookupSaved = true;
          _lookupContextSaved = _lookupContextMeaning?.isNotEmpty == true;
        }
      });
    } catch (error) {
      if (_disposed || !mounted) return;
      setState(() => _lookupSaving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('收藏到积累本失败：$error'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _unsaveLookedUpWord() async {
    final result = _lookupResult;
    final reading = _reading;
    if (result == null || reading == null || _lookupSaving) return;
    final existing = reading.savedWordFor(result.lemma);
    final wordId = existing?.id ?? result.localWordId;
    if (wordId == null || wordId.isEmpty) return;
    final seq = _lookupRequestSeq;
    setState(() => _lookupSaving = true);
    try {
      await reading.deleteSavedWord(wordId);
      _wordLookupService.invalidateWords({
        normalizeReadingLemma(result.lemma),
        if (_lookupQuery != null) normalizeReadingLemma(_lookupQuery!),
      });
      if (_disposed || !mounted || seq != _lookupRequestSeq) return;
      setState(() {
        _lookupSaving = false;
        _lookupSaved = false;
        _lookupContextSaved = false;
        if (_lookupResult == result) {
          _lookupResult = result.copyWith(
            source: WordLookupSource.offlineDictionary,
          );
        }
      });
    } catch (error) {
      if (_disposed || !mounted || seq != _lookupRequestSeq) return;
      setState(() => _lookupSaving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('取消收藏失败：$error'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _explainLookedUpContext() async {
    final result = _lookupResult;
    final reading = _reading;
    final sentences = _sentences;
    final lineIdx = _lookupLineIndex;
    if (result == null ||
        reading == null ||
        sentences == null ||
        lineIdx == null ||
        lineIdx < 0 ||
        lineIdx >= sentences.length ||
        _lookupContextLoading) {
      return;
    }
    final seq = _lookupRequestSeq;
    final sentenceText = sentences[lineIdx].text;
    final forceRefresh = _lookupContextMeaning != null;
    _lookupContextCancelToken?.cancel();
    final cancelToken = AiCancelToken();
    _lookupContextCancelToken = cancelToken;
    setState(() {
      _lookupPinned = true;
      _lookupContextLoading = true;
      _lookupContextError = null;
      _lookupContextSaved = false;
      if (forceRefresh) _lookupContextMeaning = null;
    });
    try {
      final meaning = await reading.explainWordInContext(
        word: result.lemma,
        sentence: sentenceText,
        forceRefresh: forceRefresh,
        onPartial: (partial) {
          if (_disposed ||
              !mounted ||
              seq != _lookupRequestSeq ||
              _lookupResult != result) {
            return;
          }
          setState(() => _lookupContextMeaning = partial);
        },
        cancelToken: cancelToken,
      );
      if (_disposed ||
          !mounted ||
          seq != _lookupRequestSeq ||
          _lookupResult != result) {
        return;
      }
      setState(() {
        _lookupContextMeaning = meaning;
        _lookupContextLoading = false;
        _lookupContextSaved = false;
      });
    } on AiCancelledException {
      if (_disposed || !mounted || seq != _lookupRequestSeq) return;
      setState(() => _lookupContextLoading = false);
    } catch (error) {
      if (_disposed || !mounted || seq != _lookupRequestSeq) return;
      setState(() {
        _lookupContextLoading = false;
        _lookupContextError = '$error';
      });
    } finally {
      if (identical(_lookupContextCancelToken, cancelToken)) {
        _lookupContextCancelToken = null;
      }
    }
  }

  Future<void> _saveLookedUpContextMeaning() async {
    final result = _lookupResult;
    final reading = _reading;
    final meaning = _lookupContextMeaning;
    if (result == null ||
        reading == null ||
        meaning == null ||
        meaning.trim().isEmpty ||
        _lookupContextSaved ||
        _lookupSaving) {
      return;
    }
    final sentences = _sentences;
    final lineIdx = _lookupLineIndex;
    final sentence =
        sentences != null &&
            lineIdx != null &&
            lineIdx >= 0 &&
            lineIdx < sentences.length
        ? sentences[lineIdx]
        : null;
    final episode = _episode;
    final sourceId = episode?.dirPath ?? 'listening';
    final sourceTitle = episode == null
        ? '听力精听'
        : episode.series == episode.title
        ? episode.title
        : '${episode.series} · ${episode.title}';
    setState(() => _lookupSaving = true);
    try {
      await reading.saveExternalWord(
        sourceType: SavedWordSourceType.listening,
        sourceId: sourceId,
        sourceTitle: sourceTitle,
        lemma: result.lemma,
        definition: result.definition,
        pronunciation: result.pronunciation,
        contextMeaning: meaning,
        sentence: sentence?.text ?? result.example ?? '',
        sentenceTranslation: sentence?.zh.trim().isNotEmpty == true
            ? sentence!.zh
            : result.exampleTranslation,
        paragraphIndex: lineIdx ?? 0,
      );
      if (_disposed || !mounted) return;
      setState(() {
        _lookupSaving = false;
        _lookupSaved = true;
        _lookupContextSaved = true;
      });
    } catch (error) {
      if (_disposed || !mounted) return;
      setState(() => _lookupSaving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('保存语境义失败：$error'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }
}
