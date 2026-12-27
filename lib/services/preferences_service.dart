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
    this.themeStyle = AppThemeStyle.classic,
    this.sidebarCollapsed = false,
    this.pronunciationAccent = PronunciationAccent.us,
    this.minimizeToTrayWhenRunning = false,
  });

  final StudyMode mode;
  final double speed;
  final bool sentenceBySentence;
  final bool autoFollow;
  final AppThemeStyle themeStyle;
  final bool sidebarCollapsed;
  final PronunciationAccent pronunciationAccent;
  final bool minimizeToTrayWhenRunning;

  StudyPreferences copyWith({
    StudyMode? mode,
    double? speed,
    bool? sentenceBySentence,
    bool? autoFollow,
    AppThemeStyle? themeStyle,
    bool? sidebarCollapsed,
    PronunciationAccent? pronunciationAccent,
    bool? minimizeToTrayWhenRunning,
  }) {
    return StudyPreferences(
      mode: mode ?? this.mode,
      speed: speed ?? this.speed,
      sentenceBySentence: sentenceBySentence ?? this.sentenceBySentence,
      autoFollow: autoFollow ?? this.autoFollow,
      themeStyle: themeStyle ?? this.themeStyle,
      sidebarCollapsed: sidebarCollapsed ?? this.sidebarCollapsed,
      pronunciationAccent: pronunciationAccent ?? this.pronunciationAccent,
      minimizeToTrayWhenRunning:
          minimizeToTrayWhenRunning ?? this.minimizeToTrayWhenRunning,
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
      themeStyle: _decodeThemeStyle(decoded['themeStyle']),
      sidebarCollapsed: decoded['sidebarCollapsed'] == true,
      pronunciationAccent: PronunciationAccent.parse(
        decoded['pronunciationAccent'],
      ),
      minimizeToTrayWhenRunning: decoded['minimizeToTrayWhenRunning'] == true,
    );
  }

  Future<void> save(StudyPreferences preferences) async {
    await _state.write({
      'studyMode': preferences.mode.name,
      'playbackSpeed': preferences.speed,
      'sentenceBySentence': preferences.sentenceBySentence,
      'autoFollow': preferences.autoFollow,
      'themeStyle': preferences.themeStyle.name,
      'sidebarCollapsed': preferences.sidebarCollapsed,
      'pronunciationAccent': preferences.pronunciationAccent.name,
      'minimizeToTrayWhenRunning': preferences.minimizeToTrayWhenRunning,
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
}
