import 'package:path/path.dart' as p;

import '../models.dart';
import 'app_paths.dart';
import 'json_state_file.dart';

class StudyPreferences {
  const StudyPreferences({
    this.mode = StudyMode.en,
    this.speed = 1.0,
    this.sentenceBySentence = false,
    this.autoFollow = true,
  });

  final StudyMode mode;
  final double speed;
  final bool sentenceBySentence;
  final bool autoFollow;

  StudyPreferences copyWith({
    StudyMode? mode,
    double? speed,
    bool? sentenceBySentence,
    bool? autoFollow,
  }) {
    return StudyPreferences(
      mode: mode ?? this.mode,
      speed: speed ?? this.speed,
      sentenceBySentence: sentenceBySentence ?? this.sentenceBySentence,
      autoFollow: autoFollow ?? this.autoFollow,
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
    );
  }

  Future<void> save(StudyPreferences preferences) async {
    await _state.write({
      'studyMode': preferences.mode.name,
      'playbackSpeed': preferences.speed,
      'sentenceBySentence': preferences.sentenceBySentence,
      'autoFollow': preferences.autoFollow,
    });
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
