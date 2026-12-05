import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';

import '../models.dart';
import '../practice/application/practice_controller.dart';
import '../practice/domain/models.dart'
    show ExamType, PracticeSettings, TimerMode;
import '../state/app_state.dart';
import '../theme.dart';
import '../utils.dart';
import '../widgets/dialogs.dart';
import '../widgets/model_manager.dart';
import '../widgets/settings_card.dart';
import '../widgets/top_strip.dart';

const _captionStyle = TextStyle(
  fontSize: 11,
  height: 1.6,
  color: AppColors.muted,
);

enum _SettingsSection {
  base(Icons.tune, '基础设置', '查看本机生成环境与全局快捷键。'),
  listening(Icons.headphones_outlined, '听力精听', '调整打开一集精听时的初始状态与播放行为。'),
  practice(Icons.quiz_outlined, '题目练习', '考研真题原件目录、默认科目、计时方式与 AI 缓存管理。');

  const _SettingsSection(this.icon, this.label, this.description);

  final IconData icon;
  final String label;
  final String description;
}

class SettingsView extends StatefulWidget {
  const SettingsView({
    super.key,
    this.onPickCookieFile,
    this.onPickCookieFiles,
  });

  final Future<XFile?> Function()? onPickCookieFile;
  final Future<List<XFile>> Function()? onPickCookieFiles;

  @override
  State<SettingsView> createState() => _SettingsViewState();
}

class _SettingsViewState extends State<SettingsView> {
  _SettingsSection _section = _SettingsSection.base;
  String? _checkedPdfDir;
  bool _checkedPdfDirExists = false;

