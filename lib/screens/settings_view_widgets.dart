part of 'settings_view.dart';

class _SearchableSetting {
  const _SearchableSetting({
    required this.section,
    required this.title,
    required this.keywords,
    required this.builder,
  });

  final SettingsSection section;
  final String title;
  final List<String> keywords;
  final Widget Function() builder;

  bool matches(String query) {
    if (title.toLowerCase().contains(query)) return true;
    if (section.label.toLowerCase().contains(query)) return true;
    if (section.description.toLowerCase().contains(query)) return true;
    for (final keyword in keywords) {
      if (keyword.toLowerCase().contains(query)) return true;
    }
    return false;
  }
}

class _ContentHeader extends StatelessWidget {
  const _ContentHeader({
    required this.title,
    required this.horizontalPadding,
    this.subtitle,
    this.showDivider = false,
    this.onClose,
  });

  final String title;
  final String? subtitle;
  final double horizontalPadding;
  final bool showDivider;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 140),
      padding: EdgeInsets.fromLTRB(
        horizontalPadding,
        16,
        onClose != null ? 14 : horizontalPadding,
        14,
      ),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: showDivider ? context.palette.cardBorder : Colors.transparent,
          ),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    title,
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                      height: 1.25,
                      color: context.palette.ink,
                    ),
                  ),
                ),
                if (subtitle != null && subtitle!.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    subtitle!,
                    style: TextStyle(
                      fontSize: 12.5,
                      height: 1.45,
                      color: context.palette.muted,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (onClose != null) ...[
            const SizedBox(width: 10),
            AppIconButton(
              key: const ValueKey('settings-close-button'),
              icon: Icons.close,
              tooltip: '关闭 (Esc)',
              semanticLabel: '关闭设置',
              size: 34,
              iconSize: 16,
              color: context.palette.muted,
              onPressed: onClose,
            ),
          ],
        ],
      ),
    );
  }
}

class _CurrentThemeSummaryRow extends StatelessWidget {
  const _CurrentThemeSummaryRow({
    required this.style,
    required this.palette,
    required this.onChangeTheme,
  });

  final AppThemeStyle style;
  final AppPalette palette;
  final VoidCallback onChangeTheme;

