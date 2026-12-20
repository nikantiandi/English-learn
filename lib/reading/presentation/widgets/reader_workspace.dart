import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../application/reading_controller.dart';
import '../../application/reading_tts_controller.dart';
import '../../domain/models.dart';
import '../../services/reading_speech_coordinator.dart';
import '../reader_colors.dart';
import 'reader_navigation.dart';
import 'reader_overlay_coordinator.dart';
import 'reader_paragraph_block.dart';
import 'reader_search_bar.dart';
import 'reader_toolbar.dart';

class ReaderWorkspaceCallbacks {
  const ReaderWorkspaceCallbacks({
    required this.onScrollNotification,
    required this.onSearchChanged,
    required this.onCloseSearch,
    required this.onPreviousSearch,
    required this.onNextSearch,
    required this.onOpenParagraphTools,
    required this.onToolsTabChanged,
    required this.onCloseTools,
    required this.onTranslateParagraph,
    this.onRetranslateParagraph,
    required this.onToggleBookmark,
    required this.onEditNote,
    required this.onEditWord,
    required this.onPlayFrom,
    required this.onSpeakShort,
    required this.onUpdateSettings,
    required this.onToolsResizeStart,
    required this.onToolsResizeUpdate,
    required this.onToolsResizeEnd,
  });

  final bool Function(ScrollNotification) onScrollNotification;
  final ValueChanged<String> onSearchChanged;
  final VoidCallback onCloseSearch;
  final VoidCallback onPreviousSearch;
  final VoidCallback onNextSearch;
  final ValueChanged<int> onOpenParagraphTools;
  final ValueChanged<int> onToolsTabChanged;
  final VoidCallback onCloseTools;
  final void Function(int paragraphIndex, String text) onTranslateParagraph;
  final void Function(int paragraphIndex, String text)? onRetranslateParagraph;
  final void Function(int paragraphIndex, String text) onToggleBookmark;
  final void Function(int paragraphIndex, String text) onEditNote;
  final ValueChanged<SavedWordContext> onEditWord;
  final ValueChanged<int> onPlayFrom;
  final ValueChanged<String> onSpeakShort;
  final ValueChanged<ReadingSettings> onUpdateSettings;
  final GestureDragStartCallback onToolsResizeStart;
  final GestureDragUpdateCallback onToolsResizeUpdate;
  final GestureDragEndCallback onToolsResizeEnd;
}

class ReaderWorkspace extends StatelessWidget {
  const ReaderWorkspace({
    super.key,
    required this.article,
    required this.paragraphs,
    required this.metadata,
    required this.settings,
    required this.colors,
    required this.scrollController,
    required this.paragraphKeys,
    required this.progressNotifier,
    required this.ttsController,
    required this.speechCoordinator,
    required this.overlayCoordinator,
    required this.activeAnnotations,
    required this.savedLemmas,
    required this.showTools,
    required this.toolsPanelWidth,
    required this.focusedParagraphIndex,
    this.focusedParagraphIndices = const [],
    required this.toolsTabIndex,
    required this.toolsPanel,
    required this.showSearch,
    required this.searchQuery,
    required this.searchMatches,
    required this.searchMatchIndex,
    required this.searchController,
    required this.searchFocusNode,
    required this.callbacks,
  });