  bool _pdfDirExists(String path) {
    if (_checkedPdfDir == path) return _checkedPdfDirExists;
    _checkedPdfDir = path;
    _checkedPdfDirExists = Directory(path).existsSync();
    return _checkedPdfDirExists;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final app = context.read<AppState>();
      if (!app.consumePendingAiProviderEditor()) return;
      showAiProviderEditor(context);
    });
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    return Column(
      children: [
        const TopStrip(
          icon: Icons.settings_outlined,
          label: '设置 · 本机',
          showActions: false,
        ),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final compact = constraints.maxWidth < 880;
              final horizontal = compact ? 20.0 : 30.0;
              return Padding(
                padding: EdgeInsets.fromLTRB(horizontal, 4, horizontal, 20),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      width: compact ? 180 : 208,
                      child: _SettingsNav(
                        section: _section,
                        onSelect: (section) {
                          setState(() => _section = section);
                        },
                      ),
                    ),
                    SizedBox(width: compact ? 18 : 28),
                    Container(width: 1, color: AppColors.cardBorder),
                    SizedBox(width: compact ? 18 : 28),
                    Expanded(
                      child: SingleChildScrollView(
                        padding: EdgeInsets.only(
                          right: compact ? 2 : 8,
                          bottom: 24,
                        ),
                        child: Align(
                          alignment: Alignment.topLeft,
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 880),
                            child: _sectionContent(app),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _sectionContent(AppState app) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          _section.label,
          style: const TextStyle(
            fontSize: 19,
            fontWeight: FontWeight.w600,
            color: AppColors.ink,
          ),
        ),
        const SizedBox(height: 5),
        Text(
          _section.description,
          style: const TextStyle(
            fontSize: 12.5,
            height: 1.6,
            color: AppColors.muted,
          ),
        ),
        const SizedBox(height: 18),
        switch (_section) {
          _SettingsSection.base => _baseBody(app),
          _SettingsSection.listening => _listeningBody(app),
          _SettingsSection.practice => _practiceBody(),
        },
      ],
    );
  }

  Widget _baseBody(AppState app) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingsCard(
          icon: Icons.memory,
          title: 'AI 模型',
          description: '选择本机转写模型和翻译服务；设置写入 config.json，下次生成生效。',
          child: _AiModelControls(app: app),
        ),
        const SizedBox(height: 12),
        SettingsCard(
          icon: Icons.public,
          title: '下载与网络',
          description:
              '配置代理与浏览器 Cookie，用于 YouTube、抖音及海外新闻站点下载；设置写入 config.json。',
          child: _NetworkDownloadControls(
            app: app,
            onPickCookieFile: widget.onPickCookieFile,
            onPickCookieFiles: widget.onPickCookieFiles,
          ),
        ),
        const SizedBox(height: 12),
        SettingsCard(
          icon: Icons.graphic_eq,
          title: '生成环境',
          description: '以下路径与环境信息读取自 BiliSub 的本机配置。',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SettingsInfoRow('BiliSub 目录', app.config.bilisubRoot),
              SettingsInfoRow(
                'Python 环境',
                app.config.hasPython ? '已找到 · .venv' : '未找到',
                danger: !app.config.hasPython,
              ),
              SettingsInfoRow('输出目录', app.config.outputDir),
              const SizedBox(height: 2),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  SoftActionButton(
                    icon: Icons.folder_open,
                    label: '打开输出目录',
                    onTap: () => openInExplorer(app.config.outputDir),
                  ),
                  SoftActionButton(
                    icon: Icons.terminal,
                    label: '打开 BiliSub 目录',
                    onTap: () => openInExplorer(app.config.bilisubRoot),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              const Text(
                '模型与密钥都会写入本机 config.json；API Key 不会在界面回显。'
                '跳过翻译、手机版等选项在输入框上方按任务选择。',
                style: _captionStyle,
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        SettingsCard(
          icon: Icons.keyboard_outlined,
          title: '快捷键',
          description: '在精听页内生效的键盘操作。',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Wrap(
                spacing: 18,
                runSpacing: 12,
                children: [
                  _Shortcut(keys: ['空格'], label: '播放 / 暂停（逐句模式接下一句）'),
                  _Shortcut(keys: ['↑', '↓'], label: '上一句 / 下一句'),
                  _Shortcut(keys: ['←', '→'], label: '快退 / 快进 5 秒'),
                  _Shortcut(keys: ['R'], label: '重听本句'),
                  _Shortcut(keys: ['L'], label: '单句循环'),
                  _Shortcut(keys: ['V'], label: '盲听逐级看原文 / 译文'),
                  _Shortcut(keys: ['S'], label: '收藏难句'),
                  _Shortcut(keys: ['[', ']'], label: '减速 / 加速'),
                  _Shortcut(keys: ['1', '2', '3'], label: '英文 / 中英 / 盲听'),
                  _Shortcut(keys: ['Esc'], label: '返回首页'),
                ],
              ),
              const SizedBox(height: 14),
              SoftActionButton(
                icon: Icons.menu_book_outlined,
                label: '打开使用说明',
                onTap: () => showHelpDialog(context),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        const SettingsCard(
          icon: Icons.info_outline,
          title: '关于',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SettingsInfoRow('应用', 'English-learn 1.0.0'),
              SettingsInfoRow('精听管线', 'BiliSub · Whisper · OpenAI 兼容'),
              SettingsInfoRow('数据', '本地优先 · 无账号'),
              SizedBox(height: 4),
              Text('音频下载与转写在本机完成；字幕翻译会调用所选翻译服务。', style: _captionStyle),
            ],
          ),
        ),
      ],
    );
  }

  Widget _listeningBody(AppState app) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingsCard(
          icon: Icons.tune,
          title: '学习偏好',
          description: '打开一集精听时使用的初始状态。',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _FieldLabel('默认模式'),
              const SizedBox(height: 8),
              _ModeSelector(
                selected: app.preferences.mode,
                onSelected: (mode) {
                  app.setDefaultStudyMode(mode);
                },
              ),
              const SizedBox(height: 8),
              const Text('英文只看英文字幕；中英对照；盲听先隐藏文本。', style: _captionStyle),
              const SizedBox(height: 18),
              const _FieldLabel('默认速度'),
              const SizedBox(height: 8),
              Wrap(
                spacing: 7,
                runSpacing: 7,
                children: [
                  for (final speed in studySpeeds)
                    _SpeedChip(
                      speed: speed,
                      selected: app.preferences.speed == speed,
                      onTap: () {
                        app.setDefaultSpeed(speed);
                      },
                    ),
                ],
              ),
              const SizedBox(height: 8),
              const Text('在精听页里仍可临时调整，这里只决定每次打开时的初始值。', style: _captionStyle),
              const SizedBox(height: 14),
              _ToggleRow(
                label: '默认开启逐句停顿',
                hint: '每播完一句自动暂停，按空格进入下一句（适合精听复述）',
                value: app.preferences.sentenceBySentence,
                onChanged: app.setDefaultSentenceBySentence,
              ),
              _ToggleRow(
                label: '默认开启自动跟随',
                hint: '播放或切换句子时，列表自动平滑滚动到当前句',
                value: app.preferences.autoFollow,
                onChanged: app.setDefaultAutoFollow,
              ),
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: app.resetPreferences,
                  icon: const Icon(Icons.restart_alt, size: 14),
                  label: const Text('恢复默认偏好'),
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.inkSoft,
                    minimumSize: Size.zero,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 6,
                    ),
                    textStyle: const TextStyle(fontSize: 11.5),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        SettingsCard(
          icon: Icons.play_circle_outline,
          title: '播放行为',
          description: '内嵌播放器的常用操作，在精听页内随时可用。',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SettingsInfoRow('单击句子', '只播放这一句，播完自动暂停'),
              const SettingsInfoRow('单句循环', '反复播放当前句，再次点击、切句或拖动进度条关闭'),
              const SettingsInfoRow('断点续听', '自动记住上次位置、已听比例与难句收藏（★）'),
              const SettingsInfoRow('盲听分层', '点「英」先看英文原文，再点「中」对照中文'),
              const SettingsInfoRow(
                '键盘操作',
                '空格 播/停 · ↑↓ 切句 · R 重播 · L 循环 · V 显隐 · S 收藏 · [ ] 倍速',
              ),
              const SizedBox(height: 4),
              const Text('字幕模式与速度的初始值在上方「学习偏好」中设置。', style: _captionStyle),
            ],
          ),
        ),
      ],
    );
  }

  Widget _practiceBody() {
    return Selector<PracticeController, PracticeSettings>(
      selector: (_, c) => c.settings,
      builder: (builderContext, settings, _) {
        final practice = builderContext.read<PracticeController>();
        Future<void> update(PracticeSettings next) =>
            practice.updateSettings(next);
        final dirExists = _pdfDirExists(settings.sourcePdfDir);

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SettingsCard(
              icon: Icons.folder_copy_outlined,
              title: '真题原件目录',
              description: '复盘时点击「原卷 PDF」「逐年解析 PDF」将从该目录读取对应文件。',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SettingsInfoRow('当前目录', settings.sourcePdfDir),
                  SettingsInfoRow(
                    '目录状态',
                    dirExists ? '已找到目录' : '目录不存在',
                    danger: !dirExists,
                  ),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      SoftActionButton(
                        icon: Icons.drive_folder_upload_outlined,
                        label: '重新选择目录',
                        onTap: () async {
                          final picked = await getDirectoryPath(
                            initialDirectory: dirExists
                                ? settings.sourcePdfDir
                                : null,
                          );
                          if (picked == null || picked.trim().isEmpty) return;
                          await update(
                            settings.copyWith(sourcePdfDir: picked.trim()),
                          );
                        },
                      ),
                      SoftActionButton(
                        icon: Icons.folder_open,
                        label: '打开真题目录',
                        onTap: () => openInExplorer(settings.sourcePdfDir),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            SettingsCard(
              icon: Icons.quiz_outlined,
              title: '刷题默认偏好',
              description: '套卷模考、专项练习与复盘的默认行为。',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const _FieldLabel('默认科目'),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 7,
                    runSpacing: 7,
                    children: [
                      for (final exam in ExamType.values)
                        _ChoiceChip(
                          label: exam.displayName,
                          selected: settings.defaultExamType == exam,
                          onTap: () =>
                              update(settings.copyWith(defaultExamType: exam)),
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  const _FieldLabel('套卷默认计时方式'),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 7,
                    runSpacing: 7,
                    children: [
                      for (final tm in TimerMode.values)
                        _ChoiceChip(
                          label: tm == TimerMode.countdown
                              ? '倒计时 (180分钟)'
                              : tm.displayName,
                          selected: settings.defaultTimerMode == tm,
                          onTap: () =>
                              update(settings.copyWith(defaultTimerMode: tm)),
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  const _FieldLabel('文章默认字号'),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 7,
                    runSpacing: 7,
                    children: [
                      for (final entry in const [
                        (size: 14.0, label: '小 (14)'),
                        (size: 15.5, label: '中 (15.5)'),
                        (size: 17.0, label: '大 (17)'),
                      ])
                        _ChoiceChip(
                          label: entry.label,
                          selected:
                              (settings.readingFontSize - entry.size).abs() <
                              0.3,
                          onTap: () => update(
                            settings.copyWith(readingFontSize: entry.size),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  _ToggleRow(
                    label: '专项练习默认开启点词查词',
                    hint: '套卷模考始终默认关闭查词；专项练习可按需默认开启',
                    value: settings.lookupInUnitMode,
                    onChanged: (v) =>
                        update(settings.copyWith(lookupInUnitMode: v)),
                  ),
                  _ToggleRow(
                    label: '交卷复盘默认开启点词查词',
                    hint: '复盘时点击文章英文单词可直接查释义并加入单词本',
                    value: settings.lookupInReviewMode,
                    onChanged: (v) =>
                        update(settings.copyWith(lookupInReviewMode: v)),
                  ),
                  const SizedBox(height: 10),
                  SoftActionButton(
                    icon: Icons.cleaning_services_outlined,
                    label: '清空本地 AI 解析缓存',
                    onTap: () async {
                      await practice.clearAiCache();
                      if (!mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('已清空本地 AI 讲题与批改缓存。'),
                          behavior: SnackBarBehavior.floating,
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _AiModelControls extends StatelessWidget {
  const _AiModelControls({required this.app});

  final AppState app;

  @override
  Widget build(BuildContext context) {
    final models = app.aiModels;
    final whisper = models?.whisperModel ?? app.config.whisperModel;
    final whisperOptions = <WhisperModelOption>[
      ...whisperModelOptions,
      if (!whisperModelOptions.any((option) => option.id == whisper))
        WhisperModelOption(whisper, '当前配置中的自定义模型'),
    ];
    final whisperDescription = whisperOptions
        .firstWhere(
          (option) => option.id == whisper,
          orElse: () => whisperOptions.first,
        )
        .description;
    final providers = models?.providers ?? const <AiProvider>[];
    final active = models?.activeProvider;

    Future<void> selectWhisper(String value) async {
      final error = await app.setWhisperModel(value);
      if (!context.mounted || error == null) return;
      _showModelError(context, '切换转写模型失败', error);
    }

    Future<void> selectProvider(String id) async {
      final error = await app.setActiveAiProvider(id);
      if (!context.mounted || error == null) return;
      _showModelError(context, '切换翻译服务失败', error);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (app.aiModelsLoading && models == null)
          const Padding(
            padding: EdgeInsets.only(bottom: 12),
            child: Row(
              children: [
                SizedBox(
                  width: 12,
                  height: 12,
                  child: CircularProgressIndicator(strokeWidth: 1.5),
                ),
                SizedBox(width: 8),
                Text('正在读取模型配置…', style: _captionStyle),
              ],
            ),
          ),
        if (app.aiModelsError != null) _errorBanner(context),
        const _FieldLabel('转写模型'),
        const SizedBox(height: 8),
        _SettingDropdown<String>(
          key: const ValueKey('whisper-model-select'),
          value: whisper,
          display: whisper,
          enabled: !app.aiModelsLoading,
          items: [
            for (final option in whisperOptions)
              _SettingOption(
                value: option.id,
                label: option.id,
                description: option.description,
              ),
          ],
          onSelected: selectWhisper,
        ),
        const SizedBox(height: 6),
        Text(whisperDescription, style: _captionStyle),
        const SizedBox(height: 18),
        Row(
          children: [
            const _FieldLabel('翻译服务'),
            const Spacer(),
            TextButton.icon(
              onPressed: () => showAiProviderManager(context),
              icon: const Icon(Icons.tune, size: 14),
              label: const Text('管理服务'),
              style: TextButton.styleFrom(
                foregroundColor: AppColors.greenDeep,
                minimumSize: Size.zero,
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                textStyle: const TextStyle(fontSize: 11.5),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        if (providers.isEmpty)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: AppColors.logBg,
              borderRadius: BorderRadius.circular(9),
              border: Border.all(color: AppColors.border),
            ),
            child: const Text(
              '还没有翻译服务。点击「管理服务」添加一个 OpenAI 兼容接口，'
              '或者在生成时开启「跳过翻译」只出英文。',
              style: _captionStyle,
            ),
          )
        else ...[
          _SettingDropdown<String>(
            key: const ValueKey('provider-select'),
            value: active?.id ?? '',
            display: active?.name ?? '选择翻译服务',
            enabled: !app.aiModelsLoading,
            items: [
              for (final provider in providers)
                _SettingOption(
                  value: provider.id,
                  label: provider.name,
                  description: '${provider.model} · ${provider.baseUrl}',
                ),
            ],
            onSelected: selectProvider,
          ),
          if (active != null) ...[
            const SizedBox(height: 6),
            Text(
              '${active.model} · ${active.baseUrl}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: _captionStyle,
            ),
            const SizedBox(height: 3),
            Text(
              active.hasKey
                  ? '密钥已配置（保存在 config.json，不会显示）。'
                  : active.isLocal
                  ? '本地服务可留空密钥。'
                  : '未配置密钥，翻译调用会失败。',
              style: _captionStyle.copyWith(
                color: active.hasKey || active.isLocal
                    ? AppColors.muted
                    : AppColors.danger,
              ),
            ),
          ],
        ],
      ],
    );
  }

  Widget _errorBanner(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
      decoration: BoxDecoration(
        color: AppColors.dangerSoft,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: const Color(0xFFF0D3CD)),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline, size: 14, color: AppColors.danger),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '读取模型配置失败：${ellipsize(app.aiModelsError ?? '', 100)}',
              style: const TextStyle(
                fontSize: 11,
                height: 1.5,
                color: AppColors.danger,
              ),
            ),
          ),
          TextButton(
            onPressed: app.reloadAiModels,
            style: TextButton.styleFrom(
              foregroundColor: AppColors.danger,
              minimumSize: Size.zero,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              textStyle: const TextStyle(fontSize: 11),
            ),
            child: const Text('重试'),
          ),
        ],
      ),
    );
  }
}

void _showModelError(BuildContext context, String title, String error) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text('$title：${ellipsize(error, 120)}'),
        duration: const Duration(seconds: 4),
        behavior: SnackBarBehavior.floating,
      ),
    );
}

class _SettingOption<T> {
  const _SettingOption({
    required this.value,
    required this.label,
    required this.description,
  });

  final T value;
  final String label;
  final String description;
}

class _SettingDropdown<T> extends StatelessWidget {
  const _SettingDropdown({
    super.key,
    required this.value,
    required this.display,
    required this.items,
    required this.onSelected,
    this.enabled = true,
  });

  final T value;
  final String display;
  final List<_SettingOption<T>> items;
  final ValueChanged<T> onSelected;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<T>(
      enabled: enabled && items.isNotEmpty,
      tooltip: '',
      position: PopupMenuPosition.under,
      offset: const Offset(0, 4),
      color: Colors.white,
      surfaceTintColor: Colors.transparent,
      elevation: 8,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: const BorderSide(color: AppColors.border),
      ),
      constraints: const BoxConstraints(minWidth: 280, maxWidth: 520),
      onSelected: onSelected,
      itemBuilder: (context) {
        return [
          for (final item in items)
            PopupMenuItem<T>(
              value: item.value,
              height: 52,
              child: Row(
                children: [
                  SizedBox(
                    width: 18,
                    child: item.value == value
                        ? const Icon(
                            Icons.check,
                            size: 14,
                            color: AppColors.greenDeep,
                          )
                        : null,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: item.value == value
                                ? AppColors.ink
                                : AppColors.inkSoft,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          item.description,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 10.5,
                            color: AppColors.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ];
      },
      child: Container(
        height: 38,
        padding: const EdgeInsets.symmetric(horizontal: 11),
        decoration: BoxDecoration(
          color: enabled ? Colors.white : AppColors.logBg,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: const Color(0xFFE7E5D1)),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                display,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  color: enabled ? AppColors.inkSoft : AppColors.muted,
                ),
              ),
            ),
            const Icon(Icons.expand_more, size: 14, color: AppColors.muted),
          ],
        ),
      ),
    );
  }
}

class _SettingsNav extends StatelessWidget {
  const _SettingsNav({required this.section, required this.onSelect});

  final _SettingsSection section;
  final ValueChanged<_SettingsSection> onSelect;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(8, 4, 8, 0),
          child: Text(
            '设置',
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w600,
              color: AppColors.ink,
            ),
          ),
        ),
        const SizedBox(height: 6),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 8),
          child: Text(
            '按模块调整学习与生成设置。',
            style: TextStyle(
              fontSize: 11.5,
              height: 1.6,
              color: AppColors.muted,
            ),
          ),
        ),
        const SizedBox(height: 22),
        for (final item in _SettingsSection.values) ...[
          _SettingsNavTile(
            key: ValueKey('settings-nav-${item.name}'),
            section: item,
            selected: item == section,
            onTap: () => onSelect(item),
          ),
          const SizedBox(height: 3),
        ],
        const Spacer(),
        const Padding(
          padding: EdgeInsets.fromLTRB(8, 0, 8, 4),
          child: Text(
            '更多设置会随学习模块上线。',
            style: TextStyle(
              fontSize: 10.5,
              height: 1.6,
              color: AppColors.muted,
            ),
          ),
        ),
      ],
    );
  }
}

