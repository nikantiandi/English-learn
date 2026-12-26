import 'package:bilisub_studio/services/file_drop_service.dart';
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

  test('injectDroppedFiles routes media batch and documents separately', () async {
    final service = FileDropService.instance;
    final batches = <List<String>>[];
    final docs = <String>[];
    final subBatch = service.onMediaFilesDropped.listen(batches.add);
    final subDoc = service.onDocumentFileDropped.listen(docs.add);
    addTearDown(() async {
      await subBatch.cancel();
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
    expect(batches, [
      [r'C:\media\ep1.mp3', r'C:\media\ep2.m4a'],
    ]);
    expect(docs, [r'C:\docs\article.pdf', r'C:\docs\notes.txt']);
  });
}