  final ReadingArticle article;
  final List<String> paragraphs;
  final String metadata;
  final ReadingSettings settings;
  final ReaderColors colors;
  final ScrollController scrollController;
  final List<GlobalKey> paragraphKeys;
  final ValueNotifier<double> progressNotifier;
  final ReadingTtsController ttsController;
  final ReadingSpeechCoordinator speechCoordinator;
  final ReaderOverlayCoordinator overlayCoordinator;
  final List<ReadingAnnotation> activeAnnotations;
  final Set<String> savedLemmas;
  final bool showTools;
  final double toolsPanelWidth;
  final int focusedParagraphIndex;
  final List<int> focusedParagraphIndices;
  final int toolsTabIndex;
  final Widget toolsPanel;
  final bool showSearch;
  final String searchQuery;
  final List<ReaderSearchMatch> searchMatches;
  final int searchMatchIndex;
  final TextEditingController searchController;
  final FocusNode searchFocusNode;
  final ReaderWorkspaceCallbacks callbacks;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final showLocator = paragraphs.length > 1;
        final readerStack = Stack(
          children: [
            Positioned.fill(
              child: NotificationListener<ScrollNotification>(
                onNotification: callbacks.onScrollNotification,
                child: ListView.builder(
                  key: const ValueKey('reader-scroll-view'),
                  controller: scrollController,
                  itemCount: paragraphs.length + 2,
                  padding: EdgeInsets.zero,
                  itemBuilder: (context, index) {
                    final isParagraph = index > 0 && index <= paragraphs.length;
                    Widget child;
                    if (index == 0) {
                      child = Padding(
                        padding: const EdgeInsets.only(top: 32),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              article.title,
                              style: TextStyle(
                                fontSize: 27,
                                height: 1.3,
                                letterSpacing: -0.3,
                                fontWeight: FontWeight.w700,
                                fontFamily: settings.font.fontFamily,
                                color: colors.text,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Text(
                              metadata,
                              style: TextStyle(
                                fontSize: 12,
                                height: 1.45,
                                color: colors.muted,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                            const SizedBox(height: 18),
                            Divider(height: 1, color: colors.cardBorder),
                            const SizedBox(height: 22),
                          ],
                        ),
                      );
                    } else if (index <= paragraphs.length) {
                      final paragraphIndex = index - 1;
                      final currentSearchMatch =
                          showSearch && searchMatchIndex < searchMatches.length
                          ? searchMatches[searchMatchIndex]
                          : null;
                      child =
                          Selector<
                            ReadingController,
                            ({
                              String? translation,
                              String? streaming,
                              bool loading,
                              String? error,
                            })
                          >(
                            selector: (context, value) => (
                              translation:
                                  value.activeTranslations[paragraphIndex],
                              streaming:
                                  value.streamingTranslations[paragraphIndex],
                              loading: value.translationLoading.contains(
                                paragraphIndex,
                              ),
                              error: value.translationErrors[paragraphIndex],
                            ),
                            builder: (context, state, _) =>
                                ReaderParagraphBlock(
                                  key: ValueKey(
                                    'reading-paragraph-$paragraphIndex',
                                  ),
                                  index: paragraphIndex,
                                  text: paragraphs[paragraphIndex],
                                  fontSize: settings.fontSize,
                                  lineHeight: settings.lineHeight,
                                  fontFamily: settings.font.fontFamily,
                                  colors: colors,
                                  focusMode: settings.focusMode,
                                  contentWidth: settings.contentWidth,
                                  lookupEnabled: settings.lookupEnabled,
                                  activeTokenIndex: overlayCoordinator
                                      .activeTokenIndexFor(paragraphIndex),
                                  highlightQuery:
                                      showSearch && searchQuery.isNotEmpty
                                      ? searchQuery
                                      : null,
                                  highlightMatchIndex:
                                      currentSearchMatch?.paragraphIndex ==
                                          paragraphIndex
                                      ? currentSearchMatch!.occurrenceIndex
                                      : null,
                                  speechHighlightQuery:
                                      ttsController.hasActiveSession &&
                                          ttsController.currentParagraphIndex ==
                                              paragraphIndex
                                      ? ttsController.currentSentenceText
                                      : null,
                                  bilingualMode: settings.bilingualMode,
                                  translation: state.translation,
                                  streamingTranslation: state.streaming,
                                  translationLoading: state.loading,
                                  translationError: state.error,
                                  onTranslate: () =>
                                      callbacks.onTranslateParagraph(
                                        paragraphIndex,
                                        paragraphs[paragraphIndex],
                                      ),
                                  onRetranslate:
                                      callbacks.onRetranslateParagraph == null
                                      ? null
                                      : () => callbacks.onRetranslateParagraph!(
                                          paragraphIndex,
                                          paragraphs[paragraphIndex],
                                        ),
                                  annotations: activeAnnotations
                                      .where(
                                        (item) =>
                                            item.paragraphIndex ==
                                            paragraphIndex,
                                      )
                                      .toList(growable: false),
                                  savedLemmas: savedLemmas,
                                  highlightSavedWords:
                                      settings.highlightSavedWords,
                                  isToolsFocused:
                                      showTools &&
                                      toolsTabIndex == 0 &&
                                      (focusedParagraphIndices.isNotEmpty
                                          ? focusedParagraphIndices.contains(
                                              paragraphIndex,
                                            )
                                          : focusedParagraphIndex ==
                                                paragraphIndex),
                                  selectionKey: overlayCoordinator
                                      .selectionKeyFor(paragraphIndex),
                                  onWordHoverEnter:
                                      (tokenIndex, word, position) =>
                                          overlayCoordinator.onWordHoverEnter(
                                            context,
                                            paragraphIndex,
                                            tokenIndex,
                                            word,
                                            position,
                                          ),
                                  onWordHoverExit: (tokenIndex) =>
                                      overlayCoordinator.onWordHoverExit(
                                        context,
                                        tokenIndex,
                                      ),
                                  onWordTap: (tokenIndex, word, position) =>
                                      overlayCoordinator.onWordTap(
                                        context,
                                        paragraphIndex,
                                        tokenIndex,
                                        word,
                                        position,
                                      ),
                                  onToggleBookmark: () =>
                                      callbacks.onToggleBookmark(
                                        paragraphIndex,
                                        paragraphs[paragraphIndex],
                                      ),
                                  onEditNote: () => callbacks.onEditNote(
                                    paragraphIndex,
                                    paragraphs[paragraphIndex],
                                  ),
                                  onSpeak: () =>
                                      callbacks.onPlayFrom(paragraphIndex),
                                  onOpenTools: () => callbacks
                                      .onOpenParagraphTools(paragraphIndex),
                                  onSelectionChanged: (content) =>
                                      overlayCoordinator.onSelectionChanged(
                                        context,
                                        paragraphIndex,
                                        content,
                                      ),
                                  onSelectionPointerUp: (position) =>
                                      overlayCoordinator.onSelectionPointerUp(
                                        context,
                                        paragraphIndex,
                                        position,
                                      ),
                                ),
                          );
                    } else {
                      child = const SizedBox(height: 80);
                    }
                    if (isParagraph) {
                      child = KeyedSubtree(
                        key: paragraphKeys[index - 1],
                        child: child,
                      );
                    }
                    return Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 28),
                      child: isParagraph
                          ? child
                          : LayoutBuilder(
                              builder: (context, itemConstraints) {
                                final layout = ReaderColumnLayout.resolve(
                                  availableWidth: itemConstraints.maxWidth,
                                  preferredContentWidth: settings.contentWidth,
                                  focusMode: settings.focusMode,
                                );
                                return Padding(
                                  padding: EdgeInsets.only(
                                    left: layout.contentLeft,
                                  ),
                                  child: Align(
                                    alignment: Alignment.topLeft,
                                    child: SizedBox(
                                      width: layout.contentWidth,
                                      child: child,
                                    ),
                                  ),
                                );
                              },
                            ),
                    );
                  },
                ),
              ),
            ),
            if (showLocator)
              Positioned(
                top: 76,
                bottom: 76,
                right: 2,
                width: 18,
                child: ReaderParagraphLocator(
                  key: const ValueKey('reading-paragraph-locator'),
                  progress: progressNotifier,
                  colors: colors,
                  onJump: (fraction) {
                    if (!scrollController.hasClients) return;
                    final position = scrollController.position;
                    if (!position.hasContentDimensions) return;
                    final clamped = fraction.clamp(0.0, 1.0);
                    final target =
                        position.minScrollExtent +
                        (position.maxScrollExtent - position.minScrollExtent) *
                            clamped;
                    scrollController.jumpTo(
                      target.clamp(
                        position.minScrollExtent,
                        position.maxScrollExtent,
                      ),
                    );
                  },
                ),
              ),
            if (showSearch)
              Positioned(
                top: 8,
                left: 28,
                right: settings.focusMode ? 76 : 28,
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 560),
                    child: ReaderSearchBar(
                      controller: searchController,
                      focusNode: searchFocusNode,
                      colors: colors,
                      query: searchQuery,
                      matchCount: searchMatches.length,
                      currentMatch: searchMatchIndex,
                      onChanged: callbacks.onSearchChanged,
                      onClose: callbacks.onCloseSearch,
                      onPrevious: callbacks.onPreviousSearch,
                      onNext: callbacks.onNextSearch,
                    ),
                  ),
                ),
              ),
            if (settings.focusMode)
              Positioned(
                top: 12,
                right: 12,
                child: ReaderFocusExitButton(
                  colors: colors,
                  onPressed: () => callbacks.onUpdateSettings(
                    settings.copyWith(focusMode: false),
                  ),
                ),
              ),
          ],
        );
        final reader = showLocator
            ? ScrollConfiguration(
                behavior: ScrollConfiguration.of(context)
                    .copyWith(scrollbars: false),
                child: readerStack,
              )
            : readerStack;
        final panelWidth = toolsPanelWidth.clamp(300.0, 560.0).toDouble();
        final overlayPanelWidth = math
            .min(panelWidth, math.max(0.0, constraints.maxWidth - 24.0))
            .toDouble();
        const resizerWidth = 8.0;
        if (constraints.maxWidth - panelWidth - resizerWidth < 580.0) {
          return Stack(
            children: [
              Positioned.fill(child: reader),
              if (showTools) ...[
                Positioned.fill(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: callbacks.onCloseTools,
                    child: const ColoredBox(color: Color(0x24000000)),
                  ),
                ),
                Positioned(
                  top: 0,
                  bottom: 0,
                  right: 0,
                  width: overlayPanelWidth,
                  child: DecoratedBox(
                    decoration: const BoxDecoration(
                      boxShadow: [
                        BoxShadow(
                          color: Color(0x33000000),
                          blurRadius: 18,
                          offset: Offset(-4, 0),
                        ),
                      ],
                    ),
                    child: toolsPanel,
                  ),
                ),
              ],
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: reader),
            if (showTools) ...[
              MouseRegion(
                cursor: SystemMouseCursors.resizeColumn,
                child: GestureDetector(
                  key: const ValueKey('reading-tools-resizer'),
                  behavior: HitTestBehavior.opaque,
                  onHorizontalDragStart: callbacks.onToolsResizeStart,
                  onHorizontalDragUpdate: callbacks.onToolsResizeUpdate,
                  onHorizontalDragEnd: callbacks.onToolsResizeEnd,
                  child: SizedBox(
                    width: 8,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        Positioned(
                          top: 0,
                          bottom: 0,
                          width: 1,
                          child: ColoredBox(color: colors.cardBorder),
                        ),
                        Container(
                          width: 3,
                          height: 28,
                          decoration: BoxDecoration(
                            color: colors.border,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              SizedBox(width: panelWidth, child: toolsPanel),
            ],
          ],
        );
      },
    );
  }
}