class _SettingsNavTile extends StatelessWidget {
  const _SettingsNavTile({
    super.key,
    required this.section,
    required this.selected,
    required this.onTap,
  });

  final _SettingsSection section;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? AppColors.navActive : Colors.transparent,
      borderRadius: BorderRadius.circular(9),
      child: InkWell(
        borderRadius: BorderRadius.circular(9),
        hoverColor: AppColors.hover,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          child: Row(
            children: [
              Icon(
                section.icon,
                size: 16,
                color: selected ? AppColors.ink : AppColors.inkSoft,
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  section.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: selected ? AppColors.ink : AppColors.inkSoft,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ChoiceChip extends StatelessWidget {
  const _ChoiceChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? AppColors.greenSoft : Colors.white,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: selected ? const Color(0xFFB7C68F) : AppColors.cardBorder,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
            color: selected ? AppColors.greenDeep : AppColors.inkSoft,
          ),
        ),
      ),
    );
  }
}

/// 一行「标题 + 说明 + 开关」。
class _ToggleRow extends StatelessWidget {
  const _ToggleRow({
    super.key,
    required this.label,
    required this.hint,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final String hint;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onChanged(!value),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                        color: AppColors.ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(hint, style: _captionStyle),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              _Toggle(value: value, onChanged: onChanged),
            ],
          ),
        ),
      ),
    );
  }
}

