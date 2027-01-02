import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../theme.dart';
import '../../widgets/lazy_page_stack.dart';
import '../../widgets/ui_primitives.dart';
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
    final controller = context.watch<PracticeController>();
    if (widget.active) {
      _tab = controller.takePendingTabIndex() ?? _tab;
    }
    final session = controller.activeSession;
    final hasSession = session != null;
    final isSubmitted = session?.isSubmitted ?? false;
    return LazyPageStack(
      index: hasSession ? 1 : 0,
      transientIndex: 1,
      children: [
        _library(context, controller.loading, controller.error),
        if (!hasSession)
          const SizedBox.shrink()
        else if (isSubmitted)
          PracticeReviewView(
            key: ValueKey('practice-review-${session.attempt.id}'),
            active: widget.active,
          )
        else
          PracticeSessionView(
            key: ValueKey('practice-session-${session.attempt.id}'),
            active: widget.active,
          ),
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
        border: Border(bottom: BorderSide(color: context.palette.cardBorder)),
      ),
      child: Row(
        children: [
          SlidingSegmentedControl<int>(
            value: tab,
            onChanged: onTabChanged,
            focusRingColor: context.palette.focusRing,
            options: const [
              SegmentedOption(value: 0, label: '套卷'),
              SegmentedOption(value: 1, label: '专项'),
              SegmentedOption(value: 2, label: '错题本'),
              SegmentedOption(value: 3, label: '记录'),
            ],
          ),
          const SizedBox(width: AppSpacing.md),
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
                  color: context.palette.panelTint,
                  borderRadius: BorderRadius.circular(AppRadii.pill),
                  border: Border.all(color: context.palette.border),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.quiz_outlined,
                      size: 14,
                      color: context.palette.inkSoft,
                    ),
                    const SizedBox(width: 7),
                    Flexible(
                      child: Text(
                        '题目练习 · 考研真题',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w500,
                          color: context.palette.inkSoft,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 7),
                    ExcludeSemantics(
                      child: Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          color: context.palette.green,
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

class _PracticeErrorState extends StatefulWidget {
  const _PracticeErrorState({required this.message, required this.onRetry});

  final String message;
  final Future<void> Function() onRetry;

  @override
  State<_PracticeErrorState> createState() => _PracticeErrorStateState();
}

class _PracticeErrorStateState extends State<_PracticeErrorState> {
  bool _retrying = false;

  Future<void> _handleRetry() async {
    if (_retrying) return;
    setState(() => _retrying = true);
    try {
      await widget.onRetry();
    } finally {
      if (mounted) {
        setState(() => _retrying = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.error_outline, size: 34, color: context.palette.danger),
            const SizedBox(height: 10),
            Text(
              widget.message,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: context.palette.inkSoft),
            ),
            const SizedBox(height: 12),
            AppButton(
              label: '重试',
              variant: AppButtonVariant.primary,
              loading: _retrying,
              onPressed: _retrying ? null : _handleRetry,
            ),
          ],
        ),
      ),
    );
  }
}
