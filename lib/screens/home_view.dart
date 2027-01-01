import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../generation_launcher.dart';
import '../generation_models.dart';
import '../podcast/podcast_controller.dart';
import '../podcast/podcast_models.dart';
import '../podcast/presentation/podcast_discover_view.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../widgets/lazy_page_stack.dart';
import '../utils.dart';
import '../widgets/composer.dart';
import '../widgets/task_history_dialog.dart';
import '../widgets/task_panel.dart';
import '../widgets/ui_primitives.dart';

class HomeView extends StatefulWidget {
  const HomeView({super.key});

  @override
  State<HomeView> createState() => _HomeViewState();
}

class _HomeViewState extends State<HomeView> {
  int _tab = 1;
  AppState? _app;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final app = Provider.of<AppState>(context, listen: false);
    if (!identical(_app, app)) {
      _app?.removeListener(_consumePendingHomeTab);
      _app = app;
      app.addListener(_consumePendingHomeTab);
      _consumePendingHomeTab(fromDependencies: true);
    }
  }

  @override
  void dispose() {
    _app?.removeListener(_consumePendingHomeTab);
    super.dispose();
  }

  void _consumePendingHomeTab({bool fromDependencies = false}) {
    final app = _app;
    if (app == null || !mounted) return;
    final next = app.takePendingHomeTabIndex();
    if (next == null || _tab == next) return;
    if (fromDependencies) {
      _tab = next;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _maybePodcastController(context)?.stopPreview();
      });
    } else {
      _maybePodcastController(context)?.stopPreview();
      setState(() => _tab = next);
    }
  }

  PodcastController? _maybePodcastController(BuildContext context) {
    try {
      return Provider.of<PodcastController>(context, listen: false);
    } catch (_) {
      return null;
    }
  }

  void _selectTab(int next) {
    if (_tab == next) return;
    _maybePodcastController(context)?.stopPreview();
    setState(() => _tab = next);
  }

  void _generatePodcastEpisode(PodcastEpisode episode) {
    final podcast = _maybePodcastController(context);
    podcast?.stopPreview();
    launchGeneration(
      context,
      request: GenerationRequest(
        url: episode.audioUrl,
        directAudio: true,
        title: episode.title,
        series: episode.showTitle.isNotEmpty ? episode.showTitle : '播客',
        feedUrl: episode.feedUrl,
        guid: episode.guid,
        durationSeconds: episode.durationSeconds,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hasPodcast = _maybePodcastController(context) != null;
    final effectiveTab = hasPodcast ? _tab : 1;
    final phase = context.select<AppState, TaskPhase>((app) => app.phase);

    return Column(
      children: [
        _ListeningHeader(
          tab: effectiveTab,
          showTabs: hasPodcast,
          onTabChanged: _selectTab,
        ),
        Expanded(
          child: LazyPageStack(
            index: effectiveTab,
            children: [
              if (hasPodcast)
                Stack(
                  children: [
                    Positioned.fill(
                      child: ExcludeSemantics(
                        excluding: phase != TaskPhase.idle,
                        child: FocusScope(
                          canRequestFocus: phase == TaskPhase.idle,
                          child: PodcastDiscoverView(
                            onGenerateEpisode: _generatePodcastEpisode,
                          ),
                        ),
                      ),
                    ),
                    if (phase != TaskPhase.idle && effectiveTab == 0)
                      Positioned.fill(
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () {},
                          child: ColoredBox(
                            color: context.palette.panel,
                            child: Center(
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  32,
                                  16,
                                  32,
                                  24,
                                ),
                                child: ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    maxWidth: 820,
                                  ),
                                  child: const TaskPanel(),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                )
              else
                const SizedBox.shrink(),
              _ImportTabBody(suppressTaskOverlay: effectiveTab != 1),
            ],
          ),
        ),
      ],
    );
  }
}

class _ListeningHeader extends StatelessWidget {
  const _ListeningHeader({
    required this.tab,
    required this.showTabs,
    required this.onTabChanged,
  });

  final int tab;
  final bool showTabs;
  final ValueChanged<int> onTabChanged;

  @override
  Widget build(BuildContext context) {
    final app = context.read<AppState>();
    final libraryLoading = context.select<AppState, bool>(
      (state) => state.libraryLoading,
    );
    return Container(
      height: 56,
      padding: const EdgeInsets.fromLTRB(24, 8, 12, 8),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: context.palette.cardBorder)),
      ),
      child: Row(
        children: [
          if (showTabs)
            SlidingSegmentedControl<int>(
              value: tab,
              options: const [
                SegmentedOption<int>(
                  key: ValueKey('home-tab-import'),
                  value: 1,
                  label: '链接 / 本地导入',
                ),
                SegmentedOption<int>(
                  key: ValueKey('home-tab-discover'),
                  value: 0,
                  label: '发现音频',
                ),
              ],
              onChanged: onTabChanged,
            ),
          const Spacer(),
          Flexible(
            child: Semantics(
              header: true,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: context.palette.panelTint,
                  borderRadius: BorderRadius.circular(AppRadii.pill),
                  border: Border.all(color: context.palette.border),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      tab == 0 ? Icons.podcasts : Icons.graphic_eq,
                      size: 14,
                      color: context.palette.inkSoft,
                    ),
                    const SizedBox(width: 7),
                    Flexible(
                      child: Text(
                        tab == 0 ? '听力精听 · 音频发现' : '听力精听 · 本地生成',
                        maxLines: 1,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w500,
                          color: context.palette.inkSoft,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 7),
                    ExcludeSemantics(
                      child: Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          color: context.palette.green,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AppIconButton(
                icon: Icons.history,
                size: AppControlSizes.iconButton,
                iconSize: 17,
                tooltip: '生成任务历史',
                onPressed: () => showTaskHistoryDialog(context),
              ),
              const SizedBox(width: 2),
              AppIconButton(
                icon: Icons.folder_open,
                size: AppControlSizes.iconButton,
                iconSize: 17,
                tooltip: '打开输出目录',
                onPressed: () => openInExplorer(app.config.outputDir),
              ),
              const SizedBox(width: 2),
              AppIconButton(
                icon: Icons.refresh,
                size: AppControlSizes.iconButton,
                iconSize: 17,
                tooltip: '刷新最近任务',
                loading: libraryLoading,
                onPressed: libraryLoading ? null : app.refreshLibrary,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ImportTabBody extends StatelessWidget {
  const _ImportTabBody({this.suppressTaskOverlay = false});

  final bool suppressTaskOverlay;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        const verticalPadding = 16.0 + 24.0;
        final minHeight = (constraints.maxHeight - verticalPadding)
            .clamp(0.0, constraints.maxHeight)
            .toDouble();
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(32, 16, 32, 24),
          child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: 820, minHeight: minHeight),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      '生成新的精听材料',
                      style: TextStyle(
                        fontSize: 24,
                        height: 1.3,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.4,
                        color: context.palette.ink,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '支持粘贴播客 RSS、B 站、YouTube、抖音及主流新闻视频链接（多集会在生成前自动询问分集），也可直接拖入本地音视频或点左下角「+」导入。',
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.7,
                      color: context.palette.inkSoft,
                    ),
                  ),
                  const SizedBox(height: 22),
                  const _FlowGuide(),
                  const SizedBox(height: 18),
                  Center(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.keyboard_arrow_down,
                          size: 14,
                          color: context.palette.muted,
                        ),
                        SizedBox(width: 4),
                        Text(
                          '在下方粘贴链接或选择本地文件，然后点「开始生成」',
                          style: TextStyle(
                            fontSize: 12,
                            color: context.palette.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  ComposerArea(suppressTaskOverlay: suppressTaskOverlay),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _FlowGuide extends StatelessWidget {
  const _FlowGuide();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
      decoration: BoxDecoration(
        color: context.palette.panelTint,
        borderRadius: BorderRadius.circular(AppRadii.dialog),
        border: Border.all(color: context.palette.cardBorder),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          const step1 = _FlowStep(
            number: '01',
            icon: Icons.link,
            title: '导入来源',
            caption: '播客 RSS、视频链接或本地音视频',
          );
          const step2 = _FlowStep(
            number: '02',
            icon: Icons.graphic_eq,
            title: '本机生成',
            caption: '音频与逐句字幕在本机完成',
          );
          const step3 = _FlowStep(
            number: '03',
            icon: Icons.headphones_outlined,
            title: '开始精听',
            caption: '生成后自动加入最近精听',
          );

          if (constraints.maxWidth < 640) {
            return const Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                step1,
                SizedBox(height: AppSpacing.md),
                step2,
                SizedBox(height: AppSpacing.md),
                step3,
              ],
            );
          }

          return const Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: step1),
              _FlowArrow(),
              Expanded(child: step2),
              _FlowArrow(),
              Expanded(child: step3),
            ],
          );
        },
      ),
    );
  }
}

class _FlowStep extends StatelessWidget {
  const _FlowStep({
    required this.number,
    required this.icon,
    required this.title,
    required this.caption,
  });

  final String number;
  final IconData icon;
  final String title;
  final String caption;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: context.palette.panel,
                borderRadius: BorderRadius.circular(9),
                border: Border.all(color: context.palette.cardBorder),
              ),
              alignment: Alignment.center,
              child: Icon(icon, size: 15, color: context.palette.greenDeep),
            ),
            const SizedBox(width: 8),
            Text(
              number,
              style: TextStyle(
                fontSize: 11.5,
                letterSpacing: 0.6,
                color: context.palette.muted,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          title,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: context.palette.ink,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          caption,
          style: TextStyle(
            fontSize: 12,
            height: 1.55,
            color: context.palette.muted,
          ),
        ),
      ],
    );
  }
}

class _FlowArrow extends StatelessWidget {
  const _FlowArrow();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(10, 8, 10, 0),
      child: Icon(Icons.arrow_forward, size: 13, color: context.palette.muted),
    );
  }
}