class _Toggle extends StatelessWidget {
  const _Toggle({required this.value, required this.onChanged});

  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: () => onChanged(!value),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          width: 40,
          height: 22,
          padding: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            color: value ? AppColors.greenDeep : AppColors.border,
            borderRadius: BorderRadius.circular(11),
          ),
          child: AnimatedAlign(
            duration: const Duration(milliseconds: 140),
            alignment: value ? Alignment.centerRight : Alignment.centerLeft,
            child: Container(
              width: 18,
              height: 18,
              decoration: const BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _FieldLabel extends StatelessWidget {
  const _FieldLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w500,
        color: AppColors.inkSoft,
      ),
    );
  }
}

class _ModeSelector extends StatelessWidget {
  const _ModeSelector({required this.selected, required this.onSelected});

  final StudyMode selected;
  final ValueChanged<StudyMode> onSelected;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: AppColors.logBg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final mode in StudyMode.values)
            _ModeButton(
              mode: mode,
              selected: mode == selected,
              onTap: () => onSelected(mode),
            ),
        ],
      ),
    );
  }
}

class _ModeButton extends StatelessWidget {
  const _ModeButton({
    required this.mode,
    required this.selected,
    required this.onTap,
  });

  final StudyMode mode;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(7),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? AppColors.accent : Colors.transparent,
          borderRadius: BorderRadius.circular(7),
        ),
        child: Text(
          mode.label,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: selected ? FontWeight.w500 : FontWeight.w400,
            color: selected ? Colors.white : AppColors.inkSoft,
          ),
        ),
      ),
    );
  }
}