  @override
  Widget build(BuildContext context) {
    final swatches = <Color>[
      palette.bg,
      palette.accent,
      palette.green,
      palette.highlight,
      palette.starActive,
    ];
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
      child: Row(
        children: [
          SizedBox(width: 82, child: _ThemeStylePreview(palette: palette)),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '当前界面风格',
                  style: TextStyle(fontSize: 12, color: context.palette.muted),
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        style.label,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: context.palette.ink,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 1.5,
                      ),
                      decoration: BoxDecoration(
                        color: context.palette.panelTint,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: context.palette.cardBorder),
                      ),
                      child: Text(
                        style.isDark ? '暗色' : '亮色',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w500,
                          color: context.palette.muted,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    for (var i = 0; i < swatches.length; i++) ...[
                      if (i > 0) const SizedBox(width: 4),
                      Container(
                        width: 11,
                        height: 11,
                        decoration: BoxDecoration(
                          color: swatches[i],
                          borderRadius: BorderRadius.circular(3),
                          border: Border.all(
                            color: context.palette.border.withValues(alpha: 0.8),
                            width: 0.8,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          SoftActionButton(
            icon: Icons.palette_outlined,
            label: '切换风格',
            compact: true,
            onTap: onChangeTheme,
          ),
        ],
      ),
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
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(
              children: [
                const SizedBox(
                  width: 12,
                  height: 12,
                  child: CircularProgressIndicator(strokeWidth: 1.5),
                ),
                const SizedBox(width: 8),
                Text('正在读取模型配置…', style: settingsCaptionStyleOf(context)),
              ],
            ),
          ),
        if (app.aiModelsError != null) _errorBanner(context),
        SettingsGroupCard(
          icon: Icons.graphic_eq,
          title: '本地转写模型 (Whisper)',
          subtitle: '音频转文字在本地离线完成，模型越大精度越高、显存/内存占用也越高',
          trailing: StatusPill(whisper, active: true),
          children: [
            Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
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
                  const SizedBox(height: 8),
                  Text(whisperDescription, style: settingsCaptionStyleOf(context)),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        SettingsGroupCard(
          icon: Icons.hub_outlined,
          title: '云端翻译与 AI 服务',
          subtitle: '用于字幕翻译、阅读导读、词义精讲与真题 AI 批改',
          trailing: Wrap(
            spacing: 4,
            children: [
              AppButton(
                label: '管理服务',
                icon: Icons.tune,
                variant: AppButtonVariant.ghost,
                size: AppButtonSize.compact,
                foregroundColor: context.palette.greenDeep,
                onPressed: () => showAiProviderManager(context),
              ),
              AppButton(
                label: '添加服务',
                icon: Icons.add,
                variant: AppButtonVariant.secondary,
                size: AppButtonSize.compact,
                onPressed: () => showAiProviderEditor(context),
              ),
            ],
          ),
          children: [
            Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (providers.isEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: context.palette.logBg,
                        borderRadius: BorderRadius.circular(AppRadii.sm),
                        border: Border.all(color: context.palette.cardBorder),
                      ),
                      child: Text(
                        '还没有翻译服务。点击右上角「添加服务」接入 OpenAI 兼容接口，'
                        '然后粘贴 API Key；也可以先在生成选项里开启「跳过翻译」只出英文。',
                        style: settingsCaptionStyleOf(context),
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
                            description:
                                '${provider.model} · ${provider.baseUrl}',
                          ),
                      ],
                      onSelected: selectProvider,
                    ),
                    if (active != null) ...[
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${active.model} · ${active.baseUrl}',
                              style: settingsCaptionStyleOf(context),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 8),
                          AppButton(
                            label: '编辑服务',
                            icon: Icons.edit_outlined,
                            variant: AppButtonVariant.ghost,
                            size: AppButtonSize.compact,
                            foregroundColor: context.palette.inkSoft,
                            onPressed: () => showAiProviderEditor(
                              context,
                              provider: active,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      AiProviderKeyPanel(
                        key: ValueKey('ai-key-panel-${active.id}'),
                        provider: active,
                      ),
                    ],
                  ],
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        const _AiUsageSummaryCard(),
      ],
    );
  }

  Widget _errorBanner(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
      decoration: BoxDecoration(
        color: context.palette.dangerSoft,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: context.palette.dangerBorder),
      ),
      child: Row(
        children: [
          Icon(Icons.error_outline, size: 14, color: context.palette.danger),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '读取模型配置失败：${ellipsize(app.aiModelsError ?? '', 100)}',
              style: TextStyle(
                fontSize: 12,
                height: 1.5,
                color: context.palette.danger,
              ),
            ),
          ),
          AppButton(
            label: '重试',
            variant: AppButtonVariant.ghost,
            size: AppButtonSize.compact,
            foregroundColor: context.palette.danger,
            onPressed: app.reloadAiModels,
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
    return LayoutBuilder(
      builder: (context, constraints) {
        final menuWidth = constraints.maxWidth.isFinite
            ? constraints.maxWidth.clamp(240.0, 640.0).toDouble()
            : 360.0;
        return PopupMenuButton<T>(
          enabled: enabled && items.isNotEmpty,
          tooltip: '',
          position: PopupMenuPosition.under,
          offset: const Offset(0, 4),
          color: context.palette.panel,
          surfaceTintColor: Colors.transparent,
          elevation: 8,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: BorderSide(color: context.palette.border),
          ),
          constraints: BoxConstraints(
            minWidth: menuWidth,
            maxWidth: menuWidth,
          ),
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
                                color: context.palette.greenDeep,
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
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: item.value == value
                                    ? FontWeight.w600
                                    : FontWeight.w500,
                                color: item.value == value
                                    ? context.palette.ink
                                    : context.palette.inkSoft,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              item.description,
                              style: TextStyle(
                                fontSize: 12,
                                color: context.palette.muted,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
            ];
          },
          child: SizedBox(
            width: double.infinity,
            height: AppControlSizes.input,
            child: AppDropdownTrigger(
              label: display,
              expand: true,
              enabled: enabled && items.isNotEmpty,
              tooltip: display,
            ),
          ),
        );
      },
    );
  }
}

class _SettingsNav extends StatelessWidget {
  const _SettingsNav({
    required this.section,
    required this.searching,
    required this.hasPractice,
    required this.searchController,
    required this.searchFocusNode,
    required this.onSearchChanged,
    required this.onSearchClear,
    required this.onSelect,
  });

