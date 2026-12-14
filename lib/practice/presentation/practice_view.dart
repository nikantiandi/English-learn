import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../theme.dart';
import '../../widgets/lazy_page_stack.dart';
import '../application/practice_controller.dart';
import 'history_tab.dart';
import 'paper_list_tab.dart';
import 'practice_review_view.dart';
import 'practice_session_view.dart';
import 'unit_picker_tab.dart';
import 'wrong_book_tab.dart';

class PracticeView extends StatefulWidget {
  const PracticeView({super.key, this.active = true});

  final bool active;

  @override
  State<PracticeView> createState() => _PracticeViewState();
}

class _PracticeViewState extends State<PracticeView> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final state = context
        .select<
          PracticeController,
          ({bool loading, String? error, bool hasSession, bool isSubmitted})
        >(
          (c) => (
            loading: c.loading,
            error: c.error,
            hasSession: c.activeSession != null,
            isSubmitted: c.activeSession?.isSubmitted ?? false,
          ),
        );
    return LazyPageStack(
      index: state.hasSession ? 1 : 0,
      transientIndex: 1,
      children: [
        _library(context, state.loading, state.error),
        if (!widget.active)
          const SizedBox.shrink()
        else if (state.isSubmitted)
          const PracticeReviewView()
        else
          const PracticeSessionView(),
      ],
    );
  }

  Widget _library(BuildContext context, bool loading, String? error) {
    return Column(
      children: [
        _PracticeHeader(
          tab: _tab,
          onTabChanged: (value) => setState(() => _tab = value),
        ),
        Expanded(
          child: loading
              ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
              : error != null
              ? _PracticeErrorState(
                  message: error,
                  onRetry: context.read<PracticeController>().init,
                )
              : LazyPageStack(
                  index: _tab,
                  children: const [
                    PaperListTab(),
                    UnitPickerTab(),
                    WrongBookTab(),
                    HistoryTab(),
                  ],
                ),
        ),
      ],
    );
  }
}

class _PracticeHeader extends StatelessWidget {
  const _PracticeHeader({required this.tab, required this.onTabChanged});

  final int tab;
  final ValueChanged<int> onTabChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 56,
      padding: const EdgeInsets.fromLTRB(24, 8, 16, 8),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.cardBorder)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: AppColors.panelTint,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppColors.border),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _HeaderTabButton(
                  label: '套卷',
                  selected: tab == 0,
                  onTap: () => onTabChanged(0),
                ),
                const SizedBox(width: 2),
                _HeaderTabButton(
                  label: '专项',
                  selected: tab == 1,
                  onTap: () => onTabChanged(1),
                ),
                const SizedBox(width: 2),
                _HeaderTabButton(
                  label: '错题本',
                  selected: tab == 2,
                  onTap: () => onTabChanged(2),
                ),
                const SizedBox(width: 2),
                _HeaderTabButton(
                  label: '记录',
                  selected: tab == 3,
                  onTap: () => onTabChanged(3),
                ),
              ],
            ),
          ),
          const Spacer(),
          Flexible(
            child: Semantics(
              header: true,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: AppColors.panelTint,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: AppColors.border),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.quiz_outlined,
                      size: 14,
                      color: AppColors.inkSoft,
                    ),
                    const SizedBox(width: 7),
                    Flexible(
                      child: Text(
                        '题目练习 · 考研真题',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: AppColors.inkSoft,
                        ),
                      ),
                    ),
                    const SizedBox(width: 7),
                    ExcludeSemantics(
                      child: Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          color: AppColors.green,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _HeaderTabButton extends StatelessWidget {
  const _HeaderTabButton({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: Material(
        color: selected ? AppColors.panel : Colors.transparent,
        borderRadius: BorderRadius.circular(7),
        elevation: selected ? 0.5 : 0,
        shadowColor: const Color(0x18000000),
        child: InkWell(
          borderRadius: BorderRadius.circular(7),
          hoverColor: AppColors.hover,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                color: selected ? AppColors.ink : AppColors.inkSoft,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PracticeErrorState extends StatelessWidget {
  const _PracticeErrorState({required this.message, required this.onRetry});

  final String message;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.error_outline, size: 34, color: AppColors.danger),
            const SizedBox(height: 10),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12.5, color: AppColors.inkSoft),
            ),
            const SizedBox(height: 12),
            FilledButton(onPressed: onRetry, child: const Text('重试')),
          ],
        ),
      ),
    );
  }
}