class _SpeedChip extends StatelessWidget {
  const _SpeedChip({
    required this.speed,
    required this.selected,
    required this.onTap,
  });

  final double speed;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? AppColors.greenSoft : Colors.white,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: selected ? const Color(0xFFB7C68F) : AppColors.cardBorder,
          ),
        ),
        child: Text(
          _speedLabel(speed),
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
            color: selected ? AppColors.greenDeep : AppColors.inkSoft,
          ),
        ),
      ),
    );
  }
}

class _Shortcut extends StatelessWidget {
  const _Shortcut({required this.keys, required this.label});

  final List<String> keys;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final key in keys) _KeyCap(key),
        const SizedBox(width: 5),
        Text(
          label,
          style: const TextStyle(fontSize: 11.5, color: AppColors.inkSoft),
        ),
      ],
    );
  }
}

class _KeyCap extends StatelessWidget {
  const _KeyCap(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(right: 3),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: AppColors.border),
      ),
      child: Text(
        text,
        style: const TextStyle(fontSize: 10, color: AppColors.inkSoft),
      ),
    );
  }
}

String _speedLabel(double speed) {
  if (speed == 1.0) return '1.0×';
  final text = speed.toStringAsFixed(2);
  return '${text.endsWith('0') ? text.substring(0, text.length - 1) : text}×';
}

class _NetworkDownloadControls extends StatefulWidget {
  const _NetworkDownloadControls({
    required this.app,
    this.onPickCookieFile,
    this.onPickCookieFiles,
  });

