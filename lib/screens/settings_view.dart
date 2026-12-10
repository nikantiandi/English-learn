import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models.dart';
import '../practice/application/practice_controller.dart';
import '../practice/domain/models.dart'
    show ExamType, PracticeSettings, TimerMode;
import '../state/app_state.dart';
import '../theme.dart';
import '../utils.dart';
import '../widgets/dialogs.dart';
import '../widgets/backend_diagnostics_controls.dart';
import '../widgets/model_manager.dart';
import '../widgets/settings_card.dart';
import '../widgets/settings/network_download_controls.dart';
import '../widgets/settings/settings_common.dart';
import '../widgets/top_strip.dart';
import '../widgets/update_controls.dart';

enum _SettingsSection {
  base(Icons.tune, '基础设置', '选择界面风格、查看本机生成环境与全局快捷键。'),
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
        Semantics(
          header: true,
          child: Text(
            _section.label,
            style: TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.w600,
              color: AppColors.ink,
            ),
          ),
        ),
        const SizedBox(height: 5),
        Text(
          _section.description,
          style: TextStyle(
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
          icon: Icons.palette_outlined,
          title: '界面风格',
          description: '在保留原色的基础上，支持一键切换亮色与暗色工作台，选择后立即作用于全部页面并自动保存。',
          child: _ThemeStyleSelector(
            selected: app.themeStyle,
            onSelected: app.setThemeStyle,
          ),
        ),
        const SizedBox(height: 12),
        SettingsCard(
          icon: Icons.memory,
          title: 'AI 模型',
          description:
              '选择本机转写模型和翻译服务；API Key 保存在 Windows 安全存储，不写入 config.json。',
          child: _AiModelControls(app: app),
        ),
        const SizedBox(height: 12),
        SettingsCard(
          icon: Icons.public,
          title: '下载与网络',
          description:
              '配置代理与浏览器 Cookie，用于 YouTube、抖音及海外新闻站点下载；代理凭据保存在 Windows 安全存储。',
          child: NetworkDownloadControls(
            app: app,
            onPickCookieFile: widget.onPickCookieFile,
            onPickCookieFiles: widget.onPickCookieFiles,
          ),
        ),
        const SizedBox(height: 12),
        SettingsCard(
          icon: Icons.graphic_eq,
          title: '生成环境',
          description: '检查 BiliSub 后端、Python 环境与输出目录；更换路径后重启应用生效。',
          child: BackendDiagnosticsControls(config: app.config),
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
        SettingsCard(
          icon: Icons.info_outline,
          title: '关于',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SettingsInfoRow('精听管线', 'BiliSub · Whisper · OpenAI 兼容'),
              const SettingsInfoRow('数据', '本地优先 · 无账号'),
              const SizedBox(height: 4),
              Text(
                '音频下载与转写在本机完成；字幕翻译会调用所选翻译服务。',
                style: settingsCaptionStyle,
              ),
              const SizedBox(height: 12),
              const UpdateControls(),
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
              const SettingsFieldLabel('默认模式'),
              const SizedBox(height: 8),
              _ModeSelector(
                selected: app.preferences.mode,
                onSelected: (mode) {
                  app.setDefaultStudyMode(mode);
                },
              ),
              const SizedBox(height: 8),
              Text('英文只看英文字幕；中英对照；盲听先隐藏文本。', style: settingsCaptionStyle),
              const SizedBox(height: 18),
              const SettingsFieldLabel('默认速度'),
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
              Text(
                '在精听页里仍可临时调整，这里只决定每次打开时的初始值。',
                style: settingsCaptionStyle,
              ),
              const SizedBox(height: 14),
              SettingsToggleRow(
                label: '默认开启逐句停顿',
                hint: '每播完一句自动暂停，按空格进入下一句（适合精听复述）',
                value: app.preferences.sentenceBySentence,
                onChanged: app.setDefaultSentenceBySentence,
              ),
              SettingsToggleRow(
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
              Text(
                '字幕模式与速度的初始值在上方「学习偏好」中设置。',
                style: settingsCaptionStyle,
              ),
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
                  const SettingsFieldLabel('默认科目'),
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
                  const SettingsFieldLabel('套卷默认计时方式'),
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
                  const SettingsFieldLabel('文章默认字号'),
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
                  SettingsToggleRow(
                    label: '专项练习默认开启点词查词',
                    hint: '套卷模考始终默认关闭查词；专项练习可按需默认开启',
                    value: settings.lookupInUnitMode,
                    onChanged: (v) =>
                        update(settings.copyWith(lookupInUnitMode: v)),
                  ),
                  SettingsToggleRow(
                    label: '交卷复盘默认开启点词查词',
                    hint: '复盘时点击文章英文单词可直接查释义并收藏到积累本',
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
          Padding(
            padding: EdgeInsets.only(bottom: 12),
            child: Row(
              children: [
                SizedBox(
                  width: 12,
                  height: 12,
                  child: CircularProgressIndicator(strokeWidth: 1.5),
                ),
                SizedBox(width: 8),
                Text('正在读取模型配置…', style: settingsCaptionStyle),
              ],
            ),
          ),
        if (app.aiModelsError != null) _errorBanner(context),
        const SettingsFieldLabel('转写模型'),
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
        Text(whisperDescription, style: settingsCaptionStyle),
        const SizedBox(height: 18),
        Row(
          children: [
            const SettingsFieldLabel('翻译服务'),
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
            child: Text(
              '还没有翻译服务。点击「管理服务」添加一个 OpenAI 兼容接口，'
              '或者在生成时开启「跳过翻译」只出英文。',
              style: settingsCaptionStyle,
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
              style: settingsCaptionStyle,
            ),
            const SizedBox(height: 3),
            Text(
              active.hasKey
                  ? '密钥已配置（保存在 Windows 安全存储，不会显示）。'
                  : active.isLocal
                  ? '本地服务可留空密钥。'
                  : '未配置密钥，翻译调用会失败。',
              style: settingsCaptionStyle.copyWith(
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
        border: Border.all(color: AppColors.dangerBorder),
      ),
      child: Row(
        children: [
          Icon(Icons.error_outline, size: 14, color: AppColors.danger),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '读取模型配置失败：${ellipsize(app.aiModelsError ?? '', 100)}',
              style: TextStyle(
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
      color: AppColors.panel,
      surfaceTintColor: Colors.transparent,
      elevation: 8,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: AppColors.border),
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
                        ? Icon(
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
                          style: TextStyle(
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
          color: enabled ? AppColors.panel : AppColors.logBg,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: AppColors.border),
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
            Icon(Icons.expand_more, size: 14, color: AppColors.muted),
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
        Padding(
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
        Padding(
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
        Padding(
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
    return Semantics(
      button: true,
      selected: selected,
      label: section.label,
      child: Material(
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
                AnimatedContainer(
                  duration: const Duration(milliseconds: 140),
                  width: 3,
                  height: selected ? 14 : 0,
                  margin: const EdgeInsets.only(right: 6),
                  decoration: BoxDecoration(
                    color: AppColors.greenDeep,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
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
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          hoverColor: AppColors.hover,
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              color: selected ? AppColors.greenSoft : AppColors.panel,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: selected
                    ? AppColors.greenBorder
                    : AppColors.cardBorder,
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
        ),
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
    return Semantics(
      button: true,
      selected: selected,
      label: mode.label,
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(7),
        child: InkWell(
          borderRadius: BorderRadius.circular(7),
          hoverColor: AppColors.hover,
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
                color: selected ? AppColors.onAccent : AppColors.inkSoft,
              ),
            ),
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
    final label = _speedLabel(speed);
    return Semantics(
      button: true,
      selected: selected,
      label: '默认速度 $label',
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          hoverColor: AppColors.hover,
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              color: selected ? AppColors.greenSoft : AppColors.panel,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: selected
                    ? AppColors.greenBorder
                    : AppColors.cardBorder,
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
          style: TextStyle(fontSize: 11.5, color: AppColors.inkSoft),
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
        color: AppColors.panel,
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: AppColors.border),
      ),
      child: Text(
        text,
        style: TextStyle(fontSize: 10, color: AppColors.inkSoft),
      ),
    );
  }
}

String _speedLabel(double speed) {
  if (speed == 1.0) return '1.0×';
  final text = speed.toStringAsFixed(2);
  return '${text.endsWith('0') ? text.substring(0, text.length - 1) : text}×';
}

class _ThemeStyleSelector extends StatelessWidget {
  const _ThemeStyleSelector({
    required this.selected,
    required this.onSelected,
  });

  final AppThemeStyle selected;
  final ValueChanged<AppThemeStyle> onSelected;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final twoColumns = constraints.maxWidth >= 460;
        final itemWidth = twoColumns
            ? (constraints.maxWidth - 10) / 2
            : constraints.maxWidth;
        return Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final style in AppThemeStyle.values)
              SizedBox(
                width: itemWidth,
                child: _ThemeStyleTile(
                  style: style,
                  selected: style == selected,
                  onTap: () => onSelected(style),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _ThemeStyleTile extends StatelessWidget {
  const _ThemeStyleTile({
    required this.style,
    required this.selected,
    required this.onTap,
  });

  final AppThemeStyle style;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final preview = style.palette;
    return Semantics(
      button: true,
      selected: selected,
      label: '${style.label}，${style.isDark ? '暗色' : '亮色'}，${style.description}',
      child: Material(
        key: ValueKey('theme-style-${style.name}'),
        color: selected ? AppColors.greenSoft : AppColors.panelTint,
        borderRadius: BorderRadius.circular(11),
        child: InkWell(
          borderRadius: BorderRadius.circular(11),
          hoverColor: AppColors.hover.withValues(alpha: 0.7),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(11),
              border: Border.all(
                color: selected ? AppColors.greenBorder : AppColors.border,
                width: selected ? 1.5 : 1,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _ThemeStylePreview(palette: preview),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Text(
                      style.label,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: selected ? AppColors.greenDeep : AppColors.ink,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 1.5,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.panel,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: AppColors.cardBorder),
                      ),
                      child: Text(
                        style.isDark ? '暗色' : '亮色',
                        style: TextStyle(
                          fontSize: 10.5,
                          color: AppColors.muted,
                        ),
                      ),
                    ),
                    const Spacer(),
                    if (selected)
                      Icon(
                        Icons.check_circle_rounded,
                        size: 16,
                        color: AppColors.greenDeep,
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  style.description,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    height: 1.45,
                    color: AppColors.muted,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ThemeStylePreview extends StatelessWidget {
  const _ThemeStylePreview({required this.palette});

  final AppPalette palette;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 54,
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        color: palette.bg,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: palette.border),
      ),
      child: Row(
        children: [
          Container(
            width: 34,
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: palette.bg,
              borderRadius: BorderRadius.circular(5),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  height: 6,
                  decoration: BoxDecoration(
                    color: palette.navActive,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
                const SizedBox(height: 4),
                Container(
                  height: 4,
                  width: 18,
                  decoration: BoxDecoration(
                    color: palette.muted.withValues(alpha: 0.45),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(height: 3),
                Container(
                  height: 4,
                  width: 22,
                  decoration: BoxDecoration(
                    color: palette.muted.withValues(alpha: 0.3),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 5),
          Expanded(
            child: Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: palette.panel,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: palette.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 28,
                        height: 5,
                        decoration: BoxDecoration(
                          color: palette.ink.withValues(alpha: 0.78),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                      const Spacer(),
                      Container(
                        width: 14,
                        height: 6,
                        decoration: BoxDecoration(
                          color: palette.accent,
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                    ],
                  ),
                  Container(
                    height: 14,
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    decoration: BoxDecoration(
                      color: palette.highlight,
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: palette.highlightBorder),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 2,
                          height: 8,
                          decoration: BoxDecoration(
                            color: palette.accent,
                            borderRadius: BorderRadius.circular(1),
                          ),
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Container(
                            height: 4,
                            decoration: BoxDecoration(
                              color: palette.inkSoft.withValues(alpha: 0.65),
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
