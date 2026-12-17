import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../theme.dart';
import '../../utils.dart';
import '../../widgets/ui_primitives.dart';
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
  String? _busyActionKey;

  Future<void> _runAction(
    String actionKey,
    Future<void> Function() action,
  ) async {
    if (_busyActionKey != null) return;
    setState(() => _busyActionKey = actionKey);
    try {
      await action();
    } finally {
      if (mounted) {
        setState(() => _busyActionKey = null);
      }
    }
  }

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
                  color: AppColors.panel,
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
                          AppChoiceChip(
                            label: st.displayName,
                            selected: _statusFilter == st,
                            onTap: () => setState(() => _statusFilter = st),
                          ),
                        AppChoiceChip(
                          label: '全部科目',
                          selected: _examFilter == null,
                          onTap: () => setState(() => _examFilter = null),
                        ),
                        for (final e in ExamType.values)
                          AppChoiceChip(
                            label: e.displayName,
                            selected: _examFilter == e,
                            onTap: () => setState(() => _examFilter = e),
                          ),
                        for (final kind in const [
                          SectionKind.cloze,
                          SectionKind.reading,
                          SectionKind.partB,
                        ])
                          AppChoiceChip(
                            label: kind.displayName,
                            selected: _sectionFilter == kind,
                            onTap: () => setState(() {
                              _sectionFilter =
                                  _sectionFilter == kind ? null : kind;
                            }),
                          ),
                      ],
                    ),
                    AppButton(
                      label: '重练当前筛选错题 (${filtered.length})',
                      icon: Icons.replay,
                      variant: AppButtonVariant.primary,
                      size: AppButtonSize.compact,
                      loading: _busyActionKey == 'retry-all',
                      onPressed: (filtered.isEmpty || _busyActionKey != null)
                          ? null
                          : () => _runAction(
                              'retry-all',
                              () => controller.startWrongRetry(filtered),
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
                    color: AppColors.panel,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.cardBorder),
                  ),
                  child: Column(
                    children: [
                      Icon(
                        Icons.check_circle_outline,
                        size: 36,
                        color: AppColors.green,
                      ),
                      const SizedBox(height: 10),
                      Text(
                        '当前筛选下暂无错题',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: AppColors.ink,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '套卷或专项交卷后，做错或未作答的客观题会自动收录到这里。',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: AppColors.muted,
                        ),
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
                      color: AppColors.panel,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.cardBorder),
                    ),
                    child: Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        ConstrainedBox(
                          constraints: const BoxConstraints(minWidth: 260),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Wrap(
                                spacing: 8,
                                runSpacing: 4,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Text(
                                    '${entry.year} ${entry.examType.displayName} · ${entry.sectionKind.displayName} 第 ${entry.questionNumber} 题',
                                    style: TextStyle(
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
                                      style: TextStyle(
                                        fontSize: 12,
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
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: AppColors.inkSoft,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            AppButton(
                              label: '重练',
                              variant: AppButtonVariant.secondary,
                              size: AppButtonSize.compact,
                              loading:
                                  _busyActionKey ==
                                  'retry:${entry.questionKey}',
                              onPressed: _busyActionKey != null
                                  ? null
                                  : () => _runAction(
                                      'retry:${entry.questionKey}',
                                      () => controller.startWrongRetry([entry]),
                                    ),
                            ),
                            AppButton(
                              label: entry.status == WrongEntryStatus.active
                                  ? '标为已掌握'
                                  : '移回待攻克',
                              variant: AppButtonVariant.ghost,
                              size: AppButtonSize.compact,
                              foregroundColor: AppColors.greenDeep,
                              loading:
                                  _busyActionKey ==
                                  'toggle:${entry.questionKey}',
                              onPressed: _busyActionKey != null
                                  ? null
                                  : () => _runAction(
                                      'toggle:${entry.questionKey}',
                                      () => controller.toggleWrongBookStatus(
                                        entry.questionKey,
                                      ),
                                    ),
                            ),
                          ],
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