  final AppState app;
  final Future<XFile?> Function()? onPickCookieFile;
  final Future<List<XFile>> Function()? onPickCookieFiles;

  @override
  State<_NetworkDownloadControls> createState() =>
      _NetworkDownloadControlsState();
}

class _NetworkDownloadControlsState extends State<_NetworkDownloadControls> {
  final TextEditingController _proxyController = TextEditingController();
  late ProxyMode _selectedProxyMode;
  late CookieMode _selectedCookieMode;
  late ProxyMode _syncedProxyMode;
  late CookieMode _syncedCookieMode;
  String? _errorText;
  String? _savedHint;
  String _syncedProxyUrl = '';

  static const _cookieFileTypes = XTypeGroup(
    label: 'Cookie 文件',
    extensions: ['txt'],
  );

  @override
  void initState() {
    super.initState();
    final s = widget.app.downloadSettings;
    _selectedProxyMode = s.proxyMode;
    _selectedCookieMode = s.cookieMode;
    _syncedProxyMode = s.proxyMode;
    _syncedCookieMode = s.cookieMode;
    _syncedProxyUrl = s.proxyUrl;
    _proxyController.text = s.proxyUrl;
  }

  @override
  void didUpdateWidget(covariant _NetworkDownloadControls oldWidget) {
    super.didUpdateWidget(oldWidget);
    final s = widget.app.downloadSettings;
    if (s.proxyUrl != _syncedProxyUrl) {
      _syncedProxyUrl = s.proxyUrl;
      _proxyController.text = s.proxyUrl;
    }
    if (s.proxyMode != _syncedProxyMode) {
      _syncedProxyMode = s.proxyMode;
      _selectedProxyMode = s.proxyMode;
    }
    if (s.cookieMode != _syncedCookieMode) {
      _syncedCookieMode = s.cookieMode;
      _selectedCookieMode = s.cookieMode;
    }
  }

  @override
  void dispose() {
    _proxyController.dispose();
    super.dispose();
  }

  Future<void> _persist(
    DownloadSettings next, {
    String? okMessage,
    bool syncProxyField = false,
  }) async {
    setState(() {
      _errorText = null;
      _savedHint = null;
    });
    final error = await widget.app.saveDownloadSettings(next);
    if (!mounted) return;
    if (error != null) {
      setState(() => _errorText = error);
      return;
    }
    final latest = widget.app.downloadSettings;
    setState(() {
      _syncedProxyMode = latest.proxyMode;
      _selectedProxyMode = latest.proxyMode;
      _syncedCookieMode = latest.cookieMode;
      _selectedCookieMode = latest.cookieMode;
      if (syncProxyField || latest.proxyUrl != _syncedProxyUrl) {
        _syncedProxyUrl = latest.proxyUrl;
        _proxyController.text = latest.proxyUrl;
      }
      _savedHint = okMessage;
    });
  }

  Future<void> _selectProxyMode(ProxyMode mode) async {
    setState(() {
      _selectedProxyMode = mode;
      _errorText = null;
      _savedHint = null;
    });
    final current = widget.app.downloadSettings;
    if (mode == ProxyMode.custom) {
      final url = _proxyController.text.trim();
      if (url.isEmpty) return;
      await _persist(
        current.copyWith(proxyMode: mode, proxyUrl: url),
        okMessage: '代理设置已保存',
        syncProxyField: true,
      );
      return;
    }
    await _persist(current.copyWith(proxyMode: mode));
  }

  Future<void> _saveCustomProxy() async {
    final current = widget.app.downloadSettings;
    await _persist(
      current.copyWith(
        proxyMode: ProxyMode.custom,
        proxyUrl: _proxyController.text.trim(),
      ),
      okMessage: '自定义代理已保存',
      syncProxyField: true,
    );
  }

  Future<void> _toggleBypassCn(bool value) async {
    final current = widget.app.downloadSettings;
    if (_selectedProxyMode == ProxyMode.custom &&
        _proxyController.text.trim().isEmpty) {
      setState(() => _errorText = '请先填写并保存自定义代理地址。');
      return;
    }
    await _persist(
      current.copyWith(
        proxyMode: _selectedProxyMode,
        proxyUrl: _selectedProxyMode == ProxyMode.custom
            ? _proxyController.text.trim()
            : current.proxyUrl,
        bypassCnDirect: value,
      ),
    );
  }

  Future<void> _selectCookieMode(CookieMode mode) async {
    setState(() {
      _selectedCookieMode = mode;
      _errorText = null;
      _savedHint = null;
    });
    final current = widget.app.downloadSettings;
    if (mode == CookieMode.file && current.effectiveCookieFiles.isEmpty) {
      return;
    }
    await _persist(current.copyWith(cookieMode: mode));
  }

  Future<void> _selectBrowser(String browser) async {
    final current = widget.app.downloadSettings;
    await _persist(
      current.copyWith(cookieMode: CookieMode.browser, cookieBrowser: browser),
    );
  }

