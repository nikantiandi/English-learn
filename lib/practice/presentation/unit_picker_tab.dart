import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../theme.dart';
import '../../widgets/ui_primitives.dart';
import '../application/practice_controller.dart';
import '../domain/models.dart';

const int _allYearsSentinel = -1;

class UnitPickerTab extends StatefulWidget {
  const UnitPickerTab({super.key});

  @override
  State<UnitPickerTab> createState() => _UnitPickerTabState();
}

class _UnitPickerTabState extends State<UnitPickerTab> {
  ExamType? _examFilter;
  SectionKind _sectionFilter = SectionKind.reading;
  int? _yearFilter;
  String? _startingUnitKey;

  Future<void> _startUnit(
    PracticeController controller,
    String paperId,
    String unitId,
  ) async {
    final key = '$paperId:$unitId';
    if (_startingUnitKey != null) return;
    setState(() => _startingUnitKey = key);
    try {
      await controller.startSingleUnit(paperId, unitId);
    } finally {
      if (mounted) {
        setState(() => _startingUnitKey = null);
      }
    }
  }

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
                  color: context.palette.panel,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: context.palette.cardBorder),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          '科目：',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: context.palette.inkSoft,
                          ),
                        ),
                        for (final e in ExamType.values)
                          AppChoiceChip(
                            label: e.displayName,
                            selected: exam == e,
                            onTap: () => setState(() {
                              _examFilter = e;
                              _yearFilter = null;
                            }),
                          ),
                        const SizedBox(width: 8),
                        Text(
                          '年份：',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: context.palette.inkSoft,
                          ),
                        ),
                        PopupMenuButton<int>(
                          initialValue: _yearFilter ?? _allYearsSentinel,
                          tooltip: '筛选真题年份',
                          onSelected: (v) => setState(
                            () => _yearFilter = v == _allYearsSentinel ? null : v,
                          ),
                          itemBuilder: (context) => [
                            PopupMenuItem<int>(
                              value: _allYearsSentinel,
                              child: Text(
                                '全部年份',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: _yearFilter == null
                                      ? FontWeight.w600
                                      : FontWeight.w400,
                                  color: _yearFilter == null
                                      ? context.palette.greenDeep
                                      : context.palette.ink,
                                ),
                              ),
                            ),
                            for (final y in years)
                              PopupMenuItem<int>(
                                value: y,
                                child: Text(
                                  '$y 年',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: _yearFilter == y
                                        ? FontWeight.w600
                                        : FontWeight.w400,
                                    color: _yearFilter == y
                                        ? context.palette.greenDeep
                                        : context.palette.ink,
                                  ),
                                ),
                              ),
                          ],
                          child: AppDropdownTrigger(
                            label: _yearFilter == null
                                ? '全部年份'
                                : '$_yearFilter 年',
                            icon: Icons.calendar_today_outlined,
                            active: _yearFilter != null,
                            compact: true,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          '题型：',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: context.palette.inkSoft,
                          ),
                        ),
                        for (final kind in SectionKind.values)
                          AppChoiceChip(
                            label: kind.displayName,
                            selected: _sectionFilter == kind,
                            onTap: () =>
                                setState(() => _sectionFilter = kind),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Text(
                '共匹配 ${items.length} 个专项单元（默认正计时）',
                style: TextStyle(fontSize: 12.5, color: context.palette.muted),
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
                              color: context.palette.panel,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: context.palette.cardBorder),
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
                                        style: TextStyle(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w600,
                                          color: context.palette.ink,
                                        ),
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        '${item.unit.questionCount} 题 · 满分 ${item.unit.maxScore.toStringAsFixed(0)} 分',
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: context.palette.muted,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 10),
                                AppButton(
                                  label: '开始练习',
                                  variant: AppButtonVariant.primary,
                                  size: AppButtonSize.compact,
                                  loading:
                                      _startingUnitKey ==
                                      '${item.paper.paperId}:${item.unit.unitId}',
                                  onPressed: _startingUnitKey != null
                                      ? null
                                      : () => _startUnit(
                                          controller,
                                          item.paper.paperId,
                                          item.unit.unitId,
                                        ),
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
