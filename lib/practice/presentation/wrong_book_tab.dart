import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../theme.dart';
import '../../../utils.dart';
import '../application/practice_controller.dart';
import '../domain/models.dart';

class WrongBookTab extends StatefulWidget {
  const WrongBookTab({super.key});

  @override
  State<WrongBookTab> createState() => _WrongBookTabState();
}

class _WrongBookTabState extends State<WrongBookTab> {
  ExamType? _examFilter;
  SectionKind? _sectionFilter;
  WrongEntryStatus _statusFilter = WrongEntryStatus.active;

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<PracticeController>();
    final filtered = controller.wrongEntries.where((e) {
      if (_examFilter != null && e.examType != _examFilter) return false;
      if (_sectionFilter != null && e.sectionKind != _sectionFilter) return false;
      if (e.status != _statusFilter) return false;
      return true;
    }).toList(growable: false);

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
                child: Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        for (final st in WrongEntryStatus.values)
                          ChoiceChip(
                            label: Text(st.displayName),
                            selected: _statusFilter == st,
                            onSelected: (_) => setState(() => _statusFilter = st),
                            selectedColor: AppColors.navActive,
                          ),
                        ChoiceChip(
                          label: const Text('全部科目'),
                          selected: _examFilter == null,
                          onSelected: (_) => setState(() => _examFilter = null),
                        ),
                        for (final e in ExamType.values)
                          ChoiceChip(
                            label: Text(e.displayName),
                            selected: _examFilter == e,
                            onSelected: (_) => setState(() => _examFilter = e),
                          ),
                        for (final kind in const [
                          SectionKind.cloze,
                          SectionKind.reading,
                          SectionKind.partB,
                        ])
                          ChoiceChip(
                            label: Text(kind.displayName),
                            selected: _sectionFilter == kind,
                            onSelected: (_) => setState(() {
                              _sectionFilter =
                                  _sectionFilter == kind ? null : kind;
                            }),
                          ),
                      ],
                    ),
                    FilledButton.icon(
                      onPressed: filtered.isEmpty
                          ? null
                          : () => controller.startWrongRetry(filtered),
                      icon: const Icon(Icons.replay, size: 16),
                      label: Text('重练当前筛选错题 (${filtered.length})'),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.accent,
                        foregroundColor: Colors.white,
                        minimumSize: const Size(0, 34),
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                        textStyle: const TextStyle(fontSize: 12),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              if (filtered.isEmpty)
                Container(
                  padding: const EdgeInsets.all(36),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.cardBorder),
                  ),
                  child: const Column(
                    children: [
                      Icon(
                        Icons.check_circle_outline,
                        size: 36,
                        color: AppColors.green,
                      ),
                      SizedBox(height: 10),
                      Text(
                        '当前筛选下暂无错题',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: AppColors.ink,
                        ),
                      ),
                      SizedBox(height: 4),
                      Text(
                        '套卷或专项交卷后，做错或未作答的客观题会自动收录到这里。',
                        style: TextStyle(fontSize: 12, color: AppColors.muted),
                      ),
                    ],
                  ),
                )
              else
                for (final entry in filtered)
                  Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.cardBorder),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Wrap(
                                spacing: 8,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Text(
                                    '${entry.year} ${entry.examType.displayName} · ${entry.sectionKind.displayName} 第 ${entry.questionNumber} 题',
                                    style: const TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.ink,
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 7,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppColors.dangerSoft,
                                      borderRadius: BorderRadius.circular(5),
                                    ),
                                    child: Text(
                                      '错 ${entry.wrongCount} 次',
                                      style: const TextStyle(
                                        fontSize: 11,
                                        color: AppColors.danger,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '上次错选：${entry.lastWrongAnswer.isEmpty ? '未选' : entry.lastWrongAnswer} · ${formatDateLabel(entry.lastWrongAtUtc.toLocal())}'
                                '${entry.userNote.trim().isNotEmpty ? ' · 笔记：${entry.userNote}' : ''}',
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  color: AppColors.inkSoft,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        OutlinedButton(
                          onPressed: () =>
                              controller.startWrongRetry([entry]),
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(0, 30),
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            textStyle: const TextStyle(fontSize: 11.5),
                          ),
                          child: const Text('重练'),
                        ),
                        const SizedBox(width: 6),
                        TextButton(
                          onPressed: () =>
                              controller.toggleWrongBookStatus(entry.questionKey),
                          style: TextButton.styleFrom(
                            foregroundColor: AppColors.greenDeep,
                            minimumSize: const Size(0, 30),
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            textStyle: const TextStyle(fontSize: 11.5),
                          ),
                          child: Text(
                            entry.status == WrongEntryStatus.active
                                ? '标为已掌握'
                                : '移回待攻克',
                          ),
                        ),
                      ],
                    ),
                  ),
            ],
          ),
        ),
      ),
    );
  }
}
