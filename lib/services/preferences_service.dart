import 'package:path/path.dart' as p;

import '../models.dart';
import '../theme.dart';
import 'app_paths.dart';
import 'json_state_file.dart';
import 'pronunciation_service.dart';

class StudyPreferences {
  const StudyPreferences({
    this.mode = StudyMode.en,
    this.speed = 1.0,
    this.sentenceBySentence = false,
    this.autoFollow = true,
    this.wordLookupEnabled = true,
    this.subtitleFontScale = 1.0,
    this.loopPauseMs = 0,
    this.studyVolume = 100.0,
    this.skipTranslate = false,
    this.withPhone = true,
    this.themeStyle = AppThemeStyle.classic,
    this.sidebarCollapsed = false,
    this.pronunciationAccent = PronunciationAccent.us,
    this.humanPronunciationEnabled = true,
    this.minimizeToTrayWhenRunning = false,
    this.autoCheckUpdates = true,
  });

  final StudyMode mode;
  final double speed;
  final bool sentenceBySentence;
  final bool autoFollow;
  final bool wordLookupEnabled;
  final double subtitleFontScale;
  final int loopPauseMs;
  final double studyVolume;
  final bool skipTranslate;
  final bool withPhone;
  final AppThemeStyle themeStyle;
  final bool sidebarCollapsed;
  final PronunciationAccent pronunciationAccent;
  final bool humanPronunciationEnabled;
  final bool minimizeToTrayWhenRunning;
  final bool autoCheckUpdates;

  StudyPreferences copyWith({
    StudyMode? mode,
    double? speed,
    bool? sentenceBySentence,
    bool? autoFollow,
    bool? wordLookupEnabled,
    double? subtitleFontScale,
    int? loopPauseMs,
    double? studyVolume,
    bool? skipTranslate,
    bool? withPhone,
    AppThemeStyle? themeStyle,
    bool? sidebarCollapsed,
    PronunciationAccent? pronunciationAccent,
    bool? humanPronunciationEnabled,
    bool? minimizeToTrayWhenRunning,
    bool? autoCheckUpdates,
  }) {
    return StudyPreferences(
      mode: mode ?? this.mode,
      speed: speed ?? this.speed,
      sentenceBySentence: sentenceBySentence ?? this.sentenceBySentence,
      autoFollow: autoFollow ?? this.autoFollow,
      wordLookupEnabled: wordLookupEnabled ?? this.wordLookupEnabled,
      subtitleFontScale: subtitleFontScale ?? this.subtitleFontScale,
      loopPauseMs: loopPauseMs ?? this.loopPauseMs,
      studyVolume: studyVolume ?? this.studyVolume,
      skipTranslate: skipTranslate ?? this.skipTranslate,
      withPhone: withPhone ?? this.withPhone,
      themeStyle: themeStyle ?? this.themeStyle,
      sidebarCollapsed: sidebarCollapsed ?? this.sidebarCollapsed,
      pronunciationAccent: pronunciationAccent ?? this.pronunciationAccent,
      humanPronunciationEnabled:
          humanPronunciationEnabled ?? this.humanPronunciationEnabled,
      minimizeToTrayWhenRunning:
          minimizeToTrayWhenRunning ?? this.minimizeToTrayWhenRunning,
      autoCheckUpdates: autoCheckUpdates ?? this.autoCheckUpdates,
    );
  }
}

/// 学习偏好保存在本机的用户目录，与 BiliSub 的配置文件相互独立。
class PreferencesService {
  PreferencesService({this.baseDir});

  final String? baseDir;

  static const _fileName = 'preferences.json';

  String get _directory => AppPaths.resolveDataDirectory(override: baseDir);

  String get filePath => p.join(_directory, _fileName);

  late final JsonStateFile _state = JsonStateFile(filePath);

