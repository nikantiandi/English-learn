import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../theme.dart';
import '../application/practice_controller.dart';
import 'history_tab.dart';
import 'paper_list_tab.dart';
import 'practice_review_view.dart';
import 'practice_session_view.dart';
import 'unit_picker_tab.dart';
import 'wrong_book_tab.dart';

class PracticeView extends StatefulWidget {
  const PracticeView({super.key});

  @override
  State<PracticeView> createState() => _PracticeViewState();
}

class _PracticeViewState extends State<PracticeView> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final state = context.select<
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
    if (state.hasSession) {
      return state.isSubmitted
          ? const PracticeReviewView()
          : const PracticeSessionView();
    }

    return Column(
      children: [
        _PracticeHeader(
          tab: _tab,
          onTabChanged: (value) => setState(() => _tab = value),
        ),
        Expanded(
          child: state.loading
              ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
              : state.error != null
              ? _PracticeErrorState(
                  message: state.error!,
                  onRetry: context.read<PracticeController>().init,
                )
              : switch (_tab) {
                  0 => const PaperListTab(),
                  1 => const UnitPickerTab(),
                  2 => const WrongBookTab(),
                  _ => const HistoryTab(),
                },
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
    return SizedBox(
      height: 56,
      child: Stack(
        children: [
          Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
              decoration: BoxDecoration(
                color: const Color(0xFFF9F9EF),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: AppColors.border),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.quiz_outlined,
                    size: 14,
                    color: AppColors.inkSoft,
                  ),
                  const SizedBox(width: 7),
                  const Text(
                    '题目练习 · 考研真题',
                    style: TextStyle(fontSize: 12, color: AppColors.inkSoft),
                  ),
                  const SizedBox(width: 7),
                  Container(
                    width: 6,
                    height: 6,
                    decoration: const BoxDecoration(
                      color: AppColors.green,
                      shape: BoxShape.circle,
                    ),
                  ),
                ],
              ),
            ),
          ),
          Positioned(
            right: 22,
            top: 0,
            bottom: 0,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _HeaderTabButton(
                  label: '套卷',
                  selected: tab == 0,
                  onTap: () => onTabChanged(0),
                ),
                const SizedBox(width: 4),
                _HeaderTabButton(
                  label: '专项',
                  selected: tab == 1,
                  onTap: () => onTabChanged(1),
                ),
                const SizedBox(width: 4),
                _HeaderTabButton(
                  label: '错题本',
                  selected: tab == 2,
                  onTap: () => onTabChanged(2),
                ),
                const SizedBox(width: 4),
                _HeaderTabButton(
                  label: '记录',
                  selected: tab == 3,
                  onTap: () => onTabChanged(3),
                ),
              ],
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
    return TextButton(
      onPressed: onTap,
      style: TextButton.styleFrom(
        foregroundColor: selected ? AppColors.ink : AppColors.muted,
        backgroundColor: selected ? AppColors.navActive : Colors.transparent,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        minimumSize: const Size(0, 32),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        textStyle: TextStyle(
          fontSize: 12,
          fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
        ),
      ),
      child: Text(label),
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
            const Icon(Icons.error_outline, size: 34, color: AppColors.danger),
            const SizedBox(height: 10),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12.5, color: AppColors.inkSoft),
            ),
            const SizedBox(height: 12),
            FilledButton(onPressed: onRetry, child: const Text('重试')),
          ],
        ),
      ),
    );
  }
}
