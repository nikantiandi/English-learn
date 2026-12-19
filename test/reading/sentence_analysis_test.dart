import 'package:bilisub_studio/reading/domain/models.dart';
import 'package:bilisub_studio/reading/domain/sentence_analysis.dart';
import 'package:bilisub_studio/reading/presentation/reader_colors.dart';
import 'package:bilisub_studio/reading/presentation/widgets/sentence_analysis_view.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  group('parseSentenceAnalysis', () {
    test('解析带编号与星号加粗标签的标准输出并彻底清除星号', () {
      const sample = '''
1. **主干**: 组合锁有两个转盘；锁已磨损，只要每个转盘与正确数字相差不超过1即会打开；问最少试几组密码。

2. **从句与修饰**: each with seven positions 为独立主格作补充说明；numbered 0 to 6 过去分词作后置定语；whenever 引导状语从句。

3. **译文**: 某组合锁有两个转盘，各有0到6七个位置（6与0相邻）。锁已磨损，只要每个转盘与正确数字相差不超过1就能打开。
''';

      final sections = parseSentenceAnalysis(sample);
      expect(sections, hasLength(3));

      expect(sections[0].index, '1');
      expect(sections[0].title, '主干');
      expect(sections[0].body, startsWith('组合锁有两个转盘'));
      expect(sections[0].body, isNot(contains('*')));

      expect(sections[1].index, '2');
      expect(sections[1].title, '从句与修饰');
      expect(sections[1].body, contains('numbered 0 to 6'));

      expect(sections[2].index, '3');
      expect(sections[2].title, '译文');
      expect(sections[2].body, contains('某组合锁有两个转盘'));
    });

    test('兼容中文冒号、冒号在星号内、Markdown 标题与多行正文', () {
      const sample = '''
**1. 句子主干：** 主语是 the lock，谓语是 opens。
### 2. 从句与修饰
- `whenever` 引导状语从句
- *within one number* 作表语
- **核心考点**：省略 **that** 的定语从句。
''';

      final sections = parseSentenceAnalysis(sample);
      expect(sections, hasLength(3));

      expect(sections[0].index, '1');
      expect(sections[0].title, '句子主干');
      expect(sections[0].body, '主语是 the lock，谓语是 opens。');

      expect(sections[1].index, '2');
      expect(sections[1].title, '从句与修饰');
      expect(sections[1].body, isNot(contains('`')));
      expect(sections[1].body, isNot(contains('*')));
      expect(sections[1].body, contains('whenever 引导状语从句'));
      expect(sections[1].body, contains('within one number 作表语'));

      expect(sections[2].index, isNull);
      expect(sections[2].title, '核心考点');
      expect(sections[2].body, '省略 that 的定语从句。');
    });

    test('无结构纯文本返回空列表交由纯文本兜底', () {
      expect(parseSentenceAnalysis('分析内容'), isEmpty);
      expect(parseSentenceAnalysis('   '), isEmpty);
      expect(parseSentenceAnalysis('12:30 开锁，结果 00, 12。'), isEmpty);
    });
  });

  group('SentenceAnalysisView', () {
    testWidgets('流式未闭合星号与完整文本均不显示任何星号', (tester) async {
      final colors = ReaderColors.fromTheme(ReadingPageTheme.paper);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SentenceAnalysisView(
              rawText: '1. **主',
              colors: colors,
            ),
          ),
        ),
      );
      expect(find.textContaining('*'), findsNothing);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SentenceAnalysisView(
              rawText: '1. **主干**: **锁已磨损**。\n\n2. **译文**: 密码锁。',
              colors: colors,
            ),
          ),
        ),
      );
      expect(find.textContaining('*'), findsNothing);
      expect(find.text('1.'), findsOneWidget);
      expect(find.text('主干'), findsOneWidget);
      expect(find.text('锁已磨损。'), findsOneWidget);
      expect(find.text('2.'), findsOneWidget);
      expect(find.text('译文'), findsOneWidget);
      expect(find.text('密码锁。'), findsOneWidget);
      expect(find.byType(Divider), findsOneWidget);
    });

    testWidgets('非结构化兜底文本会清理残留星号', (tester) async {
      final colors = ReaderColors.fromTheme(ReadingPageTheme.paper);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SentenceAnalysisView(
              rawText: '这是一段 *包含星号* 的说明。',
              colors: colors,
            ),
          ),
        ),
      );
      expect(find.text('这是一段 包含星号 的说明。'), findsOneWidget);
      expect(find.textContaining('*'), findsNothing);
    });
  });
}