  Future<StudyPreferences> load() async {
    final decoded = await _state.read();
    if (decoded is! Map) return const StudyPreferences();
    return StudyPreferences(
      mode: _decodeMode(decoded['studyMode']),
      speed: _decodeSpeed(decoded['playbackSpeed']),
      sentenceBySentence: decoded['sentenceBySentence'] == true,
      autoFollow: decoded['autoFollow'] is bool
          ? decoded['autoFollow'] as bool
          : true,
      wordLookupEnabled: decoded['wordLookupEnabled'] is bool
          ? decoded['wordLookupEnabled'] as bool
          : true,
      subtitleFontScale: _decodeFontScale(decoded['subtitleFontScale']),
      loopPauseMs: _decodeLoopPauseMs(decoded['loopPauseMs']),
      studyVolume: _decodeVolume(decoded['studyVolume']),
      skipTranslate: decoded['skipTranslate'] == true,
      withPhone: decoded['withPhone'] is bool
          ? decoded['withPhone'] as bool
          : true,
      themeStyle: _decodeThemeStyle(decoded['themeStyle']),
      sidebarCollapsed: decoded['sidebarCollapsed'] == true,
      pronunciationAccent: PronunciationAccent.parse(
        decoded['pronunciationAccent'],
      ),
      humanPronunciationEnabled: decoded['humanPronunciationEnabled'] is bool
          ? decoded['humanPronunciationEnabled'] as bool
          : true,
      minimizeToTrayWhenRunning: decoded['minimizeToTrayWhenRunning'] == true,
      autoCheckUpdates: decoded['autoCheckUpdates'] is bool
          ? decoded['autoCheckUpdates'] as bool
          : true,
    );
  }

  Future<void> save(StudyPreferences preferences) async {
    await _state.write({
      'studyMode': preferences.mode.name,
      'playbackSpeed': preferences.speed,
      'sentenceBySentence': preferences.sentenceBySentence,
      'autoFollow': preferences.autoFollow,
      'wordLookupEnabled': preferences.wordLookupEnabled,
      'subtitleFontScale': preferences.subtitleFontScale,
      'loopPauseMs': preferences.loopPauseMs,
      'studyVolume': preferences.studyVolume,
      'skipTranslate': preferences.skipTranslate,
      'withPhone': preferences.withPhone,
      'themeStyle': preferences.themeStyle.name,
      'sidebarCollapsed': preferences.sidebarCollapsed,
      'pronunciationAccent': preferences.pronunciationAccent.name,
      'humanPronunciationEnabled': preferences.humanPronunciationEnabled,
      'minimizeToTrayWhenRunning': preferences.minimizeToTrayWhenRunning,
      'autoCheckUpdates': preferences.autoCheckUpdates,
    });
  }

  AppThemeStyle _decodeThemeStyle(Object? raw) {
    if (raw is! String) return AppThemeStyle.classic;
    for (final style in AppThemeStyle.values) {
      if (style.name == raw) return style;
    }
    return AppThemeStyle.classic;
  }

  StudyMode _decodeMode(Object? raw) {
    if (raw is! String) return StudyMode.en;
    for (final mode in StudyMode.values) {
      if (mode.name == raw) return mode;
    }
    return StudyMode.en;
  }

  double _decodeSpeed(Object? raw) {
    if (raw is! num) return 1.0;
    final value = raw.toDouble();
    if (value.isNaN || value.isInfinite) return 1.0;
    return value.clamp(0.5, 2.0).toDouble();
  }

  double _decodeFontScale(Object? raw) {
    if (raw is! num) return 1.0;
    final value = raw.toDouble();
    if (value.isNaN || value.isInfinite) return 1.0;
    return value.clamp(0.85, 1.35).toDouble();
  }

  int _decodeLoopPauseMs(Object? raw) {
    if (raw is! num) return 0;
    final value = raw.round();
    return value.clamp(0, 5000);
  }

  double _decodeVolume(Object? raw) {
    if (raw is! num) return 100.0;
    final value = raw.toDouble();
    if (value.isNaN || value.isInfinite) return 100.0;
    return value.clamp(0.0, 100.0).toDouble();
  }
}
