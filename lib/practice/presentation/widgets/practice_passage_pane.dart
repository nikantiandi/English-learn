import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../reading/application/reading_controller.dart';
import '../../../reading/domain/models.dart' show SavedWordSourceType;
import '../../../reading/domain/text_utils.dart';
import '../../../services/app_http_client.dart';
import '../../../services/offline_dictionary_service.dart';
import '../../../services/pronunciation_service.dart';
import '../../../services/word_lookup_service.dart';
import '../../../theme.dart';
import '../../../widgets/study_word_popover.dart';
import '../../../widgets/ui_primitives.dart';
import '../../application/practice_controller.dart';
import '../../domain/attempt_state.dart';
import '../../domain/models.dart';

class PracticePassagePane extends StatefulWidget {
  const PracticePassagePane({
    super.key,
    required this.slice,
    required this.answers,
    required this.activeQuestionKey,
    required this.fontSize,
    required this.lookupEnabled,
    required this.isSubmitted,
    this.onTapBlank,
    this.onOpenSourcePdf,
    this.wordLookupService,
  });

  final SessionUnitSlice slice;
  final Map<String, AttemptAnswer> answers;
  final String? activeQuestionKey;
  final double fontSize;
  final bool lookupEnabled;
  final bool isSubmitted;
  final ValueChanged<int>? onTapBlank;
  final VoidCallback? onOpenSourcePdf;
  final WordLookupService? wordLookupService;

  @override
  State<PracticePassagePane> createState() => _PracticePassagePaneState();
}

class _PracticePassagePaneState extends State<PracticePassagePane> {
  static final RegExp _blankPattern = RegExp(r'\[\[(\d{1,2})\]\]');
  static final RegExp _translationNumPattern = RegExp(
    r'(?:\((4[6-9]|50)\)|(4[6-9]|50)\))',
  );

  final ScrollController _scrollController = ScrollController();
  final GlobalKey _stackKey = GlobalKey();
  final GlobalKey _popoverKey = GlobalKey();
  late final WordLookupService _lookupService;
  late final bool _ownsLookupService;
  late final PronunciationService _pronunciation;
  late final bool _ownsPronunciation;

  int _lookupSeq = 0;
  String? _lookupQuery;
  String? _lookupSentenceContext;
  Offset? _lookupAnchorGlobal;
  bool _lookupLoading = false;
  WordLookupResult? _lookupResult;
  String? _lookupError;
  bool _lookupSaved = false;
  bool _lookupSaving = false;

  @override
  void initState() {
    super.initState();
    PronunciationService? sharedPronunciation;
    try {
      sharedPronunciation = context.read<PronunciationService>();
    } catch (_) {
      sharedPronunciation = null;
    }
    _ownsPronunciation = sharedPronunciation == null;
    _pronunciation = sharedPronunciation ?? SystemPronunciationService();
    WordLookupService? sharedLookupService;
    if (widget.wordLookupService == null) {
      try {
        sharedLookupService = context.read<WordLookupService>();
      } catch (_) {
        sharedLookupService = null;
      }
    }
    _ownsLookupService =
        widget.wordLookupService == null && sharedLookupService == null;
    final reading = _tryReadReading(context);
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
    _lookupService =
        widget.wordLookupService ??
        sharedLookupService ??
        WordLookupService(
          localLookup: reading != null
              ? reading.lookupSavedWordByCandidates
              : (_) async => null,
          localLookupSync: reading?.lookupSavedWordByCandidatesSync,
          offlineDictionary: offlineDictionary,
          persistentCacheRead: reading?.getCachedWordLookup,
          persistentCacheWrite: reading?.cacheWordLookup,
          httpClientFactory: httpClientFactory,
        );
    HardwareKeyboard.instance.addHandler(_onHardwareKey);
  }

