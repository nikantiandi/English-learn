import 'dart:io';

import 'package:bilisub_studio/config.dart';
import 'package:bilisub_studio/models.dart';
import 'package:bilisub_studio/services/preferences_service.dart';
import 'package:bilisub_studio/state/app_state.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory tempDir;
  late PreferencesService service;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('english_learn_prefs_');
    service = PreferencesService(baseDir: tempDir.path);
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('没有偏好文件时使用默认值', () async {
    final preferences = await service.load();
    expect(preferences.mode, StudyMode.en);
    expect(preferences.speed, 1.0);
    expect(preferences.sentenceBySentence, isFalse);
    expect(preferences.autoFollow, isTrue);
  });

  test('保存后可以读取模式、速度与精听开关', () async {
    await service.save(
      const StudyPreferences(
        mode: StudyMode.blind,
        speed: 0.9,
        sentenceBySentence: true,
        autoFollow: false,
      ),
    );

    expect(File(p.join(tempDir.path, 'preferences.json')).existsSync(), isTrue);

    final preferences = await service.load();
    expect(preferences.mode, StudyMode.blind);
    expect(preferences.speed, 0.9);
    expect(preferences.sentenceBySentence, isTrue);
    expect(preferences.autoFollow, isFalse);
  });

  test('未知值或损坏文件回退到安全值', () async {
    final file = File(p.join(tempDir.path, 'preferences.json'));
    await file.writeAsString('{"studyMode":"unknown","playbackSpeed":9}');

    final clamped = await service.load();
    expect(clamped.mode, StudyMode.en);
    expect(clamped.speed, 2.0);

    await file.writeAsString('{oops');
    final broken = await service.load();
    expect(broken.mode, StudyMode.en);
    expect(broken.speed, 1.0);
  });

  test('AppState 的偏好选择会写入文件', () async {
    const config = AppConfig(
      bilisubRoot: AppConfig.defaultRoot,
      outputDir: r'D:\BiliSub\output',
      whisperModel: 'large-v3',
      chatModel: 'deepseek-chat',
    );
    final state = AppState(config, preferencesService: service);

    await state.setDefaultStudyMode(StudyMode.blind);
    await state.setDefaultSpeed(0.9);
    await state.setDefaultSentenceBySentence(true);
    await state.setDefaultAutoFollow(false);

    final saved = await service.load();
    expect(saved.mode, StudyMode.blind);
    expect(saved.speed, 0.9);
    expect(saved.sentenceBySentence, isTrue);
    expect(saved.autoFollow, isFalse);

    await state.resetPreferences();
    final reset = await service.load();
    expect(reset.mode, StudyMode.en);
    expect(reset.speed, 1.0);
    expect(reset.sentenceBySentence, isFalse);
    expect(reset.autoFollow, isTrue);
  });
}
