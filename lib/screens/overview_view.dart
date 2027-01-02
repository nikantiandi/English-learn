import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:english_learn_shared/daily_quotes.dart';
import '../models.dart';
import '../practice/application/practice_controller.dart';
import '../practice/domain/models.dart';
import '../reading/application/reading_controller.dart';
import '../reading/domain/models.dart';
import '../services/check_in_store.dart';
import '../services/daily_quote_service.dart';
import '../services/listening_progress_service.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../widgets/hero_banner.dart';
import '../widgets/stats_card.dart';
import '../widgets/top_strip.dart';
import '../widgets/ui_primitives.dart';

class OverviewView extends StatelessWidget {
  const OverviewView({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const TopStrip(
          icon: Icons.space_dashboard_outlined,
          label: '学习总览 · 本机',
          showActions: false,
        ),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final wide = constraints.maxWidth >= 980;
              // HeroBanner 内部已为吉祥物破框预留顶部空间，外层保持均匀留白即可。
              const topPadding = 16.0;
              final horizontalPadding = wide ? 36.0 : 28.0;
              final verticalPadding = topPadding + 28.0;
              final minHeight = (constraints.maxHeight - verticalPadding)
                  .clamp(0.0, constraints.maxHeight)
                  .toDouble();
              return SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(
                  horizontalPadding,
                  topPadding,
                  horizontalPadding,
                  28,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: wide ? 1080 : 820,
                      minHeight: minHeight,
                    ),
                    child: const Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _DailyQuoteCard(),
                        SizedBox(height: 16),
                        _ContinueLearningBar(),
                        SizedBox(height: 16),
                        StatsCard(),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _ContinueLearningBar extends StatelessWidget {
  const _ContinueLearningBar();

  @override
  Widget build(BuildContext context) {
    final app = context.read<AppState>();
    final listening = context
        .select<
          AppState,
          ({List<Episode> episodes, ListeningProgressData progress})
        >((s) => (episodes: s.episodes, progress: s.listeningProgress));

    final readingSnap = context
        .select<
          ReadingController?,
          ({
            bool available,
            ArticleListItem? resumeArticle,
            int articleCount,
            int savedWordCount,
          })
        >((c) {
          if (c == null) {
            return (
              available: false,
              resumeArticle: null,
              articleCount: 0,
              savedWordCount: 0,
            );
          }
          ArticleListItem? best;
          for (final item in c.articles) {
            final progress = item.progress;
            if (progress == null || progress.percent <= 0) continue;
            if (best == null) {
              best = item;
              continue;
            }
            final bestDone = best.progress?.completedAt != null;
            final curDone = progress.completedAt != null;
            if (bestDone && !curDone) {
              best = item;
            } else if (bestDone == curDone &&
                progress.updatedAt.isAfter(best.progress!.updatedAt)) {
              best = item;
            }
          }
          return (
            available: true,
            resumeArticle: best,
            articleCount: c.articles.length,
            savedWordCount: c.savedWords.length,
          );
        });

    final practiceSnap = context
        .select<
          PracticeController?,
          ({
            bool available,
            PracticeAttempt? draft,
            String? draftTitle,
            int wrongCount,
            int paperCount,
          })
        >((c) {
          if (c == null) {
            return (
              available: false,
              draft: null,
              draftTitle: null,
              wrongCount: 0,
              paperCount: 0,
            );
          }
          final draft = c.latestDraft;
          final draftTitle = draft == null
              ? null
              : (c.paperSummaryById(draft.paperId)?.title ?? draft.paperId);
          return (
            available: true,
            draft: draft,
            draftTitle: draftTitle,
            wrongCount: c.wrongEntries
                .where((e) => e.status == WrongEntryStatus.active)
                .length,
            paperCount: c.papers.length,
          );
        });

    // 找出最近学过的一集精听（优先未听完分集，全已完成时再回退到最近一集）。
    Episode? resumeEpisode;
    EpisodeProgress? resumeEpisodeProgress;
    Episode? latestCompletedEpisode;
    EpisodeProgress? latestCompletedProgress;
    for (final ep in listening.episodes) {
      final prog = listening.progress.forEpisode(ep.dirPath);
      if (prog == null || !prog.hasStarted) continue;
      if (!prog.completed) {
        if (resumeEpisodeProgress == null) {
          resumeEpisode = ep;
          resumeEpisodeProgress = prog;
          continue;
        }
        final prevTime = resumeEpisodeProgress.lastStudiedAt;
        final curTime = prog.lastStudiedAt;
        if (curTime != null && (prevTime == null || curTime.isAfter(prevTime))) {
          resumeEpisode = ep;
          resumeEpisodeProgress = prog;
        }
      } else {
        if (latestCompletedProgress == null) {
          latestCompletedEpisode = ep;
          latestCompletedProgress = prog;
          continue;
        }
        final prevTime = latestCompletedProgress.lastStudiedAt;
        final curTime = prog.lastStudiedAt;
        if (curTime != null && (prevTime == null || curTime.isAfter(prevTime))) {
          latestCompletedEpisode = ep;
          latestCompletedProgress = prog;
        }
      }
    }
    if (resumeEpisode == null) {
      resumeEpisode = latestCompletedEpisode;
      resumeEpisodeProgress = latestCompletedProgress;
    }

    final listeningCard = _QuickEntryCard(
      key: const ValueKey('overview-continue-listening'),
      icon: Icons.headphones_outlined,
      eyebrow: resumeEpisode != null ? '继续精听' : '听力精听',
      title: resumeEpisode != null
          ? resumeEpisode.title
          : (listening.episodes.isEmpty
                ? '导入音视频或播客'
                : '进入工作台 · ${listening.episodes.length} 篇'),
      badge: resumeEpisodeProgress != null
          ? (resumeEpisodeProgress.completed
                ? '已完成'
                : '${resumeEpisodeProgress.progressPercent}%')
          : null,
      onTap: () {
        if (resumeEpisode != null) {
          app.openEpisode(resumeEpisode);
        } else {
          app.openHome();
        }
      },
    );

    final readingArticle = readingSnap.resumeArticle;
    final readingCard = _QuickEntryCard(
      key: const ValueKey('overview-continue-reading'),
      icon: Icons.menu_book_outlined,
      eyebrow: readingArticle != null ? '继续阅读' : '文本阅读',
      title: readingArticle != null
          ? readingArticle.article.title
          : (readingSnap.articleCount == 0
                ? '导入外刊或粘贴文章'
                : '文章库 · ${readingSnap.articleCount} 篇'),
      badge: readingArticle?.progress != null
          ? '${(readingArticle!.progress!.percent * 100).round()}%'
          : null,
      onTap: () {
        app.openReading();
        if (readingArticle != null) {
          try {
            unawaited(
              context.read<ReadingController>().openArticle(
                readingArticle.article.id,
              ),
            );
          } on ProviderNotFoundException {
            // Standalone overview tests may mount without ReadingController.
          }
        }
      },
    );

    final draft = practiceSnap.draft;
    final practiceCard = _QuickEntryCard(
      key: const ValueKey('overview-continue-practice'),
      icon: Icons.quiz_outlined,
      eyebrow: draft != null
          ? '继续练习'
          : (practiceSnap.wrongCount > 0 ? '错题复习' : '题目练习'),
      title: draft != null
          ? (practiceSnap.draftTitle ?? draft.paperId)
          : (practiceSnap.wrongCount > 0
                ? '待巩固 ${practiceSnap.wrongCount} 道错题'
                : (practiceSnap.paperCount > 0
                      ? '考研真题 · ${practiceSnap.paperCount} 套'
                      : '考研英语真题与专项')),
      badge: draft != null
          ? '进行中'
          : (practiceSnap.wrongCount > 0 ? '${practiceSnap.wrongCount} 题' : null),
      onTap: () {
        if (draft != null) {
          app.openPractice();
          try {
            unawaited(context.read<PracticeController>().resumeAttempt(draft.id));
          } on ProviderNotFoundException {
            // Standalone overview tests may mount without PracticeController.
          }
        } else if (practiceSnap.wrongCount > 0) {
          try {
            final practice = context.read<PracticeController>();
            practice.requestTab(2);
            if (practice.activeSession != null) {
              unawaited(practice.exitActiveView());
            }
          } on ProviderNotFoundException {
            // Standalone overview tests may mount without PracticeController.
          }
          app.openPractice();
        } else {
          app.openPractice();
        }
      },
    );

    return Container(
      key: const ValueKey('overview-continue-section'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Semantics(
                header: true,
                child: Text(
                  '继续学习',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: context.palette.inkSoft,
                  ),
                ),
              ),
              const Spacer(),
              if (readingSnap.available)
                _NotebookShortcutPill(
                  count: readingSnap.savedWordCount,
                  onTap: () {
                    try {
                      final reading = context.read<ReadingController>();
                      reading.closeArticle();
                      reading.requestTab(3);
                    } on ProviderNotFoundException {
                      // Standalone overview tests may mount without ReadingController.
                    }
                    app.openReading();
                  },
                ),
            ],
          ),
          const SizedBox(height: 8),
          LayoutBuilder(
            builder: (context, constraints) {
              if (constraints.maxWidth >= 660) {
                return Row(
                  children: [
                    Expanded(child: listeningCard),
                    const SizedBox(width: 10),
                    Expanded(child: readingCard),
                    const SizedBox(width: 10),
                    Expanded(child: practiceCard),
                  ],
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  listeningCard,
                  const SizedBox(height: 8),
                  readingCard,
                  const SizedBox(height: 8),
                  practiceCard,
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _QuickEntryCard extends StatefulWidget {
  const _QuickEntryCard({
    super.key,
    required this.icon,
    required this.eyebrow,
    required this.title,
    this.badge,
    required this.onTap,
  });

  final IconData icon;
  final String eyebrow;
  final String title;
  final String? badge;
  final VoidCallback onTap;

  @override
  State<_QuickEntryCard> createState() => _QuickEntryCardState();
}

class _QuickEntryCardState extends State<_QuickEntryCard> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final disableAnimations =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    return Semantics(
      button: true,
      label: '${widget.eyebrow}，${widget.title}',
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: TactilePress(
          pressedScale: 0.985,
          child: Material(
            color: context.palette.panel,
            borderRadius: BorderRadius.circular(12),
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              splashFactory: NoSplash.splashFactory,
              hoverColor: context.palette.hover.withValues(alpha: 0.6),
              onTap: widget.onTap,
              onFocusChange: (f) {
                if (_focused != f) setState(() => _focused = f);
              },
              child: AnimatedContainer(
                duration: disableAnimations
                    ? Duration.zero
                    : const Duration(milliseconds: 120),
                padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: _focused
                        ? context.palette.focusRing
                        : _hovered
                        ? context.palette.borderStrong
                        : context.palette.cardBorder,
                    width: _focused ? 2.0 : 1.0,
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: context.palette.greenSoft,
                        borderRadius: BorderRadius.circular(9),
                      ),
                      alignment: Alignment.center,
                      child: Icon(
                        widget.icon,
                        size: 17,
                        color: context.palette.greenDeep,
                      ),
                    ),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Row(
                            children: [
                              Text(
                                widget.eyebrow,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w500,
                                  color: context.palette.muted,
                                ),
                              ),
                              if (widget.badge != null) ...[
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 1,
                                  ),
                                  decoration: BoxDecoration(
                                    color: context.palette.greenSoft,
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Text(
                                    widget.badge!,
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w600,
                                      color: context.palette.greenDeep,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            widget.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: context.palette.ink,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      Icons.chevron_right,
                      size: 16,
                      color: _hovered ? context.palette.inkSoft : context.palette.muted,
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

class _NotebookShortcutPill extends StatelessWidget {
  const _NotebookShortcutPill({required this.count, required this.onTap});

  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: '打开积累本，共 $count 条记录',
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(AppRadii.pill),
        child: InkWell(
          key: const ValueKey('overview-open-notebook'),
          borderRadius: BorderRadius.circular(AppRadii.pill),
          splashFactory: NoSplash.splashFactory,
          hoverColor: context.palette.hover,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.bookmarks_outlined,
                  size: 13.5,
                  color: context.palette.greenDeep,
                ),
                const SizedBox(width: 5),
                Text(
                  count > 0 ? '积累本 · $count 词' : '积累本',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: context.palette.greenDeep,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(width: 2),
                Icon(
                  Icons.chevron_right,
                  size: 14,
                  color: context.palette.greenDeep,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DailyQuoteCard extends StatefulWidget {
  const _DailyQuoteCard();

  @override
  State<_DailyQuoteCard> createState() => _DailyQuoteCardState();
}

class _DailyQuoteCardState extends State<_DailyQuoteCard>
    with WidgetsBindingObserver {
  late DateTime _day;
  late DailyQuote _quote;
  int _shuffleOffset = 0;
  Timer? _midnightTimer;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _day = _dateOnly(now);
    _quote = DailyQuoteService.forDate(now);
    WidgetsBinding.instance.addObserver(this);
    _scheduleMidnightRefresh();
  }

  DateTime _dateOnly(DateTime value) =>
      DateTime(value.year, value.month, value.day);

  void _refreshForToday() {
    final now = DateTime.now();
    final today = _dateOnly(now);
    if (today == _day) return;
    setState(() {
      _day = today;
      _shuffleOffset = 0;
      _quote = DailyQuoteService.forDate(now);
    });
  }

  void _shuffleQuote() {
    final baseIndex = kDailyQuotes.indexOf(DailyQuoteService.forDate(_day));
    final start = baseIndex >= 0 ? baseIndex : 0;
    setState(() {
      _shuffleOffset = (_shuffleOffset + 1) % kDailyQuotes.length;
      _quote = kDailyQuotes[(start + _shuffleOffset) % kDailyQuotes.length];
    });
  }

  void _scheduleMidnightRefresh() {
    _midnightTimer?.cancel();
    final now = DateTime.now();
    final nextMidnight = DateTime(now.year, now.month, now.day + 1);
    var delay = nextMidnight.difference(now);
    if (delay <= Duration.zero) {
      delay = const Duration(minutes: 1);
    }
    _midnightTimer = Timer(delay + const Duration(seconds: 1), () {
      if (!mounted) return;
      _refreshForToday();
      _scheduleMidnightRefresh();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    _refreshForToday();
    _scheduleMidnightRefresh();
  }

  @override
  void dispose() {
    _midnightTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final episodeCount = context.select<AppState, int>(
      (app) => app.episodes.length,
    );
    final checkInRecords = context.select<
      AppState,
      Map<DateTime, Set<CheckInSource>>
    >((app) => app.checkInRecords);
    final checkedDays = checkInRecords.keys.toSet();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    return HeroBanner(
      quote: _quote,
      episodeCount: episodeCount,
      streak: checkInStreak(checkedDays, now),
      checkedToday: checkedDays.contains(today),
      showCheckInAction: false,
      onShuffleQuote: _shuffleQuote,
      todaySources: checkInRecords[today] ?? const <CheckInSource>{},
      onCheckIn: () => context.read<AppState>().checkInToday(),
    );
  }
}
