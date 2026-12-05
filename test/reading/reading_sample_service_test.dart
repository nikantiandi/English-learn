import 'package:bilisub_studio/reading/services/reading_sample_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('示范文章清单可加载且包含分级内容', () async {
    final service = ReadingSampleService(
      loadString: (path) async {
        if (path.endsWith('manifest.json')) {
          return '''[
            {"id":"one","title":"One","file":"one.md","difficulty":"elementary","folder":"示范文章","tags":["四级"]},
            {"id":"two","title":"Two","file":"two.md","difficulty":"advanced","folder":"示范文章","tags":["考研"]}
          ]''';
        }
        return path.endsWith('one.md')
            ? 'First sample content.'
            : 'Second sample content.';
      },
    );
    final samples = await service.loadSamples();
    expect(samples, hasLength(2));
    expect(samples.first.title, 'One');
    expect(samples.first.content, 'First sample content.');
    expect(samples.last.difficulty.name, 'advanced');
    expect(samples.last.tags, ['考研']);
  });
}