  Future<void> _pickCookieFiles() async {
    try {
      List<XFile> picked;
      final multiPicker = widget.onPickCookieFiles;
      final singlePicker = widget.onPickCookieFile;
      if (multiPicker != null) {
        picked = await multiPicker();
      } else if (singlePicker != null) {
        final one = await singlePicker();
        picked = one == null ? const [] : [one];
      } else {
        picked = await openFiles(acceptedTypeGroups: const [_cookieFileTypes]);
      }
      if (picked.isEmpty || !mounted) return;

      final current = widget.app.downloadSettings;
      final merged = List<String>.from(current.effectiveCookieFiles);
      for (final file in picked) {
        final path = file.path.trim();
        if (path.isNotEmpty && !merged.contains(path)) {
          merged.add(path);
        }
      }
      await _persist(
        current.copyWith(cookieMode: CookieMode.file, cookieFiles: merged),
        okMessage: '已保存 ${merged.length} 个 Cookie 文件（自动合并使用）',
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _errorText = '无法打开文件选择器：$error');
    }
  }

  Future<void> _removeCookieFileAt(int index) async {
    final current = widget.app.downloadSettings;
    final next = List<String>.from(current.effectiveCookieFiles);
    if (index < 0 || index >= next.length) return;
    next.removeAt(index);
    await _persist(
      current.copyWith(
        cookieMode: next.isEmpty ? CookieMode.none : CookieMode.file,
        cookieFiles: next,
      ),
    );
  }

  Future<void> _clearCookieFiles() async {
    final current = widget.app.downloadSettings;
    await _persist(
      current.copyWith(cookieMode: CookieMode.none, cookieFiles: const []),
    );
  }

  String _browserLabel(String id) => switch (id) {
    'edge' => 'Edge',
    'chrome' => 'Chrome',
    'firefox' => 'Firefox',
    'brave' => 'Brave',
    _ => id,
  };

