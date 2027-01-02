import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';

import '../generation_launcher.dart';
import '../generation_models.dart';
import '../models.dart';
import '../podcast/podcast_controller.dart';
import '../podcast/podcast_models.dart';
import '../podcast/podcast_service.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../utils.dart';
import 'ui_primitives.dart';
import 'episode_picker_dialog.dart';

final RegExp _biliPattern = RegExp(
  r'(bilibili\.com|b23\.tv|BV[0-9A-Za-z]{10})',
  caseSensitive: false,
);
final RegExp _localPathPattern = RegExp(r'^(?:[A-Za-z]:[\\/]|\\\\)');

/// 去除 Windows「复制文件地址」自带的首尾成对引号。
String stripMatchingQuotes(String raw) {
  final trimmed = raw.trim();
  if (trimmed.length >= 2 &&
      trimmed[0] == trimmed[trimmed.length - 1] &&
      (trimmed[0] == '"' || trimmed[0] == "'")) {
    return trimmed.substring(1, trimmed.length - 1).trim();
  }
  return trimmed;
}

/// 判断输入文本是否包含 B 站视频链接或 BV 号。
bool isBilibiliInput(String text) {
  final trimmed = text.trim();
  if (trimmed.isEmpty || looksLikeLocalMediaPath(trimmed)) return false;
  return _biliPattern.hasMatch(trimmed);
}

/// 判断输入文本是否为本机文件路径（如 `D:\clip.mp4` 或 `"D:\clip.mp4"`）。
bool looksLikeLocalMediaPath(String text) {
  final cleaned = stripMatchingQuotes(text);
  return _localPathPattern.hasMatch(cleaned);
}

class ComposerArea extends StatelessWidget {
  const ComposerArea({
    super.key,
    this.onPickLocalFile,
    this.onListEpisodes,
    this.suppressTaskOverlay = false,
  });

  final Future<XFile?> Function()? onPickLocalFile;
  final Future<ProbeEpisodesResult> Function(String url)? onListEpisodes;
  final bool suppressTaskOverlay;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 820),
      child: _Composer(
        onPickLocalFile: onPickLocalFile,
        onListEpisodes: onListEpisodes,
      ),
    );
  }
}

class _Composer extends StatefulWidget {
  const _Composer({this.onPickLocalFile, this.onListEpisodes});

  final Future<XFile?> Function()? onPickLocalFile;
  final Future<ProbeEpisodesResult> Function(String url)? onListEpisodes;

  @override
  State<_Composer> createState() => _ComposerState();
}

class _ComposerState extends State<_Composer> {
  final TextEditingController _controller = TextEditingController();
  final TextEditingController _pageController = TextEditingController();
  final FocusNode _urlFocusNode = FocusNode();
  AppState? _app;
  bool _urlFocused = false;
  String? _lastAutoPage;
  final List<XFile> _localFiles = <XFile>[];
  bool _probing = false;