  final SettingsSection section;
  final bool searching;
  final bool hasPractice;
  final TextEditingController searchController;
  final FocusNode searchFocusNode;
  final ValueChanged<String> onSearchChanged;
  final VoidCallback onSearchClear;
  final ValueChanged<SettingsSection> onSelect;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 16, 14, 12),
          child: Row(
            children: [
              const BrandMark(size: 32),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'English-learn',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: context.palette.ink,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      '本机设置',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: context.palette.muted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
          child: _SettingsSearchField(
            controller: searchController,
            focusNode: searchFocusNode,
            onChanged: onSearchChanged,
            onClear: onSearchClear,
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(10, 4, 10, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const _NavGroupHeader('应用'),
                for (final item in _appSections) ...[
                  _SettingsNavTile(
                    key: ValueKey('settings-nav-${item.name}'),
                    section: item,
                    selected: !searching && item == section,
                    onTap: () => onSelect(item),
                  ),
                  const SizedBox(height: 2),
                ],
                const SizedBox(height: 10),
                const _NavGroupHeader('服务与环境'),
                for (final item in _serviceSections) ...[
                  _SettingsNavTile(
                    key: ValueKey('settings-nav-${item.name}'),
                    section: item,
                    selected: !searching && item == section,
                    onTap: () => onSelect(item),
                  ),
                  const SizedBox(height: 2),
                ],
                const SizedBox(height: 10),
                const _NavGroupHeader('学习模块'),
                for (final item in _moduleSections)
                  if (hasPractice || item != SettingsSection.practice) ...[
                    _SettingsNavTile(
                      key: ValueKey('settings-nav-${item.name}'),
                      section: item,
                      selected: !searching && item == section,
                      onTap: () => onSelect(item),
                    ),
                    const SizedBox(height: 2),
                  ],
              ],
            ),
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: context.palette.cardBorder)),
          ),
          child: Wrap(
            spacing: 10,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const AppKeyCap('Ctrl+F', fontSize: 10),
                  const SizedBox(width: 4),
                  Text(
                    '搜索',
                    style: TextStyle(fontSize: 11, color: context.palette.muted),
                  ),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const AppKeyCap('Esc', fontSize: 10),
                  const SizedBox(width: 4),
                  Text(
                    '关闭',
                    style: TextStyle(fontSize: 11, color: context.palette.muted),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _NavGroupHeader extends StatelessWidget {
  const _NavGroupHeader(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 2, 10, 6),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
          color: context.palette.muted,
          letterSpacing: 0.3,
        ),
      ),
    );
  }
}

class _SettingsSearchField extends StatelessWidget {
  const _SettingsSearchField({
    required this.controller,
    required this.focusNode,
    required this.onChanged,
    required this.onClear,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    return AppSearchField(
      key: const ValueKey('settings-search-field'),
      controller: controller,
      focusNode: focusNode,
      hintText: '搜索设置…',
      clearTooltip: '清除搜索',
      clearButtonKey: const ValueKey('settings-search-clear'),
      semanticLabel: '搜索设置',
      backgroundColor: context.palette.isDark ? context.palette.bg : context.palette.panel,
      onChanged: onChanged,
      onClear: onClear,
    );
  }
}

class _SettingsNavTile extends StatefulWidget {
  const _SettingsNavTile({
    super.key,
    required this.section,
    required this.selected,
    required this.onTap,
  });

