import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../theme.dart';
import '../application/practice_controller.dart';
import '../domain/models.dart';

class UnitPickerTab extends StatefulWidget {
  const UnitPickerTab({super.key});

  @override
  State<UnitPickerTab> createState() => _UnitPickerTabState();
}

class _UnitPickerTabState extends State<UnitPickerTab> {
  ExamType? _examFilter;
  SectionKind _sectionFilter = SectionKind.reading;
  int? _yearFilter;

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<PracticeController>();
    final exam = _examFilter ?? controller.settings.defaultExamType;
    final matchingPapers = controller.papers
        .where((p) => p.examType == exam && (_yearFilter == null || p.year == _yearFilter))
        .toList()
      ..sort((a, b) => b.year.compareTo(a.year));

    final items = <({ExamPaperSummary paper, UnitSummary unit})>[];
    for (final p in matchingPapers) {
      for (final u in p.units) {
        if (u.sectionKind == _sectionFilter) {
          items.add((paper: p, unit: u));
        }
      }
    }

    final years = controller.papers
        .where((p) => p.examType == exam)
        .map((p) => p.year)
        .toSet()
        .toList()
      ..sort((a, b) => b.compareTo(a));

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(28, 8, 28, 28),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 960),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.cardBorder),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        const Text(
                          '科目：',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppColors.inkSoft,
                          ),
                        ),
                        for (final e in ExamType.values)
                          ChoiceChip(
                            label: Text(e.displayName),
                            selected: exam == e,
                            onSelected: (_) => setState(() => _examFilter = e),
                            selectedColor: AppColors.navActive,
                          ),
                        const SizedBox(width: 12),
                        const Text(
                          '年份：',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppColors.inkSoft,
                          ),
                        ),
                        DropdownButton<int?>(
                          value: _yearFilter,
                          underline: const SizedBox.shrink(),
                          items: [
                            const DropdownMenuItem<int?>(
                              value: null,
                              child: Text('全部年份', style: TextStyle(fontSize: 12)),
                            ),
                            for (final y in years)
                              DropdownMenuItem<int?>(
                                value: y,
                                child: Text('$y 年', style: const TextStyle(fontSize: 12)),
                              ),
                          ],
                          onChanged: (v) => setState(() => _yearFilter = v),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        const Text(
                          '题型：',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppColors.inkSoft,
                          ),
                        ),
                        for (final kind in SectionKind.values)
                          ChoiceChip(
                            label: Text(kind.displayName),
                            selected: _sectionFilter == kind,
                            onSelected: (_) =>
                                setState(() => _sectionFilter = kind),
                            selectedColor: AppColors.greenSoft,
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Text(
                '共匹配 ${items.length} 个专项单元（默认正计时）',
                style: const TextStyle(fontSize: 12, color: AppColors.muted),
              ),
              const SizedBox(height: 10),
              LayoutBuilder(
                builder: (context, constraints) {
                  final twoCols = constraints.maxWidth >= 680;
                  final width = twoCols
                      ? (constraints.maxWidth - 12) / 2
                      : constraints.maxWidth;
                  return Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      for (final item in items)
                        SizedBox(
                          width: width,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: AppColors.cardBorder),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        '${item.paper.year} ${item.paper.examType.displayName} · ${item.unit.title}',
                                        style: const TextStyle(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w600,
                                          color: AppColors.ink,
                                        ),
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        '${item.unit.questionCount} 题 · 满分 ${item.unit.maxScore.toStringAsFixed(0)} 分',
                                        style: const TextStyle(
                                          fontSize: 11.5,
                                          color: AppColors.muted,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                FilledButton(
                                  onPressed: () => controller.startSingleUnit(
                                    item.paper.paperId,
                                    item.unit.unitId,
                                  ),
                                  style: FilledButton.styleFrom(
                                    backgroundColor: AppColors.accent,
                                    foregroundColor: Colors.white,
                                    minimumSize: const Size(0, 32),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    textStyle: const TextStyle(fontSize: 12),
                                  ),
                                  child: const Text('开始练习'),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