  XFile? get _localFile => _localFiles.isEmpty ? null : _localFiles.first;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onTextChanged);
    _urlFocusNode.addListener(_onUrlFocusChanged);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final app = Provider.of<AppState>(context, listen: false);
    if (!identical(_app, app)) {
      _app?.removeListener(_consumeDroppedMediaIfAny);
      _app = app;
      app.addListener(_consumeDroppedMediaIfAny);
      _consumeDroppedMediaIfAny();
    }
  }

  void _consumeDroppedMediaIfAny() {
    final app = _app;
    if (app == null || !mounted) return;
    final droppedPaths = app.takeAllPendingDroppedMediaPaths();
    if (droppedPaths.isEmpty) return;

    // 已有任务在运行时直接把拖入文件追加进串行队列，避免被 TaskPanel 遮挡看不到输入框。
    if (app.phase == TaskPhase.running) {
      final now = DateTime.now();
      final tasks = <QueuedGenerationTask>[
        for (var i = 0; i < droppedPaths.length; i++)
          QueuedGenerationTask(
            id: 'drop-${now.microsecondsSinceEpoch}-$i',
            url: droppedPaths[i],
            isLocal: true,
            title: p.basename(droppedPaths[i]),
            skipTranslate: app.skipTranslate,
            withPhone: app.withPhone,
            enqueuedAt: now,
          ),
      ];
      app.enqueueTasks(tasks).then((added) {
        if (!mounted || added <= 0) return;
        ScaffoldMessenger.maybeOf(context)
          ?..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text('已将 $added 个拖入的音视频加入生成队列'),
              behavior: SnackBarBehavior.floating,
              duration: const Duration(seconds: 3),
            ),
          );
      });
      return;
    }

    _controller.clear();
    _lastAutoPage = null;
    _pageController.clear();
    setState(() {
      final existing = _localFiles.map((f) => f.path).toSet();
      for (final path in droppedPaths) {
        if (existing.add(path)) {
          _localFiles.add(XFile(path, name: p.basename(path)));
        }
      }
    });
  }

  void _onUrlFocusChanged() {
    if (_urlFocused != _urlFocusNode.hasFocus) {
      setState(() => _urlFocused = _urlFocusNode.hasFocus);
    }
  }

  void _onTextChanged() {
    if (_controller.text.trim().isNotEmpty && _localFiles.isNotEmpty) {
      _localFiles.clear();
    }
    final bili = isBilibiliInput(_controller.text);
    final match = bili
        ? RegExp(r'[?&]p=(\d+)').firstMatch(_controller.text)
        : null;
    final currentPage = _pageController.text.trim();
    if (currentPage.isEmpty || currentPage == _lastAutoPage) {
      if (match != null) {
        final next = match.group(1)!;
        _lastAutoPage = next;
        _pageController.text = next;
      } else if (_lastAutoPage != null && currentPage == _lastAutoPage) {
        _lastAutoPage = null;
        _pageController.clear();
      }
    }
    setState(() {});
  }

  @override
  void dispose() {
    _app?.removeListener(_consumeDroppedMediaIfAny);
    _urlFocusNode
      ..removeListener(_onUrlFocusChanged)
      ..dispose();
    _controller
      ..removeListener(_onTextChanged)
      ..dispose();
    _pageController.dispose();
    super.dispose();
  }

  bool get _showPageField =>
      _localFile == null && isBilibiliInput(_controller.text);

  int? get _page {
    if (!_showPageField) return null;
    final text = _pageController.text.trim();
    if (text.isEmpty) return null;
    final value = int.tryParse(text);
    return value != null && value > 0 ? value : null;
  }

  bool get _pageManuallyEdited {
    if (!_showPageField) return false;
    final text = _pageController.text.trim();
    return text.isNotEmpty && text != _lastAutoPage;
  }

  bool get _pageValid =>
      !_showPageField || _pageController.text.trim().isEmpty || _page != null;

  bool get _canSend =>
      !_probing &&
      (_localFile != null || _controller.text.trim().isNotEmpty) &&
      _pageValid;

  PodcastController? _maybePodcastController() {
    try {
      return context.read<PodcastController>();
    } catch (_) {
      return null;
    }
  }

  void _clearUrlInput() {
    if (!mounted) return;
    _controller.clear();
    _lastAutoPage = null;
    _pageController.clear();
  }

  Future<void> _send() async {
    if (!_canSend) return;
    final app = context.read<AppState>();
    final podcast = _maybePodcastController();
    podcast?.stopPreview();

    if (_localFiles.length > 1) {
      final requests = [
        for (final file in _localFiles)
          GenerationRequest(
            url: file.path,
            isLocal: true,
            title: file.name.isNotEmpty ? file.name : p.basename(file.path),
          ),
      ];
      final queued = await launchBatchGeneration(context, requests: requests);
      if (queued > 0 && mounted) {
        setState(_localFiles.clear);
      }
      return;
    }
    final local = _localFile;
    if (local != null) {
      final launched = await launchGeneration(
        context,
        request: GenerationRequest(
          url: local.path,
          isLocal: true,
          title: local.name.isNotEmpty ? local.name : p.basename(local.path),
        ),
      );
      if (launched && mounted) {
        setState(_localFiles.clear);
      }
      return;
    }
    final raw = _controller.text.trim();
    if (looksLikeLocalMediaPath(raw)) {
      final launched = await launchGeneration(
        context,
        request: GenerationRequest(
          url: stripMatchingQuotes(raw),
          isLocal: true,
          title: p.basename(stripMatchingQuotes(raw)),
        ),
      );
      if (launched) _clearUrlInput();
      return;
    }

    if (_pageManuallyEdited) {
      final launched = await launchGeneration(
        context,
        request: GenerationRequest(url: raw, page: _page),
      );
      if (launched) _clearUrlInput();
      return;
    }

    final prober = widget.onListEpisodes ?? podcast?.service.listEpisodes;
    if (prober == null) {
      final launched = await launchGeneration(
        context,
        request: GenerationRequest(url: raw, page: _page),
      );
      if (launched) _clearUrlInput();
      return;
    }

    setState(() => _probing = true);
    ProbeEpisodesResult? result;
    try {
      result = await prober(raw);
    } on PodcastServiceException catch (error) {
      if (!mounted) return;
      setState(() => _probing = false);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(error.message),
            duration: const Duration(seconds: 4),
            behavior: SnackBarBehavior.floating,
          ),
        );
      return;
    } catch (_) {
      // 探测异常且非明确业务错误时回退到原有正式生成流程。
      result = null;
    } finally {
      if (mounted && _probing) {
        setState(() => _probing = false);
      }
    }

    if (!mounted) return;
    if (result == null || result.episodes.isEmpty) {
      final launched = await launchGeneration(
        context,
        request: GenerationRequest(url: raw, page: _page),
      );
      if (launched) _clearUrlInput();
      return;
    }

    if (result.episodes.length == 1) {
      final only = result.episodes.first;
      final bool launched;
      if (only.isDirectAudio && only.audioUrl.isNotEmpty) {
        launched = await launchGeneration(
          context,
          request: GenerationRequest(
            url: only.audioUrl,
            directAudio: true,
            title: only.title,
            series: only.series.isNotEmpty ? only.series : result.title,
            feedUrl: only.feedUrl,
            guid: only.guid,
            durationSeconds: only.durationSeconds,
          ),
        );
      } else {
        launched = await launchGeneration(
          context,
          request: GenerationRequest(
            url: only.url.isNotEmpty ? only.url : raw,
            page: only.page ?? _page,
            title: only.title,
            durationSeconds: only.durationSeconds,
          ),
        );
      }
      if (launched) _clearUrlInput();
      return;
    }

    final picked = await showEpisodePickerDialog(
      context,
      result: result,
      app: app,
    );
    if (picked == null || !mounted) return;
    if (picked.isBatch) {
      final requests = <GenerationRequest>[
        for (final item in picked.items)
          if (item.isDirectAudio && item.audioUrl.isNotEmpty)
            GenerationRequest(
              url: item.audioUrl,
              directAudio: true,
              title: item.title,
              series: item.series.isNotEmpty ? item.series : result.title,
              feedUrl: item.feedUrl,
              guid: item.guid,
              durationSeconds: item.durationSeconds,
            )
          else
            GenerationRequest(
              url: item.url.isNotEmpty ? item.url : raw,
              page: item.page,
              title: item.title,
              durationSeconds: item.durationSeconds,
            ),
      ];
      final queued = await launchBatchGeneration(context, requests: requests);
      if (queued > 0) _clearUrlInput();
      return;
    }

    if (!picked.regenerate && picked.existingEpisode != null) {
      _clearUrlInput();
      app.openEpisode(picked.existingEpisode!);
      return;
    }

    final item = picked.item;
    final bool launched;
    if (item.isDirectAudio && item.audioUrl.isNotEmpty) {
      launched = await launchGeneration(
        context,
        request: GenerationRequest(
          url: item.audioUrl,
          directAudio: true,
          title: item.title,
          series: item.series.isNotEmpty ? item.series : result.title,
          feedUrl: item.feedUrl,
          guid: item.guid,
          durationSeconds: item.durationSeconds,
        ),
        forceRegenerate: picked.regenerate,
      );
    } else {
      launched = await launchGeneration(
        context,
        request: GenerationRequest(
          url: item.url.isNotEmpty ? item.url : raw,
          page: item.page,
          title: item.title,
          durationSeconds: item.durationSeconds,
        ),
        forceRegenerate: picked.regenerate,
      );
    }
    if (launched) _clearUrlInput();
  }

  static const _mediaTypes = XTypeGroup(
    label: '音频或视频',
    extensions: [
      'mp3',
      'm4a',
      'aac',
      'wav',
      'flac',
      'ogg',
      'opus',
      'mp4',
      'mkv',
      'mov',
      'webm',
      'avi',
      'flv',
    ],
  );

  Future<void> _pickFile() async {
    try {
      final picker = widget.onPickLocalFile;
      if (picker != null) {
        final file = await picker();
        if (file == null || !mounted) return;
        _controller.clear();
        _lastAutoPage = null;
        _pageController.clear();
        setState(() {
          _localFiles
            ..clear()
            ..add(file);
        });
        return;
      }
      final files = await openFiles(acceptedTypeGroups: const [_mediaTypes]);
      if (files.isEmpty || !mounted) return;
      _controller.clear();
      _lastAutoPage = null;
      _pageController.clear();
      setState(() {
        _localFiles
          ..clear()
          ..addAll(files);
      });
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text('无法打开文件选择器：$error'),
            duration: const Duration(seconds: 3),
            behavior: SnackBarBehavior.floating,
          ),
        );
    }
  }

  void _clearLocalFile() {
    setState(_localFiles.clear);
  }

  void _removeLocalFileAt(int index) {
    if (index < 0 || index >= _localFiles.length) return;
    setState(() => _localFiles.removeAt(index));
  }

  @override
  Widget build(BuildContext context) {
    final local = _localFile;
    final disableAnimations =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    return AnimatedContainer(
      duration: disableAnimations
          ? Duration.zero
          : const Duration(milliseconds: 140),
      decoration: BoxDecoration(
        color: context.palette.panel,
        borderRadius: BorderRadius.circular(AppRadii.dialog),
        border: Border.all(
          color: _urlFocused ? context.palette.focusRing : context.palette.border,
          width: _urlFocused ? 2.0 : 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: _urlFocused
                ? context.palette.focusRing.withValues(alpha: 0.14)
                : const Color(0x0A000000),
            blurRadius: _urlFocused ? 14 : 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      padding: const EdgeInsets.fromLTRB(14, 6, 12, 10),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_localFiles.length == 1)
            Padding(
              padding: const EdgeInsets.only(top: 6, bottom: 2),
              child: Align(
                alignment: Alignment.centerLeft,
                child: _LocalFileChip(
                  fileName: local!.name.isNotEmpty
                      ? local.name
                      : p.basename(local.path),
                  fullPath: local.path,
                  onClear: _clearLocalFile,
                ),
              ),
            )
          else if (_localFiles.length > 1)
            Padding(
              padding: const EdgeInsets.only(top: 6, bottom: 2),
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Container(
                    key: const ValueKey('composer-batch-count-badge'),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: context.palette.panelTint,
                      borderRadius: BorderRadius.circular(AppRadii.sm),
                      border: Border.all(color: context.palette.border),
                    ),
                    child: Text(
                      '批量 ${_localFiles.length} 个文件',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: context.palette.greenDeep,
                      ),
                    ),
                  ),
                  for (var i = 0; i < _localFiles.length; i++)
                    _LocalFileChip(
                      chipKey: i == 0
                          ? const ValueKey('composer-local-file-chip')
                          : ValueKey('composer-local-file-chip-$i'),
                      clearKey: i == 0
                          ? const ValueKey('composer-local-file-clear')
                          : ValueKey('composer-local-file-clear-$i'),
                      fileName: _localFiles[i].name.isNotEmpty
                          ? _localFiles[i].name
                          : p.basename(_localFiles[i].path),
                      fullPath: _localFiles[i].path,
                      onClear: () => _removeLocalFileAt(i),
                    ),
                  AppButton(
                    label: '清空',
                    variant: AppButtonVariant.ghost,
                    size: AppButtonSize.compact,
                    onPressed: _clearLocalFile,
                  ),
                ],
              ),
            ),
          Focus(
            skipTraversal: true,
            onKeyEvent: (_, event) {
              if (event is! KeyDownEvent) return KeyEventResult.ignored;
              final kb = HardwareKeyboard.instance;
              final primary = kb.isControlPressed || kb.isMetaPressed;
              if (primary &&
                  !kb.isAltPressed &&
                  !kb.isShiftPressed &&
                  (event.logicalKey == LogicalKeyboardKey.enter ||
                      event.logicalKey == LogicalKeyboardKey.numpadEnter)) {
                if (_canSend) {
                  _send();
                  return KeyEventResult.handled;
                }
              }
              return KeyEventResult.ignored;
            },
            child: TextField(
              key: const ValueKey('composer-url-field'),
              focusNode: _urlFocusNode,
              controller: _controller,
              textInputAction: TextInputAction.done,
              style: TextStyle(fontSize: 14.5, color: context.palette.ink),
              decoration: InputDecoration(
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(vertical: 11),
                hintText: _localFiles.length > 1
                    ? '已选择 ${_localFiles.length} 个本地音视频，点「开始生成」自动按序批量生成…'
                    : local != null
                    ? '已选择本地音视频，按 Ctrl+Enter 或点「开始生成」，或输入链接替换…'
                    : '粘贴视频链接 / 分享文案，拖入本地音视频，或点左下角「+」选择…',
                hintStyle: TextStyle(fontSize: 14, color: context.palette.muted),
              ),
            ),
          ),
          const SizedBox(height: 2),
          LayoutBuilder(
            builder: (context, constraints) {
              final compact = constraints.maxWidth < 760;
              return Row(
                children: [
                  _buildFilePicker(),
                  const SizedBox(width: 8),
                  const _OptionsChip(),
                  if (_showPageField) ...[
                    const SizedBox(width: 8),
                    _PageField(
                      controller: _pageController,
                      valid: _pageValid,
                      onChanged: (_) => setState(() {}),
                    ),
                  ],
                  const SizedBox(width: 8),
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: _ModelChip(compact: compact),
                    ),
                  ),
                  const SizedBox(width: 8),
                  _GenerateButton(
                    enabled: _canSend,
                    loading: _probing,
                    onTap: _send,
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildFilePicker() {
    return AppIconButton(
      key: const ValueKey('composer-pick-file-button'),
      icon: Icons.add,
      tooltip: '导入本地音视频',
      semanticLabel: '导入本地音视频',
      size: AppControlSizes.iconButtonCompact,
      iconSize: 16,
      bordered: true,
      active: _localFile != null,
      onPressed: _pickFile,
    );
  }
}

class _LocalFileChip extends StatelessWidget {
  const _LocalFileChip({
    required this.fileName,
    required this.fullPath,
    required this.onClear,
    this.chipKey = const ValueKey('composer-local-file-chip'),
    this.clearKey = const ValueKey('composer-local-file-clear'),
  });

  final String fileName;
  final String fullPath;
  final VoidCallback onClear;
  final Key chipKey;
  final Key clearKey;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: fullPath,
      child: Container(
        key: chipKey,
        padding: const EdgeInsets.fromLTRB(10, 3, 4, 3),
        decoration: BoxDecoration(
          color: context.palette.greenSoft,
          borderRadius: BorderRadius.circular(AppRadii.sm),
          border: Border.all(color: context.palette.greenBorder),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.audio_file_outlined,
              size: 14.5,
              color: context.palette.greenDeep,
            ),
            const SizedBox(width: 6),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Text(
                fileName,
                maxLines: 1,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                  color: context.palette.ink,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 4),
            AppIconButton(
              key: clearKey,
              icon: Icons.close,
              size: 28,
              iconSize: 14,
              tooltip: '移除本地文件',
              semanticLabel: '移除已选本地文件',
              iconColor: context.palette.inkSoft,
              onPressed: onClear,
            ),
          ],
        ),
      ),
    );
  }
}