  @override
  Widget build(BuildContext context) {
    final settings = widget.app.downloadSettings;
    final showBypass = _selectedProxyMode != ProxyMode.none;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _FieldLabel('网络代理'),
        const SizedBox(height: 8),
        _SegmentedBar<ProxyMode>(
          items: ProxyMode.values,
          selected: _selectedProxyMode,
          labelOf: (mode) => mode.label,
          keyOf: (mode) => ValueKey('network-proxy-mode-${mode.id}'),
          onSelected: _selectProxyMode,
        ),
        const SizedBox(height: 8),
        Text(switch (_selectedProxyMode) {
          ProxyMode.none => '所有视频链接直连，不走代理。',
          ProxyMode.system => '自动遵循 Windows 系统代理（推荐：已开启本机代理软件时开箱即用）。',
          ProxyMode.custom => '手动指定本地代理地址，支持 http://、https://、socks5://。',
        }, style: _captionStyle),
        if (_selectedProxyMode == ProxyMode.custom) ...[
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 36,
                  child: TextField(
                    key: const ValueKey('network-proxy-url-field'),
                    controller: _proxyController,
                    onSubmitted: (_) => _saveCustomProxy(),
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: AppColors.ink,
                    ),
                    decoration: InputDecoration(
                      isDense: true,
                      hintText:
                          'http://127.0.0.1:7890 或 socks5://127.0.0.1:7891',
                      hintStyle: const TextStyle(
                        fontSize: 12,
                        color: AppColors.muted,
                      ),
                      filled: true,
                      fillColor: Colors.white,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 9,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide: const BorderSide(color: AppColors.border),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide: const BorderSide(color: AppColors.border),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide: const BorderSide(
                          color: AppColors.greenDeep,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                key: const ValueKey('network-proxy-save'),
                onPressed: _saveCustomProxy,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.accent,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(0, 36),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                  textStyle: const TextStyle(fontSize: 12),
                ),
                child: const Text('保存'),
              ),
            ],
          ),
          if (settings.hasProxyAuth) ...[
            const SizedBox(height: 6),
            const Text(
              '已保存代理认证（账号密码已隐藏，仅修改端口或主机时才会清除）。',
              style: TextStyle(
                fontSize: 11,
                height: 1.5,
                color: AppColors.greenDeep,
              ),
            ),
          ],
        ],
        if (showBypass) ...[
          const SizedBox(height: 10),
          _ToggleRow(
            key: const ValueKey('network-bypass-cn-switch'),
            label: '国内站点直连',
            hint: 'B 站、抖音、小红书、微博等国内网站不走代理，避免风控或超时',
            value: settings.bypassCnDirect,
            onChanged: _toggleBypassCn,
          ),
        ],
        const SizedBox(height: 16),
        const Divider(height: 1, color: AppColors.cardBorder),
        const SizedBox(height: 16),
        const _FieldLabel('Cookie 来源'),
        const SizedBox(height: 8),
        _SegmentedBar<CookieMode>(
          items: CookieMode.values,
          selected: _selectedCookieMode,
          labelOf: (mode) => mode.label,
          keyOf: (mode) => ValueKey('network-cookie-mode-${mode.id}'),
          onSelected: _selectCookieMode,
        ),
        const SizedBox(height: 8),
        if (_selectedCookieMode == CookieMode.none)
          const Text(
            '不附加 Cookie。抓取抖音视频或遇到 YouTube 登录/机器人校验时，请启用下方任一方式。',
            style: _captionStyle,
          ),
        if (_selectedCookieMode == CookieMode.browser) ...[
          const SizedBox(height: 2),
          Wrap(
            spacing: 7,
            runSpacing: 7,
            children: [
              for (final browser in supportedCookieBrowsers)
                _NetworkChip(
                  key: ValueKey('network-cookie-browser-$browser'),
                  label: _browserLabel(browser),
                  selected: settings.cookieBrowser == browser,
                  onTap: () => _selectBrowser(browser),
                ),
            ],
          ),
          const SizedBox(height: 8),
          const Text(
            'Windows 上新版 Chrome / Edge 若因 Cookie 加密导致读取失败，可改用 Firefox，或使用插件导出 cookies.txt。',
            style: _captionStyle,
          ),
        ],
        if (_selectedCookieMode == CookieMode.file) ...[
          const SizedBox(height: 2),
          Builder(
            builder: (context) {
              final files = settings.effectiveCookieFiles;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (files.isEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.logBg,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: AppColors.cardBorder),
                      ),
                      child: const Text(
                        '尚未添加 cookies.txt（支持同时添加 YouTube、B 站等多个网站的导出文件，下载时自动合并）',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: AppColors.muted,
                        ),
                      ),
                    )
                  else
                    Column(
                      children: [
                        for (var i = 0; i < files.length; i++)
                          Padding(
                            padding: EdgeInsets.only(
                              bottom: i == files.length - 1 ? 0 : 6,
                            ),
                            child: Tooltip(
                              message: files[i],
                              child: Container(
                                padding: const EdgeInsets.fromLTRB(10, 6, 6, 6),
                                decoration: BoxDecoration(
                                  color: AppColors.logBg,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: AppColors.cardBorder,
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    const Icon(
                                      Icons.description_outlined,
                                      size: 14,
                                      color: AppColors.greenDeep,
                                    ),
                                    const SizedBox(width: 7),
                                    Expanded(
                                      child: Text(
                                        '${p.basename(files[i])}  ·  ${files[i]}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 11.5,
                                          color: AppColors.inkSoft,
                                        ),
                                      ),
                                    ),
                                    InkWell(
                                      key: ValueKey(
                                        'network-cookie-file-remove-$i',
                                      ),
                                      borderRadius: BorderRadius.circular(6),
                                      onTap: () => _removeCookieFileAt(i),
                                      child: const Padding(
                                        padding: EdgeInsets.all(4),
                                        child: Icon(
                                          Icons.close,
                                          size: 13,
                                          color: AppColors.muted,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      OutlinedButton.icon(
                        key: const ValueKey('network-cookie-file-pick'),
                        onPressed: _pickCookieFiles,
                        icon: const Icon(Icons.add, size: 14),
                        label: Text(files.isEmpty ? '添加 cookies.txt' : '继续添加'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.inkSoft,
                          side: const BorderSide(color: AppColors.border),
                          minimumSize: const Size(0, 34),
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                          textStyle: const TextStyle(fontSize: 11.5),
                        ),
                      ),
                      if (files.isNotEmpty) ...[
                        const SizedBox(width: 8),
                        TextButton(
                          key: const ValueKey('network-cookie-file-clear'),
                          onPressed: _clearCookieFiles,
                          style: TextButton.styleFrom(
                            foregroundColor: AppColors.muted,
                            minimumSize: const Size(0, 34),
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            textStyle: const TextStyle(fontSize: 11.5),
                          ),
                          child: const Text('全部清空'),
                        ),
                      ],
                    ],
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 6),
          const Text(
            '可用浏览器扩展（如 Get cookies.txt LOCALLY）分别导出多个网站的 cookies.txt 并全部添加，系统会自动合并使用。',
            style: _captionStyle,
          ),
        ],
        if (_errorText != null) ...[
          const SizedBox(height: 8),
          Text(
            _errorText!,
            style: const TextStyle(fontSize: 11.5, color: AppColors.danger),
          ),
        ] else if (_savedHint != null) ...[
          const SizedBox(height: 8),
          Text(
            _savedHint!,
            style: const TextStyle(fontSize: 11.5, color: AppColors.greenDeep),
          ),
        ] else if (widget.app.downloadSettingsError != null) ...[
          const SizedBox(height: 8),
          Text(
            '读取网络配置失败：${widget.app.downloadSettingsError}',
            style: const TextStyle(fontSize: 11.5, color: AppColors.danger),
          ),
        ],
      ],
    );
  }
}

class _SegmentedBar<T> extends StatelessWidget {
  const _SegmentedBar({
    required this.items,
    required this.selected,
    required this.labelOf,
    required this.keyOf,
    required this.onSelected,
  });

  final List<T> items;
  final T selected;
  final String Function(T) labelOf;
  final Key Function(T) keyOf;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: AppColors.logBg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final item in items)
            InkWell(
              key: keyOf(item),
              borderRadius: BorderRadius.circular(7),
              onTap: () => onSelected(item),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 140),
                padding: const EdgeInsets.symmetric(
                  horizontal: 13,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: item == selected
                      ? AppColors.accent
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(7),
                ),
                child: Text(
                  labelOf(item),
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: item == selected
                        ? FontWeight.w500
                        : FontWeight.w400,
                    color: item == selected ? Colors.white : AppColors.inkSoft,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _NetworkChip extends StatelessWidget {
  const _NetworkChip({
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
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? AppColors.greenSoft : Colors.white,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: selected ? const Color(0xFFB7C68F) : AppColors.cardBorder,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
            color: selected ? AppColors.greenDeep : AppColors.inkSoft,
          ),
        ),
      ),
    );
  }
}
