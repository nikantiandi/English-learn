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

class HomeView extends StatefulWidget {
  const HomeView({super.key});

  @override
  State<HomeView> createState() => _HomeViewState();
}

class _HomeViewState extends State<HomeView> {
  int _tab = 1;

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
                            color: AppColors.bg,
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
    return Container(
      height: 56,
      padding: const EdgeInsets.fromLTRB(24, 8, 12, 8),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.cardBorder)),
      ),
      child: Row(
        children: [
          if (showTabs)
            Container(
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                color: AppColors.panelTint,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppColors.border),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _TabChip(
                    key: const ValueKey('home-tab-import'),
                    label: '链接 / 本地导入',
                    selected: tab == 1,
                    onTap: () => onTabChanged(1),
                  ),
                  const SizedBox(width: 2),
                  _TabChip(
                    key: const ValueKey('home-tab-discover'),
                    label: '发现音频',
                    selected: tab == 0,
                    onTap: () => onTabChanged(0),
                  ),
                ],
              ),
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
                  color: AppColors.panelTint,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: AppColors.border),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      tab == 0 ? Icons.podcasts : Icons.graphic_eq,
                      size: 14,
                      color: AppColors.inkSoft,
                    ),
                    const SizedBox(width: 7),
                    Flexible(
                      child: Text(
                        tab == 0 ? '听力精听 · 音频发现' : '听力精听 · 本地生成',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: AppColors.inkSoft,
                        ),
                      ),
                    ),
                    const SizedBox(width: 7),
                    ExcludeSemantics(
                      child: Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          color: AppColors.green,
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
              _HeaderIconButton(
                icon: Icons.history,
                tooltip: '生成任务历史',
                onTap: () => showTaskHistoryDialog(context),
              ),
              const SizedBox(width: 2),
              _HeaderIconButton(
                icon: Icons.folder_open,
                tooltip: '打开输出目录',
                onTap: () => openInExplorer(app.config.outputDir),
              ),
              const SizedBox(width: 2),
              _HeaderIconButton(
                icon: Icons.refresh,
                tooltip: '刷新最近任务',
                onTap: app.refreshLibrary,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TabChip extends StatelessWidget {
  const _TabChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: Material(
        color: selected ? AppColors.panel : Colors.transparent,
        borderRadius: BorderRadius.circular(7),
        elevation: selected ? 0.5 : 0,
        shadowColor: const Color(0x18000000),
        child: InkWell(
          borderRadius: BorderRadius.circular(7),
          hoverColor: AppColors.hover,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                color: selected ? AppColors.ink : AppColors.inkSoft,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _HeaderIconButton extends StatelessWidget {
  const _HeaderIconButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: IconButton(
        onPressed: onTap,
        icon: Icon(icon, size: 17, color: AppColors.inkSoft),
        constraints: const BoxConstraints.tightFor(width: 34, height: 34),
        padding: EdgeInsets.zero,
        style: IconButton.styleFrom(
          hoverColor: AppColors.hover,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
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
                        color: AppColors.ink,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '支持粘贴播客 RSS、B 站、YouTube、抖音及主流新闻视频链接（多集会在生成前自动询问分集），或点左下角「+」导入本地音视频。',
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.7,
                      color: AppColors.inkSoft,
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
                          color: AppColors.muted,
                        ),
                        SizedBox(width: 4),
                        Text(
                          '在下方粘贴链接或选择本地文件，然后点「开始生成」',
                          style: TextStyle(
                            fontSize: 11,
                            color: AppColors.muted,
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
        color: AppColors.panelTint,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.cardBorder),
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: _FlowStep(
              number: '01',
              icon: Icons.link,
              title: '导入来源',
              caption: '播客 RSS、视频链接或本地音视频',
            ),
          ),
          _FlowArrow(),
          Expanded(
            child: _FlowStep(
              number: '02',
              icon: Icons.graphic_eq,
              title: '本机生成',
              caption: '音频与逐句字幕在本机完成',
            ),
          ),
          _FlowArrow(),
          Expanded(
            child: _FlowStep(
              number: '03',
              icon: Icons.headphones_outlined,
              title: '开始精听',
              caption: '生成后自动加入最近精听',
            ),
          ),
        ],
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
                color: AppColors.panel,
                borderRadius: BorderRadius.circular(9),
                border: Border.all(color: AppColors.cardBorder),
              ),
              alignment: Alignment.center,
              child: Icon(icon, size: 15, color: AppColors.greenDeep),
            ),
            const SizedBox(width: 8),
            Text(
              number,
              style: TextStyle(
                fontSize: 10,
                letterSpacing: 0.6,
                color: AppColors.muted,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          title,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: AppColors.ink,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          caption,
          style: TextStyle(
            fontSize: 10.5,
            height: 1.55,
            color: AppColors.muted,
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
      child: Icon(Icons.arrow_forward, size: 13, color: AppColors.muted),
    );
  }
}
