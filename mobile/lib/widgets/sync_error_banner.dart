import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../state/mobile_app_state.dart';
import '../theme/mobile_theme.dart';

class SyncErrorBanner extends StatelessWidget {
  const SyncErrorBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final syncError = context.select<MobileAppState, String?>((s) => s.syncError);
    final isSyncing = context.select<MobileAppState, bool>((s) => s.isSyncing);
    if (syncError == null || syncError.trim().isEmpty) {
      return const SizedBox.shrink();
    }
    final palette = MobileAppPalette.of(context);
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: palette.dangerSoft,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: palette.dangerBorder),
      ),
      child: Row(
        children: [
          Icon(Icons.cloud_off_outlined, size: 18, color: palette.danger),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              syncError,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12.5,
                color: palette.danger,
                height: 1.35,
              ),
            ),
          ),
          TextButton(
            onPressed: isSyncing
                ? null
                : () async {
                    try {
                      await context.read<MobileAppState>().syncNow();
                    } catch (_) {}
                  },
            style: TextButton.styleFrom(
              foregroundColor: palette.danger,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              minimumSize: const Size(48, 48),
              tapTargetSize: MaterialTapTargetSize.padded,
            ),
            child: const Text('重试'),
          ),
          IconButton(
            tooltip: '关闭提示',
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            onPressed: () => context.read<MobileAppState>().clearSyncError(),
            icon: Icon(Icons.close, size: 18, color: palette.danger),
          ),
        ],
      ),
    );
  }
}
