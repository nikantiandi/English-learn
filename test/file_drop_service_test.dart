import 'package:bilisub_studio/services/file_drop_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('recognizes media and reading document extensions', () {
    expect(isSupportedMediaDropPath(r'C:\clips\lecture.MP4'), isTrue);
    expect(isSupportedMediaDropPath(r'C:\clips\notes.pdf'), isFalse);
    expect(isSupportedDocumentDropPath(r'C:\docs\paper.pdf'), isTrue);
    expect(isSupportedDocumentDropPath(r'C:\docs\book.EPUB'), isTrue);
    expect(isSupportedDocumentDropPath(r'C:\docs\readme.md'), isTrue);
    expect(isSupportedDocumentDropPath(r'C:\docs\clip.mp3'), isFalse);
  });

  test('injectDroppedFiles routes media batch and document batch separately', () async {
    final service = FileDropService.instance;
    final mediaBatches = <List<String>>[];
    final docBatches = <List<String>>[];
    final docs = <String>[];
    final subBatch = service.onMediaFilesDropped.listen(mediaBatches.add);
    final subDocBatch = service.onDocumentFilesDropped.listen(docBatches.add);
    final subDoc = service.onDocumentFileDropped.listen(docs.add);
    addTearDown(() async {
      await subBatch.cancel();
      await subDocBatch.cancel();
      await subDoc.cancel();
    });

    final first = service.injectDroppedFiles([
      r'C:\ignore\archive.zip',
      r'C:\media\ep1.mp3',
      r'C:\docs\article.pdf',
      r'C:\media\ep2.m4a',
      r'C:\docs\notes.txt',
    ]);
    await pumpEventQueue();

    expect(first, r'C:\media\ep1.mp3');
    expect(mediaBatches, [
      [r'C:\media\ep1.mp3', r'C:\media\ep2.m4a'],
    ]);
    expect(docBatches, [
      [r'C:\docs\article.pdf', r'C:\docs\notes.txt'],
    ]);
    expect(docs, [r'C:\docs\article.pdf', r'C:\docs\notes.txt']);
  });

  test('classifyDroppedPaths builds labels for media, document, mixed, and ignores unsupported', () {
    expect(classifyDroppedPaths([r'C:\ignore\archive.zip']), isNull);
    expect(classifyDroppedPaths(['   ', '']), isNull);

    final oneMedia = classifyDroppedPaths([r'C:\media\ep1.mp3']);
    expect(oneMedia?.mediaCount, 1);
    expect(oneMedia?.documentCount, 0);
    expect(oneMedia?.label, '松开导入音视频');

    final twoMedia = classifyDroppedPaths([
      r'C:\media\ep1.mp3',
      r'C:\media\ep2.mp4',
    ]);
    expect(twoMedia?.label, '松开导入 2 个音视频文件');

    final oneDoc = classifyDroppedPaths([r'C:\docs\paper.pdf']);
    expect(oneDoc?.label, '松开导入阅读文档');

    final twoDocs = classifyDroppedPaths([
      r'C:\docs\paper.pdf',
      r'C:\docs\book.epub',
    ]);
    expect(twoDocs?.label, '松开导入 2 个阅读文档');

    final mixed = classifyDroppedPaths([
      r'C:\media\ep1.mp3',
      r'C:\docs\paper.pdf',
      r'C:\ignore\foo.exe',
    ]);
    expect(mixed?.mediaCount, 1);
    expect(mixed?.documentCount, 1);
    expect(mixed?.label, '松开导入音视频与阅读文档');
  });

  test('FileDropService broadcasts hover enter/leave and clears hover on drop', () async {
    final service = FileDropService.instance;
    final states = <FileDropHoverState?>[];
    final sub = service.onHoverStateChanged.listen(states.add);
    addTearDown(() async {
      service.injectDragLeave();
      await sub.cancel();
    });

    service.injectDragEnter([r'C:\ignore\archive.zip']);
    service.injectDragEnter([r'C:\media\ep1.mp3']);
    service.injectDragLeave();
    service.injectDragEnter([r'C:\docs\article.pdf']);
    service.injectDroppedFiles([r'C:\docs\article.pdf']);
    await pumpEventQueue();

    expect(states, [
      const FileDropHoverState(mediaCount: 1),
      null,
      const FileDropHoverState(documentCount: 1),
      null,
    ]);
  });

  test('FileDropService handles native onDragEnter and onDragLeave method calls', () async {
    final service = FileDropService.instance;
    final states = <FileDropHoverState?>[];
    final sub = service.onHoverStateChanged.listen(states.add);
    addTearDown(() async {
      service.injectDragLeave();
      await sub.cancel();
    });

    const codec = StandardMethodCodec();
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

    await messenger.handlePlatformMessage(
      'bilisub_studio/file_drop',
      codec.encodeMethodCall(
        const MethodCall('onDragEnter', <String>[
          r'C:\media\ep1.wav',
          r'C:\docs\notes.md',
        ]),
      ),
      (_) {},
    );
    await messenger.handlePlatformMessage(
      'bilisub_studio/file_drop',
      codec.encodeMethodCall(const MethodCall('onDragLeave')),
      (_) {},
    );
    await pumpEventQueue();

    expect(states, [
      const FileDropHoverState(mediaCount: 1, documentCount: 1),
      null,
    ]);
  });
}