class _PageField extends StatefulWidget {
  const _PageField({
    required this.controller,
    required this.valid,
    required this.onChanged,
  });

  final TextEditingController controller;
  final bool valid;
  final ValueChanged<String> onChanged;

  @override
  State<_PageField> createState() => _PageFieldState();
}

class _PageFieldState extends State<_PageField> {
  final FocusNode _focusNode = FocusNode();
  bool _focused = false;
  bool _hovered = false;

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_onFocusChange);
  }

  @override
  void dispose() {
    _focusNode
      ..removeListener(_onFocusChange)
      ..dispose();
    super.dispose();
  }

  void _onFocusChange() {
    if (_focused != _focusNode.hasFocus) {
      setState(() => _focused = _focusNode.hasFocus);
    }
  }

  @override
  Widget build(BuildContext context) {
    final disableAnimations =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final Color borderColor;
    final double borderWidth;
    if (!widget.valid) {
      borderColor = context.palette.danger;
      borderWidth = _focused ? 2.0 : 1.0;
    } else if (_focused) {
      borderColor = context.palette.focusRing;
      borderWidth = 2.0;
    } else if (_hovered) {
      borderColor = context.palette.borderStrong;
      borderWidth = 1.0;
    } else {
      borderColor = context.palette.border;
      borderWidth = 1.0;
    }

    return Tooltip(
      message: '分P（第几集），留空表示第 1 集',
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: AnimatedContainer(
          duration: disableAnimations
              ? Duration.zero
              : const Duration(milliseconds: 120),
          height: AppControlSizes.buttonCompact,
          padding: const EdgeInsets.symmetric(horizontal: 9),
          decoration: BoxDecoration(
            color: context.palette.panel,
            borderRadius: BorderRadius.circular(AppRadii.sm),
            border: Border.all(color: borderColor, width: borderWidth),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Text(
                '第',
                style: TextStyle(
                  fontSize: 12.5,
                  height: 1.2,
                  color: context.palette.inkSoft,
                ),
              ),
              const SizedBox(width: 4),
              SizedBox(
                width: 30,
                child: Center(
                  child: TextField(
                    key: const ValueKey('page-number-field'),
                    focusNode: _focusNode,
                    controller: widget.controller,
                    onChanged: widget.onChanged,
                    textAlign: TextAlign.center,
                    textAlignVertical: TextAlignVertical.center,
                    keyboardType: TextInputType.number,
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(3),
                    ],
                    style: TextStyle(
                      fontSize: 12.5,
                      height: 1.2,
                      color: widget.valid ? context.palette.ink : context.palette.danger,
                    ),
                    decoration: InputDecoration(
                      isDense: true,
                      isCollapsed: true,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      hintText: '1',
                      hintStyle: TextStyle(
                        fontSize: 12.5,
                        height: 1.2,
                        color: context.palette.muted,
                      ),
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              Text(
                '集',
                style: TextStyle(
                  fontSize: 12.5,
                  height: 1.2,
                  color: context.palette.inkSoft,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _OptionsChip extends StatefulWidget {
  const _OptionsChip();

  @override
  State<_OptionsChip> createState() => _OptionsChipState();
}

class _OptionsChipState extends State<_OptionsChip> {
  final LayerLink _link = LayerLink();
  OverlayEntry? _entry;
  bool _open = false;
  bool _hovered = false;
  bool _pressed = false;
  bool _focused = false;

  @override
  void dispose() {
    _entry?.remove();
    _entry = null;
    super.dispose();
  }

  void _toggle() {
    if (_open) {
      _closeMenu();
    } else {
      _openMenu();
    }
  }

  void _openMenu() {
    final overlay = Overlay.of(context, rootOverlay: true);
    final entry = OverlayEntry(
      builder: (context) {
        return Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: _closeMenu,
              ),
            ),
            CompositedTransformFollower(
              link: _link,
              showWhenUnlinked: false,
              targetAnchor: Alignment.topLeft,
              followerAnchor: Alignment.bottomLeft,
              offset: const Offset(0, -8),
              child: _OptionsMenu(onClose: _closeMenu),
            ),
          ],
        );
      },
    );
    _entry = entry;
    overlay.insert(entry);
    setState(() => _open = true);
  }

  void _closeMenu() {
    final entry = _entry;
    if (entry == null) return;
    _entry = null;
    entry.remove();
    if (mounted) setState(() => _open = false);
  }

  @override
  Widget build(BuildContext context) {
    final disableAnimations =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final bg = _open
        ? context.palette.navActive
        : (_pressed
              ? context.palette.hover
              : (_hovered
                    ? context.palette.hover.withValues(alpha: 0.85)
                    : context.palette.panelTint));
    final borderColor = _focused
        ? context.palette.focusRing
        : (_open || _hovered || _pressed
              ? context.palette.borderStrong
              : context.palette.border);
    final fg = (_open || _hovered || _pressed)
        ? context.palette.ink
        : context.palette.inkSoft;

    return CompositedTransformTarget(
      link: _link,
      child: Semantics(
        button: true,
        expanded: _open,
        label: '生成选项',
        child: Tooltip(
          message: '生成选项',
          child: TactilePress(
            pressedScale: 0.96,
            child: Material(
              color: Colors.transparent,
              shape: const StadiumBorder(),
              child: InkWell(
                customBorder: const StadiumBorder(),
                splashFactory: NoSplash.splashFactory,
                hoverColor: Colors.transparent,
                highlightColor: Colors.transparent,
                mouseCursor: SystemMouseCursors.click,
                onHover: (h) {
                  if (_hovered != h) setState(() => _hovered = h);
                },
                onHighlightChanged: (p) {
                  if (_pressed != p) setState(() => _pressed = p);
                },
                onFocusChange: (f) {
                  if (_focused != f) setState(() => _focused = f);
                },
                onTap: _toggle,
                child: AnimatedContainer(
                  key: const ValueKey('composer-options-chip'),
                  duration: disableAnimations
                      ? Duration.zero
                      : const Duration(milliseconds: 140),
                  height: AppControlSizes.buttonCompact,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    color: bg,
                    borderRadius: BorderRadius.circular(AppRadii.pill),
                    border: Border.all(
                      color: borderColor,
                      width: _focused ? 2.0 : 1.0,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '生成选项',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w500,
                          color: fg,
                        ),
                      ),
                      const SizedBox(width: 4),
                      AnimatedRotation(
                        turns: _open ? 0.5 : 0,
                        duration: disableAnimations
                            ? Duration.zero
                            : const Duration(milliseconds: 140),
                        child: Icon(
                          Icons.expand_more,
                          size: 14.5,
                          color: context.palette.muted,
                        ),
                      ),
                    ],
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

class _OptionsMenu extends StatelessWidget {
  const _OptionsMenu({required this.onClose});

  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    return Container(
      key: const ValueKey('composer-options-menu'),
      width: 272,
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: context.palette.panel,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: context.palette.border),
        boxShadow: const [
          BoxShadow(
            color: Color(0x16000000),
            blurRadius: 20,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _OptionRow(
            label: '跳过翻译（只出英文）',
            description: '不调用翻译接口，生成更快',
            checked: app.skipTranslate,
            onTap: () {
              app.setSkipTranslate(!app.skipTranslate);
              onClose();
            },
          ),
          const SizedBox(height: 2),
          _OptionRow(
            label: '同时生成手机版单页',
            description: '单个 HTML 文件，内置音频',
            checked: app.withPhone,
            onTap: () {
              app.setWithPhone(!app.withPhone);
              onClose();
            },
          ),
        ],
      ),
    );
  }
}

class _OptionRow extends StatelessWidget {
  const _OptionRow({
    required this.label,
    required this.description,
    required this.checked,
    required this.onTap,
  });

  final String label;
  final String description;
  final bool checked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        hoverColor: context.palette.hover,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
          child: Row(
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 140),
                width: 17,
                height: 17,
                decoration: BoxDecoration(
                  color: checked ? context.palette.greenSoft : context.palette.panel,
                  borderRadius: BorderRadius.circular(5),
                  border: Border.all(
                    color: checked ? context.palette.greenBorder : context.palette.border,
                  ),
                ),
                alignment: Alignment.center,
                child: checked
                    ? Icon(
                        Icons.check,
                        size: 11,
                        color: context.palette.greenDeep,
                      )
                    : null,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.35,
                        color: checked ? context.palette.ink : context.palette.inkSoft,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      description,
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.35,
                        color: context.palette.muted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ModelChip extends StatefulWidget {
  const _ModelChip({required this.compact});

  final bool compact;

  @override
  State<_ModelChip> createState() => _ModelChipState();
}

class _ModelChipState extends State<_ModelChip> {
  OverlayEntry? _entry;
  bool _open = false;
  bool _hovered = false;
  bool _pressed = false;
  bool _focused = false;

  @override
  void dispose() {
    _entry?.remove();
    _entry = null;
    super.dispose();
  }

  void _toggle() {
    if (_open) {
      _closeMenu();
    } else {
      _openMenu();
    }
  }

  void _openMenu() {
    final overlay = Overlay.of(context, rootOverlay: true);
    final overlayBox = overlay.context.findRenderObject();
    final chipBox = context.findRenderObject();
    if (overlayBox is! RenderBox || chipBox is! RenderBox) return;
    final chipTopRight = chipBox.localToGlobal(
      Offset(chipBox.size.width, 0),
      ancestor: overlayBox,
    );
    final entry = OverlayEntry(
      builder: (_) {
        return Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: _closeMenu,
              ),
            ),
            Positioned(
              right: overlayBox.size.width - chipTopRight.dx,
              bottom: overlayBox.size.height - chipTopRight.dy + 8,
              child: _ModelMenu(
                onSwitchProvider: _switchProvider,
                onSwitchWhisper: _switchWhisper,
                onAddModel: () {
                  _closeMenu();
                  context.read<AppState>().openAiModelSettings(
                    addProvider: true,
                  );
                },
              ),
            ),
          ],
        );
      },
    );
    _entry = entry;
    overlay.insert(entry);
    setState(() => _open = true);
  }

  void _closeMenu() {
    final entry = _entry;
    if (entry == null) return;
    _entry = null;
    entry.remove();
    if (mounted) setState(() => _open = false);
  }

  Future<void> _switchProvider(String id) async {
    _closeMenu();
    final error = await context.read<AppState>().setActiveAiProvider(id);
    if (error != null) _showError(error);
  }

  Future<void> _switchWhisper(String model) async {
    _closeMenu();
    final error = await context.read<AppState>().setWhisperModel(model);
    if (error != null) _showError(error);
  }

  void _showError(String error) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('切换模型失败：${ellipsize(error, 120)}'),
          duration: const Duration(seconds: 4),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final app = context.read<AppState>();
    final models = context.select((AppState state) => state.aiModels);
    final provider = models?.activeProvider;
    final whisper = models?.whisperModel ?? app.config.whisperModel;
    final chat =
        provider?.model ?? (models == null ? app.config.chatModel : '未配置翻译服务');
    final providerName = provider?.name;
    final fullChat = providerName != null && providerName.isNotEmpty
        ? '$providerName ($chat)'
        : chat;
    final label = 'Whisper $whisper · $chat';
    final tooltipMessage = 'Whisper $whisper · $fullChat\n点击切换翻译或转写模型';
    final disableAnimations =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;

    final bg = _open
        ? context.palette.navActive
        : (_pressed
              ? context.palette.hover
              : (_hovered
                    ? context.palette.hover.withValues(alpha: 0.72)
                    : Colors.transparent));
    final borderColor = _focused
        ? context.palette.focusRing
        : (_open
              ? context.palette.borderStrong
              : ((_hovered || _pressed)
                    ? context.palette.border
                    : Colors.transparent));
    final fg = (_open || _hovered || _pressed)
        ? context.palette.ink
        : context.palette.inkSoft;

    return Semantics(
      button: true,
      expanded: _open,
      label: '切换模型：Whisper $whisper · $fullChat',
      child: Tooltip(
        message: tooltipMessage,
        child: TactilePress(
          pressedScale: 0.96,
          child: Material(
            color: Colors.transparent,
            shape: const StadiumBorder(),
            child: InkWell(
              customBorder: const StadiumBorder(),
              splashFactory: NoSplash.splashFactory,
              hoverColor: Colors.transparent,
              highlightColor: Colors.transparent,
              mouseCursor: SystemMouseCursors.click,
              onHover: (h) {
                if (_hovered != h) setState(() => _hovered = h);
              },
              onHighlightChanged: (p) {
                if (_pressed != p) setState(() => _pressed = p);
              },
              onFocusChange: (f) {
                if (_focused != f) setState(() => _focused = f);
              },
              onTap: _toggle,
              child: AnimatedContainer(
                key: const ValueKey('composer-model-chip'),
                duration: disableAnimations
                    ? Duration.zero
                    : const Duration(milliseconds: 140),
                height: AppControlSizes.buttonCompact,
                padding: EdgeInsets.symmetric(
                  horizontal: widget.compact ? 9 : 10,
                ),
                decoration: BoxDecoration(
                  color: bg,
                  borderRadius: BorderRadius.circular(AppRadii.pill),
                  border: Border.all(
                    color: borderColor,
                    width: _focused ? 2.0 : 1.0,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 16,
                      height: 16,
                      decoration: BoxDecoration(
                        color: context.palette.greenSoft,
                        shape: BoxShape.circle,
                      ),
                      alignment: Alignment.center,
                      child: Icon(
                        Icons.graphic_eq,
                        size: 11,
                        color: context.palette.greenDeep,
                      ),
                    ),
                    if (!widget.compact) ...[
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 12.5, color: fg),
                        ),
                      ),
                      const SizedBox(width: 2),
                      AnimatedRotation(
                        turns: _open ? 0.5 : 0,
                        duration: disableAnimations
                            ? Duration.zero
                            : const Duration(milliseconds: 140),
                        child: Icon(
                          Icons.expand_more,
                          size: 14,
                          color: context.palette.muted,
                        ),
                      ),
                    ],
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

class _ModelMenu extends StatelessWidget {
  const _ModelMenu({
    required this.onSwitchProvider,
    required this.onSwitchWhisper,
    required this.onAddModel,
  });

  final ValueChanged<String> onSwitchProvider;
  final ValueChanged<String> onSwitchWhisper;
  final VoidCallback onAddModel;

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final models = app.aiModels;
    final providers = models?.providers ?? const <AiProvider>[];
    final activeId = models?.activeProvider?.id;
    final whisper = models?.whisperModel ?? app.config.whisperModel;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 430),
      child: Container(
        key: const ValueKey('composer-model-menu'),
        width: 300,
        decoration: BoxDecoration(
          color: context.palette.panel,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: context.palette.border),
          boxShadow: const [
            BoxShadow(
              color: Color(0x16000000),
              blurRadius: 20,
              offset: Offset(0, 8),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: ListView(
          shrinkWrap: true,
          primary: false,
          padding: const EdgeInsets.all(6),
          children: [
            const _ModelMenuSectionLabel('翻译模型', tooltip: '生成字幕时调用的翻译服务'),
            if (models == null && app.aiModelsError != null)
              const _ModelMenuHint('模型配置读取失败，请到设置中检查。')
            else if (models == null)
              const _ModelMenuHint('正在读取模型…', loading: true)
            else if (providers.isEmpty)
              const _ModelMenuHint('还没有添加翻译模型。')
            else
              for (final provider in providers)
                _ModelMenuRow(
                  icon: provider.isLocal
                      ? Icons.dns_outlined
                      : Icons.cloud_outlined,
                  title: provider.name,
                  subtitle: provider.model,
                  tooltip: _providerTooltip(
                    provider,
                    selected: provider.id == activeId,
                  ),
                  selected: provider.id == activeId,
                  onTap: () => onSwitchProvider(provider.id),
                ),
            const SizedBox(height: 6),
            const _ModelMenuSectionLabel(
              '转写模型',
              tooltip: '本机 Whisper 转写模型，越大约准确，也越慢',
            ),
            for (final option in whisperModelOptions)
              _ModelMenuRow(
                icon: Icons.graphic_eq,
                title: option.id,
                tooltip: option.description,
                selected: option.id == whisper,
                onTap: () => onSwitchWhisper(option.id),
              ),
            const SizedBox(height: 4),
            Divider(height: 1, color: context.palette.cardBorder),
            const SizedBox(height: 4),
            _AddModelRow(onTap: onAddModel),
          ],
        ),
      ),
    );
  }

  String _providerTooltip(AiProvider provider, {required bool selected}) {
    final keyState = provider.hasKey
        ? '密钥已配置'
        : provider.isLocal
        ? '本地服务，无需密钥'
        : '未配置密钥';
    final action = selected ? '当前翻译模型' : '点击切换为当前翻译模型';
    return '$action · ${provider.model}\n$keyState';
  }
}

class _ModelMenuSectionLabel extends StatelessWidget {
  const _ModelMenuSectionLabel(this.text, {this.tooltip});

  final String text;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final label = Padding(
      padding: const EdgeInsets.fromLTRB(9, 7, 9, 5),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.2,
          color: context.palette.muted,
        ),
      ),
    );
    if (tooltip == null) return label;
    return Tooltip(
      message: tooltip!,
      waitDuration: const Duration(milliseconds: 350),
      child: label,
    );
  }
}

class _ModelMenuHint extends StatelessWidget {
  const _ModelMenuHint(this.text, {this.loading = false});

  final String text;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 8),
      child: Row(
        children: [
          if (loading) ...[
            const SizedBox(
              width: 11,
              height: 11,
              child: CircularProgressIndicator(strokeWidth: 1.4),
            ),
            const SizedBox(width: 7),
          ],
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 12,
                height: 1.5,
                color: context.palette.muted,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ModelMenuRow extends StatelessWidget {
  const _ModelMenuRow({
    required this.icon,
    required this.title,
    required this.selected,
    required this.onTap,
    this.subtitle,
    this.tooltip,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final String? tooltip;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final row = Material(
      color: selected ? context.palette.greenSoft : Colors.transparent,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        hoverColor: context.palette.hover,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
          child: Row(
            children: [
              Icon(
                icon,
                size: 14,
                color: selected ? context.palette.greenDeep : context.palette.muted,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        color: selected ? context.palette.ink : context.palette.inkSoft,
                        fontWeight: selected
                            ? FontWeight.w600
                            : FontWeight.w400,
                      ),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 1),
                      Text(
                        subtitle!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: context.palette.muted,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (selected) ...[
                const SizedBox(width: 6),
                Icon(Icons.check, size: 14, color: context.palette.greenDeep),
              ],
            ],
          ),
        ),
      ),
    );
    if (tooltip == null) return row;
    return Tooltip(
      message: tooltip!,
      waitDuration: const Duration(milliseconds: 350),
      child: row,
    );
  }
}

class _AddModelRow extends StatelessWidget {
  const _AddModelRow({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final row = Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        key: const ValueKey('composer-add-model'),
        borderRadius: BorderRadius.circular(8),
        hoverColor: context.palette.hover,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 8),
          child: Row(
            children: [
              Container(
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  color: context.palette.greenSoft,
                  borderRadius: BorderRadius.circular(6),
                ),
                alignment: Alignment.center,
                child: Icon(
                  Icons.add,
                  size: 13,
                  color: context.palette.greenDeep,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '添加模型',
                      style: TextStyle(fontSize: 13, color: context.palette.inkSoft),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      '接入新的翻译服务',
                      style: TextStyle(fontSize: 11.5, color: context.palette.muted),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right, size: 14, color: context.palette.muted),
            ],
          ),
        ),
      ),
    );
    return Tooltip(
      message: '进入设置，添加新的 OpenAI 兼容翻译服务',
      waitDuration: const Duration(milliseconds: 350),
      child: row,
    );
  }
}

class _GenerateButton extends StatelessWidget {
  const _GenerateButton({
    required this.enabled,
    required this.onTap,
    this.loading = false,
  });

  final bool enabled;
  final VoidCallback onTap;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    return AppButton(
      label: loading ? '检测分集…' : '开始生成',
      icon: Icons.arrow_upward,
      variant: AppButtonVariant.primary,
      size: AppButtonSize.regular,
      loading: loading,
      tooltip: loading ? '正在检测分集…' : '开始生成 (Ctrl+Enter)',
      semanticLabel: loading ? '正在检测分集' : '开始生成',
      onPressed: enabled ? onTap : null,
    );
  }
}