  final SettingsSection section;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_SettingsNavTile> createState() => _SettingsNavTileState();
}

class _SettingsNavTileState extends State<_SettingsNavTile> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: widget.selected,
      label: widget.section.label,
      child: TactilePress(
        pressedScale: 0.98,
        child: Material(
          color: widget.selected ? context.palette.navActive : Colors.transparent,
          borderRadius: BorderRadius.circular(9),
          child: InkWell(
            borderRadius: BorderRadius.circular(9),
            splashFactory: NoSplash.splashFactory,
            hoverColor: context.palette.hover.withValues(alpha: 0.72),
            highlightColor: context.palette.hover,
            onFocusChange: (f) {
              if (_focused != f) setState(() => _focused = f);
            },
            onTap: widget.onTap,
            child: DecoratedBox(
              position: DecorationPosition.foreground,
              decoration: _focused
                  ? BoxDecoration(
                      borderRadius: BorderRadius.circular(9),
                      border: Border.all(
                        color: context.palette.focusRing,
                        width: 2.0,
                      ),
                    )
                  : const BoxDecoration(),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 38),
                child: Stack(
                  alignment: Alignment.centerLeft,
                  children: [
                    AnimatedPositioned(
                      duration: const Duration(milliseconds: 160),
                      curve: Curves.easeOutCubic,
                      left: 0,
                      top: widget.selected ? 7 : 15,
                      bottom: widget.selected ? 7 : 15,
                      child: AnimatedOpacity(
                        duration: const Duration(milliseconds: 140),
                        opacity: widget.selected ? 1 : 0,
                        child: Container(
                          width: 3,
                          decoration: BoxDecoration(
                            color: context.palette.accent,
                            borderRadius: BorderRadius.circular(999),
                          ),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 8,
                      ),
                      child: Row(
                        children: [
                          Icon(
                            widget.section.icon,
                            size: 16,
                            color: widget.selected
                                ? context.palette.ink
                                : context.palette.inkSoft,
                          ),
                          const SizedBox(width: 9),
                          Expanded(
                            child: Text(
                              widget.section.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 13,
                                color: widget.selected
                                    ? context.palette.ink
                                    : context.palette.inkSoft,
                                fontWeight: widget.selected
                                    ? FontWeight.w600
                                    : FontWeight.w400,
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
      child: AppChoiceChip(
        label: label,
        selected: selected,
        onTap: onTap,
        compact: true,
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
    return SlidingSegmentedControl<StudyMode>(
      value: selected,
      compact: true,
      onChanged: onSelected,
      options: [
        for (final mode in StudyMode.values)
          SegmentedOption<StudyMode>(value: mode, label: mode.label),
      ],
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
      child: AppChoiceChip(
        label: label,
        selected: selected,
        onTap: onTap,
        showDot: false,
        compact: true,
      ),
    );
  }
}

class _ShortcutEntry {
  const _ShortcutEntry(this.keys, this.label, {this.chord = true});

  final List<String> keys;
  final String label;

  /// `true` 表示组合键（如 Ctrl + K），`false` 表示并列单键（如 ↑ / ↓）。
  final bool chord;
}

class _ShortcutGrid extends StatelessWidget {
  const _ShortcutGrid({required this.items});

  final List<_ShortcutEntry> items;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(14),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final twoCols = constraints.maxWidth >= 500;
          final cellWidth = twoCols
              ? (constraints.maxWidth - 10) / 2
              : constraints.maxWidth;
          return Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              for (final item in items)
                SizedBox(
                  width: cellWidth,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 9,
                    ),
                    decoration: BoxDecoration(
                      color: context.palette.logBg,
                      borderRadius: BorderRadius.circular(9),
                      border: Border.all(color: context.palette.cardBorder),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            item.label,
                            style: TextStyle(
                              fontSize: 12.5,
                              height: 1.35,
                              color: context.palette.inkSoft,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            for (var i = 0; i < item.keys.length; i++) ...[
                              if (i > 0)
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 2.5,
                                  ),
                                  child: Text(
                                    item.chord ? '+' : '/',
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w500,
                                      color: context.palette.muted,
                                    ),
                                  ),
                                ),
                              AppKeyCap(item.keys[i], fontSize: 10.5),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          );
        },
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

class _ThemeStyleTile extends StatefulWidget {
  const _ThemeStyleTile({
    required this.style,
    required this.selected,
    required this.onTap,
  });

  final AppThemeStyle style;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_ThemeStyleTile> createState() => _ThemeStyleTileState();
}

class _ThemeStyleTileState extends State<_ThemeStyleTile> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final style = widget.style;
    final selected = widget.selected;
    final preview = style.palette;
    final swatches = <Color>[
      preview.bg,
      preview.accent,
      preview.green,
      preview.highlight,
    ];
    return Semantics(
      button: true,
      selected: selected,
      label: '${style.label}，${style.isDark ? '暗色' : '亮色'}，${style.description}',
      child: TactilePress(
        pressedScale: 0.985,
        child: Material(
          key: ValueKey('theme-style-${style.name}'),
          color: selected ? context.palette.greenSoft : context.palette.panelTint,
          borderRadius: BorderRadius.circular(11),
          child: InkWell(
            borderRadius: BorderRadius.circular(11),
            splashFactory: NoSplash.splashFactory,
            hoverColor: context.palette.hover.withValues(alpha: 0.7),
            onFocusChange: (focused) {
              if (_focused != focused) setState(() => _focused = focused);
            },
            onTap: widget.onTap,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 140),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(11),
                border: Border.all(
                  color: _focused
                      ? context.palette.focusRing
                      : (selected ? context.palette.greenBorder : context.palette.border),
                  width: _focused ? 2.0 : (selected ? 1.5 : 1.0),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _ThemeStylePreview(palette: preview, height: 66),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: Row(
                          children: [
                            Flexible(
                              child: Text(
                                style.label,
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600,
                                  color: selected
                                      ? context.palette.greenDeep
                                      : context.palette.ink,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 1.5,
                              ),
                              decoration: BoxDecoration(
                                color: context.palette.panel,
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(color: context.palette.cardBorder),
                              ),
                              child: Text(
                                style.isDark ? '暗色' : '亮色',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: context.palette.muted,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                      if (selected)
                        Icon(
                          Icons.check_circle_rounded,
                          size: 16,
                          color: context.palette.greenDeep,
                        )
                      else
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            for (var i = 0; i < swatches.length; i++) ...[
                              if (i > 0) const SizedBox(width: 3),
                              Container(
                                width: 9,
                                height: 9,
                                decoration: BoxDecoration(
                                  color: swatches[i],
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: context.palette.border.withValues(
                                      alpha: 0.9,
                                    ),
                                    width: 0.7,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                    ],
                  ),
                  const SizedBox(height: 5),
                  Text(
                    style.description,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.45,
                      color: context.palette.muted,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ThemeStylePreview extends StatelessWidget {
  const _ThemeStylePreview({required this.palette, this.height = 54});

  final AppPalette palette;
  final double height;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        color: palette.bg,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: palette.border),
      ),
      child: Row(
        children: [
          Container(
            width: 30,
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
                  width: 16,
                  decoration: BoxDecoration(
                    color: palette.muted.withValues(alpha: 0.45),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(height: 3),
                Container(
                  height: 4,
                  width: 20,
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
                      Flexible(
                        child: Container(
                          width: 24,
                          height: 5,
                          decoration: BoxDecoration(
                            color: palette.ink.withValues(alpha: 0.78),
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Container(
                        width: 12,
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

class _AiUsageSummaryCard extends StatelessWidget {
  const _AiUsageSummaryCard();

  static String _formatTokens(int value) {
    if (value >= 1000000) {
      return '${(value / 1000000).toStringAsFixed(2)}M';
    }
    if (value >= 1000) {
      return '${(value / 1000).toStringAsFixed(1)}K';
    }
    return '$value';
  }

  @override
  Widget build(BuildContext context) {
    AiUsageStore? store;
    try {
      store = context.watch<AiUsageStore>();
    } catch (_) {
      return const SizedBox.shrink();
    }
    final snapshot = store.snapshot;
    final today = snapshot.todayFor(DateTime.now());
    final total = snapshot.total;
    final hasEstimate = total.estimatedRequestCount > 0;

    return SettingsGroupCard(
      icon: Icons.data_usage_outlined,
      title: '本机 AI 用量统计',
      subtitle: hasEstimate
          ? '记录本机发起的阅读与真题 AI 请求（流式接口未返回 usage 时按字符数估算）'
          : '记录本机发起的阅读与真题 AI 请求与 Token 消耗（仅保存在本机）',
      trailing: AppButton(
        key: const ValueKey('ai-usage-reset'),
        label: '清零统计',
        icon: Icons.restart_alt,
        variant: AppButtonVariant.ghost,
        size: AppButtonSize.compact,
        onPressed: total.requestCount == 0 ? null : () => store?.reset(),
      ),
      children: [
        Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Wrap(
            spacing: 24,
            runSpacing: 10,
            children: [
              _UsageMetricTile(
                label: '今日请求',
                value: '${today.requestCount} 次',
              ),
              _UsageMetricTile(
                label: '今日 Token',
                value: _formatTokens(today.totalTokens),
              ),
              _UsageMetricTile(
                label: '累计请求',
                value: '${total.requestCount} 次',
              ),
              _UsageMetricTile(
                label: '累计 Token',
                value: _formatTokens(total.totalTokens),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _UsageMetricTile extends StatelessWidget {
  const _UsageMetricTile({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          value,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: context.palette.ink,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: TextStyle(fontSize: 11.5, color: context.palette.muted),
        ),
      ],
    );
  }
}