  bool _onHardwareKey(KeyEvent event) {
    if (!mounted || _lookupQuery == null) return false;
    if (event is KeyDownEvent &&
        event.logicalKey == LogicalKeyboardKey.escape) {
      _closeLookup();
      return true;
    }
    return false;
  }

  void _handleOutsidePointerDown(PointerDownEvent event) {
    if (_lookupQuery == null) return;
    final popoverBox =
        _popoverKey.currentContext?.findRenderObject() as RenderBox?;
    if (popoverBox != null) {
      final topLeft = popoverBox.localToGlobal(Offset.zero);
      final rect = topLeft & popoverBox.size;
      if (rect.contains(event.position)) {
        return;
      }
    }
    _closeLookup();
  }

  @override
  void didUpdateWidget(covariant PracticePassagePane oldWidget) {
    super.didUpdateWidget(oldWidget);
    final sliceChanged =
        oldWidget.slice.unit.unitId != widget.slice.unit.unitId ||
        oldWidget.slice.paper.paperId != widget.slice.paper.paperId;
    if (sliceChanged || !widget.lookupEnabled) {
      _closeLookup();
    }
    if (sliceChanged && _scrollController.hasClients) {
      _scrollController.jumpTo(0);
    }
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onHardwareKey);
    _scrollController.dispose();
    if (_ownsLookupService) {
      _lookupService.dispose();
    }
    if (_ownsPronunciation) {
      _pronunciation.dispose();
    } else {
      unawaited(_pronunciation.stop());
    }
    super.dispose();
  }

  ReadingController? _tryReadReading(BuildContext ctx) {
    try {
      return ctx.read<ReadingController>();
    } catch (_) {
      return null;
    }
  }

  void _closeLookup() {
    if (_lookupQuery == null) return;
    setState(() {
      _lookupQuery = null;
      _lookupResult = null;
      _lookupError = null;
      _lookupLoading = false;
    });
  }

  Future<void> _onWordTap(
    String word,
    String paragraphContext,
    Offset globalPosition,
  ) async {
    final seq = ++_lookupSeq;
    final instant = _lookupService.peekSync(word);
    setState(() {
      _lookupQuery = word;
      _lookupSentenceContext = paragraphContext;
      _lookupAnchorGlobal = globalPosition;
      _lookupLoading = instant == null;
      _lookupResult = instant;
      _lookupError = null;
      _lookupSaved =
          instant != null && instant.source == WordLookupSource.localWordbook;
      _lookupSaving = false;
    });
    if (instant != null) return;

    try {
      final result = await _lookupService.lookup(word);
      if (!mounted || seq != _lookupSeq) return;
      if (result == null) {
        setState(() {
          _lookupLoading = false;
          _lookupError = '暂未查到 “$word” 的释义';
        });
        return;
      }
      setState(() {
        _lookupLoading = false;
        _lookupResult = result;
        _lookupSaved = result.source == WordLookupSource.localWordbook;
      });
    } catch (e) {
      if (!mounted || seq != _lookupSeq) return;
      setState(() {
        _lookupLoading = false;
        _lookupError = '查词失败：$e';
      });
    }
  }

  Future<void> _saveLookedUpWord() async {
    final res = _lookupResult;
    final reading = _tryReadReading(context);
    if (res == null || reading == null || _lookupSaving || _lookupSaved) return;

    setState(() => _lookupSaving = true);
    try {
      final rawContext = _lookupSentenceContext ?? '';
      final sentence = rawContext.trim().isNotEmpty
          ? (firstSentenceContaining(rawContext, res.lemma) ?? rawContext)
          : (res.example ?? '');
      final slice = widget.slice;
      final saved = await reading.saveExternalWord(
        sourceType: SavedWordSourceType.practice,
        sourceId: '${slice.paper.paperId}:${slice.unit.unitId}',
        sourceTitle: '${slice.summary.title} · ${slice.unit.title}',
        lemma: res.lemma,
        definition: res.definition,
        pronunciation: res.pronunciation,
        sentence: sentence,
        sentenceTranslation: res.exampleTranslation,
      );
      final updated = res.copyWith(
        source: WordLookupSource.localWordbook,
        localWordId: saved.id,
      );
      _lookupService.putCache(updated);
      if (!mounted) return;
      setState(() {
        _lookupSaving = false;
        _lookupResult = updated;
        _lookupSaved = true;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _lookupSaving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('收藏到积累本失败：$e'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final unit = widget.slice.unit;
    final paper = widget.slice.paper;
    final summary = widget.slice.summary;

    return LayoutBuilder(
      builder: (context, constraints) {
        return Listener(
          behavior: HitTestBehavior.translucent,
          onPointerDown: _handleOutsidePointerDown,
          child: Stack(
            key: _stackKey,
            children: [
              NotificationListener<UserScrollNotification>(
                onNotification: (notification) {
                  if (notification.direction != ScrollDirection.idle &&
                      _lookupQuery != null) {
                    _closeLookup();
                  }
                  return false;
                },
                child: SingleChildScrollView(
                  controller: _scrollController,
                  padding: const EdgeInsets.fromLTRB(22, 18, 22, 32),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 780),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: context.palette.greenSoft,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  '${paper.year} ${paper.examType.displayName} · ${unit.title}',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    color: context.palette.greenDeep,
                                  ),
                                ),
                              ),
                              if (summary.sourceQuality == 'ocr_cleaned')
                                _OcrBadgeButton(
                                  tooltip: summary.qualityNote,
                                  onTap: widget.onOpenSourcePdf,
                                ),
                            ],
                          ),
                          if (unit.directions.trim().isNotEmpty) ...[
                            const SizedBox(height: 12),
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: context.palette.panelTint,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: context.palette.cardBorder,
                                ),
                              ),
                              child: Text(
                                unit.directions,
                                style: TextStyle(
                                  fontSize: (widget.fontSize - 1.5).clamp(
                                    12.5,
                                    16.0,
                                  ),
                                  height: 1.55,
                                  color: context.palette.inkSoft,
                                ),
                              ),
                            ),
                          ],
                          const SizedBox(height: 16),
                          if (unit.sectionKind == SectionKind.partB &&
                              unit.partBSubtype ==
                                  PartBSubtype.paragraphOrdering)
                            _buildOrderingPane(unit, paper.paperId)
                          else
                            ..._buildParagraphWidgets(unit, paper),
                          for (final item in widget.slice.visibleSubjectiveItems)
                            if (item.imageAssetPath != null) ...[
                              const SizedBox(height: 14),
                              _buildWritingImage(
                                context,
                                item.imageAssetPath!,
                              ),
                            ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              if (_lookupQuery != null && _lookupAnchorGlobal != null)
                _buildPositionedPopover(constraints),
            ],
          ),
        );
      },
    );
  }

  List<Widget> _buildParagraphWidgets(PracticeUnit unit, ExamPaper paper) {
    final textStyle = TextStyle(
      fontSize: widget.fontSize,
      height: 1.75,
      color: context.palette.ink,
    );
    final widgets = <Widget>[];
    for (var i = 0; i < unit.paragraphs.length; i++) {
      final p = unit.paragraphs[i];
      if (unit.sectionKind == SectionKind.cloze ||
          (unit.sectionKind == SectionKind.partB &&
              unit.partBSubtype == PartBSubtype.gapFilling)) {
        widgets.add(_buildBlankParagraph(p, paper, unit, textStyle));
      } else if (unit.sectionKind == SectionKind.translation &&
          paper.examType == ExamType.english1) {
        widgets.add(_buildTranslationParagraph(p, textStyle));
      } else if (widget.lookupEnabled) {
        widgets.add(
          InteractiveSentenceText(
            text: p,
            style: textStyle,
            enabled: true,
            onWordTap: (_, word, pos) => _onWordTap(word, p, pos),
          ),
        );
      } else {
        widgets.add(SelectableText(p, style: textStyle));
      }
      if (i < unit.paragraphs.length - 1) {
        widgets.add(const SizedBox(height: 14));
      }
    }
    return widgets;
  }

  Widget _buildBlankParagraph(
    String paragraph,
    ExamPaper paper,
    PracticeUnit unit,
    TextStyle baseStyle,
  ) {
    final parts = <({String? text, InlineSpan? span})>[];
    var cursor = 0;
    final questionByNum = {for (final q in unit.questions) q.number: q};

    for (final match in _blankPattern.allMatches(paragraph)) {
      if (match.start > cursor) {
        parts.add((text: paragraph.substring(cursor, match.start), span: null));
      }
      final qNum = int.parse(match.group(1)!);
      final qKey = buildQuestionKey(paper.paperId, qNum);
      final ans = widget.answers[qKey];
      final selected = ans?.answerText ?? '';
      final isActive = widget.activeQuestionKey == qKey;
      final qObj = questionByNum[qNum];

      var chipLabel = '[$qNum]';
      if (selected.isNotEmpty) {
        String? wordText;
        if (unit.sectionKind == SectionKind.cloze && qObj != null) {
          for (final opt in qObj.options) {
            if (opt.label == selected) {
              wordText = opt.text;
              break;
            }
          }
        }
        chipLabel = wordText != null ? '[$qNum] $wordText' : '[$qNum] $selected';
      }

      Color bg = isActive ? context.palette.greenSoft : context.palette.panelTint;
      Color fg = isActive ? context.palette.greenDeep : context.palette.ink;
      Color border = isActive ? context.palette.green : context.palette.border;
      if (widget.isSubmitted && ans?.isCorrect != null) {
        bg = ans!.isCorrect! ? context.palette.greenSoft : context.palette.dangerSoft;
        fg = ans.isCorrect! ? context.palette.greenDeep : context.palette.danger;
        border = ans.isCorrect! ? context.palette.green : context.palette.danger;
      }

      parts.add((
        text: null,
        span: WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 3),
            child: _InteractivePassageChip(
              label: chipLabel,
              tooltip: '跳转到第 $qNum 题',
              semanticLabel: '第 $qNum 题填空，${selected.isEmpty ? '未作答' : '已选 $selected'}',
              backgroundColor: bg,
              foregroundColor: fg,
              borderColor: border,
              isActive: isActive,
              fontSize: (widget.fontSize - 1.5).clamp(12.0, 15.5),
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              onTap: widget.onTapBlank == null
                  ? null
                  : () => widget.onTapBlank!(qNum),
            ),
          ),
        ),
      ));
      cursor = match.end;
    }
    if (cursor < paragraph.length) {
      parts.add((text: paragraph.substring(cursor), span: null));
    }
    return _InteractiveRichParagraph(
      parts: parts,
      style: baseStyle,
      enabled: widget.lookupEnabled,
      onWordTap: (word, pos) => _onWordTap(word, paragraph, pos),
    );
  }

  Widget _buildTranslationParagraph(String paragraph, TextStyle baseStyle) {
    final parts = <({String? text, InlineSpan? span})>[];
    var cursor = 0;
    for (final m in _translationNumPattern.allMatches(paragraph)) {
      if (m.start > cursor) {
        parts.add((text: paragraph.substring(cursor, m.start), span: null));
      }
      parts.add((
        text: null,
        span: TextSpan(
          text: ' ${m.group(0)} ',
          style: TextStyle(
            backgroundColor: context.palette.greenSoft,
            color: context.palette.greenDeep,
            fontWeight: FontWeight.w700,
          ),
        ),
      ));
      cursor = m.end;
    }
    if (cursor < paragraph.length) {
      parts.add((text: paragraph.substring(cursor), span: null));
    }
    return _InteractiveRichParagraph(
      parts: parts,
      style: baseStyle,
      enabled: widget.lookupEnabled,
      onWordTap: (word, pos) => _onWordTap(word, paragraph, pos),
    );
  }

  Widget _buildOrderingPane(PracticeUnit unit, String paperId) {
    final fixedLabels = {
      for (final slot in unit.sequenceSlots)
        if (slot.isFixed && (slot.fixedLabel ?? '').trim().isNotEmpty)
          slot.fixedLabel!.trim().toUpperCase(),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (unit.sequenceSlots.isNotEmpty) ...[
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (var i = 0; i < unit.sequenceSlots.length; i++) ...[
                if (i > 0)
                  Icon(
                    Icons.arrow_forward,
                    size: 14,
                    color: context.palette.muted,
                  ),
                _buildSequenceChip(unit.sequenceSlots[i], paperId),
              ],
            ],
          ),
          const SizedBox(height: 16),
        ],
        for (final opt in unit.optionPool) ...[
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: context.palette.panel,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: context.palette.cardBorder),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      '[${opt.label}]',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: context.palette.greenDeep,
                      ),
                    ),
                    if (fixedLabels.contains(opt.label.trim().toUpperCase())) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: context.palette.navActive,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          '已固定',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: context.palette.inkSoft,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 6),
                if (widget.lookupEnabled)
                  InteractiveSentenceText(
                    text: opt.text,
                    style: TextStyle(
                      fontSize: widget.fontSize,
                      height: 1.7,
                      color: context.palette.ink,
                    ),
                    enabled: true,
                    onWordTap: (_, word, pos) =>
                        _onWordTap(word, opt.text, pos),
                  )
                else
                  SelectableText(
                    opt.text,
                    style: TextStyle(
                      fontSize: widget.fontSize,
                      height: 1.7,
                      color: context.palette.ink,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildSequenceChip(SequenceSlot slot, String paperId) {
    if (slot.isFixed) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: context.palette.navActive,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          '固定 ${slot.fixedLabel ?? ''}',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: context.palette.ink,
          ),
        ),
      );
    }
    final qNum = slot.questionNumber ?? 0;
    final key = buildQuestionKey(paperId, qNum);
    final ans = widget.answers[key];
    final selected = ans?.answerText ?? '';
    final isActive = widget.activeQuestionKey == key;

    Color bg = (isActive || selected.isNotEmpty)
        ? context.palette.greenSoft
        : context.palette.panel;
    Color fg = (isActive || selected.isNotEmpty)
        ? context.palette.greenDeep
        : context.palette.muted;
    Color border = (isActive || selected.isNotEmpty)
        ? context.palette.green
        : context.palette.border;
    if (widget.isSubmitted && ans?.isCorrect != null) {
      bg = ans!.isCorrect! ? context.palette.greenSoft : context.palette.dangerSoft;
      fg = ans.isCorrect! ? context.palette.greenDeep : context.palette.danger;
      border = ans.isCorrect! ? context.palette.green : context.palette.danger;
    }

    return _InteractivePassageChip(
      label: selected.isNotEmpty ? '$qNum: $selected' : '$qNum',
      tooltip: '跳转到第 $qNum 题',
      semanticLabel: '排序题第 $qNum 题，${selected.isEmpty ? '未作答' : '已选 $selected'}',
      backgroundColor: bg,
      foregroundColor: fg,
      borderColor: border,
      isActive: isActive,
      fontSize: 12.5,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      onTap: widget.onTapBlank == null ? null : () => widget.onTapBlank!(qNum),
    );
  }

  Widget _buildWritingImage(BuildContext context, String assetPath) {
    return _WritingImageCard(
      assetPath: assetPath,
      onTap: () {
        showDialog<void>(
          context: context,
          barrierColor: context.palette.dialogBarrier,
          builder: (dialogContext) => Dialog(
            backgroundColor: context.palette.panel,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadii.dialog),
              side: BorderSide(color: context.palette.border),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: InteractiveViewer(
                      child: Image.asset(assetPath, fit: BoxFit.contain),
                    ),
                  ),
                  const SizedBox(height: 12),
                  AppButton(
                    label: '关闭',
                    variant: AppButtonVariant.secondary,
                    onPressed: () => Navigator.of(dialogContext).pop(),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildPositionedPopover(BoxConstraints constraints) {
    final box = _stackKey.currentContext?.findRenderObject() as RenderBox?;
    final local = box != null
        ? box.globalToLocal(_lookupAnchorGlobal!)
        : Offset(constraints.maxWidth / 2, constraints.maxHeight / 2);
    final popoverWidth = math.min(
      320.0,
      math.max(200.0, constraints.maxWidth - 24.0),
    );
    final maxLeft = math.max(12.0, constraints.maxWidth - popoverWidth - 12.0);
    final left = (local.dx - 40).clamp(12.0, maxLeft).toDouble();
    final belowTop = local.dy + 16;
    double? top;
    double? bottom;
    if (belowTop + 260 <= constraints.maxHeight - 8) {
      top = belowTop.clamp(12.0, math.max(12.0, constraints.maxHeight - 120.0));
    } else {
      final maxBottom = math.max(12.0, constraints.maxHeight - 120.0);
      bottom = (constraints.maxHeight - local.dy + 14)
          .clamp(12.0, maxBottom)
          .toDouble();
    }
    return Positioned(
      left: left,
      top: top,
      bottom: bottom,
      child: KeyedSubtree(
        key: _popoverKey,
        child: StudyWordPopover(
          key: const ValueKey('practice-word-popover'),
          query: _lookupQuery!,
          loading: _lookupLoading,
          result: _lookupResult,
          error: _lookupError,
          saved: _lookupSaved,
          saving: _lookupSaving,
          onSpeak: () {
            final target = _lookupResult?.lemma ?? _lookupQuery ?? '';
            if (target.isNotEmpty) {
              _pronunciation.speak(target);
            }
          },
          onSave: _saveLookedUpWord,
          onRetry: () {
            final q = _lookupQuery;
            final ctx = _lookupSentenceContext ?? '';
            final pos = _lookupAnchorGlobal ?? Offset.zero;
            if (q != null) _onWordTap(q, ctx, pos);
          },
          onClose: _closeLookup,
          onPointerEnter: () {},
          onPointerExit: () {},
        ),
      ),
    );
  }
}

class _InteractiveRichParagraph extends StatefulWidget {
  const _InteractiveRichParagraph({
    required this.parts,
    required this.style,
    required this.enabled,
    required this.onWordTap,
  });

  final List<({String? text, InlineSpan? span})> parts;
  final TextStyle style;
  final bool enabled;
  final void Function(String word, Offset globalPosition) onWordTap;

  @override
  State<_InteractiveRichParagraph> createState() =>
      _InteractiveRichParagraphState();
}

class _InteractiveRichParagraphState extends State<_InteractiveRichParagraph> {
  final Map<int, TapGestureRecognizer> _recognizers = {};
  final List<({InlineSpan? span, List<SentenceToken>? tokens})> _compiled = [];
  int? _hoveredTokenId;
  Offset _lastTapGlobal = Offset.zero;

  @override
  void initState() {
    super.initState();
    _rebuild();
  }

  @override
  void didUpdateWidget(covariant _InteractiveRichParagraph oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.enabled != widget.enabled ||
        oldWidget.parts.length != widget.parts.length ||
        !_sameTextParts(oldWidget.parts, widget.parts)) {
      _hoveredTokenId = null;
      _rebuild();
    }
  }

  bool _sameTextParts(
    List<({String? text, InlineSpan? span})> a,
    List<({String? text, InlineSpan? span})> b,
  ) {
    for (var i = 0; i < a.length; i++) {
      if (a[i].text != b[i].text) return false;
    }
    return true;
  }

  @override
  void dispose() {
    _disposeRecognizers();
    super.dispose();
  }

  void _disposeRecognizers() {
    for (final r in _recognizers.values) {
      r.dispose();
    }
    _recognizers.clear();
  }

  void _rebuild() {
    _disposeRecognizers();
    _compiled.clear();
    var tokenCounter = 0;
    for (final part in widget.parts) {
      if (part.span != null) {
        _compiled.add((span: part.span, tokens: null));
        continue;
      }
      final raw = part.text ?? '';
      if (!widget.enabled) {
        _compiled.add((span: TextSpan(text: raw), tokens: null));
        continue;
      }
      final tokens = tokenizeEnglishSentence(raw);
      for (final tok in tokens) {
        final id = tokenCounter++;
        if (tok.isWord) {
          final word = tok.text;
          _recognizers[id] = TapGestureRecognizer()
            ..onTapDown = (details) {
              _lastTapGlobal = details.globalPosition;
            }
            ..onTap = () => widget.onWordTap(word, _lastTapGlobal);
        }
      }
      _compiled.add((span: null, tokens: tokens));
    }
  }

  @override
  Widget build(BuildContext context) {
    final children = <InlineSpan>[];
    var tokenCounter = 0;
    for (var pIdx = 0; pIdx < widget.parts.length; pIdx++) {
      final orig = widget.parts[pIdx];
      if (orig.span != null) {
        children.add(orig.span!);
        continue;
      }
      final comp = _compiled[pIdx];
      final tokens = comp.tokens;
      if (tokens == null) {
        children.add(comp.span!);
        continue;
      }
      for (final tok in tokens) {
        final id = tokenCounter++;
        if (!tok.isWord) {
          children.add(TextSpan(text: tok.text));
          continue;
        }
        final isHovered = _hoveredTokenId == id;
        children.add(
          TextSpan(
            text: tok.text,
            style: isHovered
                ? TextStyle(
                    backgroundColor: context.palette.hover,
                    decoration: TextDecoration.underline,
                    decorationColor: context.palette.muted,
                    decorationStyle: TextDecorationStyle.dotted,
                  )
                : null,
            mouseCursor: SystemMouseCursors.click,
            recognizer: _recognizers[id],
            onEnter: (_) {
              if (_hoveredTokenId != id) {
                setState(() => _hoveredTokenId = id);
              }
            },
            onExit: (_) {
              if (_hoveredTokenId == id) {
                setState(() => _hoveredTokenId = null);
              }
            },
          ),
        );
      }
    }
    return Text.rich(TextSpan(style: widget.style, children: children));
  }
}

class _OcrBadgeButton extends StatefulWidget {
  const _OcrBadgeButton({required this.tooltip, required this.onTap});

  final String tooltip;
  final VoidCallback? onTap;

  @override
  State<_OcrBadgeButton> createState() => _OcrBadgeButtonState();
}

class _OcrBadgeButtonState extends State<_OcrBadgeButton> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null;
    final effectiveTooltip = widget.tooltip.trim().isNotEmpty
        ? widget.tooltip
        : '打开原卷 PDF 对照查看';

    return Semantics(
      button: true,
      enabled: enabled,
      label: 'OCR 清洗版，对照原卷 PDF',
      child: Tooltip(
        message: effectiveTooltip,
        child: MouseRegion(
          cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
          child: Material(
            color: _hovered && enabled
                ? context.palette.hover
                : context.palette.highlight,
            borderRadius: BorderRadius.circular(6),
            child: InkWell(
              onTap: widget.onTap,
              canRequestFocus: enabled,
              borderRadius: BorderRadius.circular(6),
              onHover: (h) {
                if (_hovered != h) setState(() => _hovered = h);
              },
              onFocusChange: (f) {
                if (_focused != f) setState(() => _focused = f);
              },
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: _focused && enabled
                        ? context.palette.focusRing
                        : (_hovered && enabled
                              ? context.palette.starActive
                              : context.palette.highlightBorder),
                    width: _focused && enabled ? 2.0 : 1.0,
                  ),
                ),
                child: Text(
                  'OCR 清洗版 · 对照原卷',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: context.palette.starActive,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _InteractivePassageChip extends StatefulWidget {
  const _InteractivePassageChip({
    required this.label,
    required this.tooltip,
    required this.semanticLabel,
    required this.backgroundColor,
    required this.foregroundColor,
    required this.borderColor,
    required this.isActive,
    required this.fontSize,
    required this.padding,
    required this.onTap,
  });

  final String label;
  final String tooltip;
  final String semanticLabel;
  final Color backgroundColor;
  final Color foregroundColor;
  final Color borderColor;
  final bool isActive;
  final double fontSize;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;

  @override
  State<_InteractivePassageChip> createState() =>
      _InteractivePassageChipState();
}

class _InteractivePassageChipState extends State<_InteractivePassageChip> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null;
    final effectiveBorder = _focused && enabled
        ? context.palette.focusRing
        : (_hovered && enabled ? context.palette.borderStrong : widget.borderColor);

    return Semantics(
      button: true,
      selected: widget.isActive,
      enabled: enabled,
      label: widget.semanticLabel,
      child: Tooltip(
        message: widget.tooltip,
        child: MouseRegion(
          cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
          child: Material(
            color: _hovered && enabled
                ? Color.lerp(widget.backgroundColor, context.palette.hover, 0.35)!
                : widget.backgroundColor,
            borderRadius: BorderRadius.circular(6),
            child: InkWell(
              onTap: widget.onTap,
              canRequestFocus: enabled,
              borderRadius: BorderRadius.circular(6),
              onHover: (h) {
                if (_hovered != h) setState(() => _hovered = h);
              },
              onFocusChange: (f) {
                if (_focused != f) setState(() => _focused = f);
              },
              child: Container(
                padding: widget.padding,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: effectiveBorder,
                    width: _focused && enabled
                        ? 2.0
                        : (widget.isActive ? 1.5 : 1.0),
                  ),
                ),
                child: Text(
                  widget.label,
                  style: TextStyle(
                    fontSize: widget.fontSize,
                    fontWeight: FontWeight.w600,
                    color: widget.foregroundColor,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _WritingImageCard extends StatefulWidget {
  const _WritingImageCard({required this.assetPath, required this.onTap});

  final String assetPath;
  final VoidCallback onTap;

  @override
  State<_WritingImageCard> createState() => _WritingImageCardState();
}

class _WritingImageCardState extends State<_WritingImageCard> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final effectiveBorder = _focused
        ? context.palette.focusRing
        : (_hovered ? context.palette.borderStrong : context.palette.cardBorder);

    return Semantics(
      button: true,
      label: '写作配图，点击放大查看',
      child: Tooltip(
        message: '点击放大查看写作配图',
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: Material(
            color: context.palette.panel,
            borderRadius: BorderRadius.circular(10),
            child: InkWell(
              onTap: widget.onTap,
              canRequestFocus: true,
              borderRadius: BorderRadius.circular(10),
              onHover: (h) {
                if (_hovered != h) setState(() => _hovered = h);
              },
              onFocusChange: (f) {
                if (_focused != f) setState(() => _focused = f);
              },
              child: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: effectiveBorder,
                    width: _focused ? 2.0 : 1.0,
                  ),
                ),
                child: Column(
                  children: [
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 340),
                      child: Image.asset(
                        widget.assetPath,
                        fit: BoxFit.contain,
                        errorBuilder: (_, _, _) => const Padding(
                          padding: EdgeInsets.all(20),
                          child: Text('配图加载失败，请点击打开原卷 PDF 查看。'),
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.zoom_in, size: 14, color: context.palette.muted),
                        const SizedBox(width: 4),
                        Text(
                          '点击图片可放大查看',
                          style: TextStyle(fontSize: 12, color: context.palette.muted),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
