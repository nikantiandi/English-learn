import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'generation_models.dart';
import 'state/app_state.dart';
import 'widgets/generation_options_dialog.dart';

Future<void> launchGeneration(
  BuildContext context, {
  required GenerationRequest request,
  bool forceRegenerate = false,
}) async {
  final app = context.read<AppState>();
  final existing = app.findGeneratedEpisode(
    sourceUrl: request.url,
    sourceGuid: request.guid,
  );
  if (existing != null && !forceRegenerate) {
    app.openEpisode(existing);
    return;
  }

  final options = await showGenerationOptionsDialog(context, request: request);
  if (options == null || !context.mounted) return;

  await app.startTask(
    url: request.url,
    page: request.page,
    isLocal: request.isLocal,
    directAudio: request.directAudio,
    title: request.title,
    series: request.series,
    feedUrl: request.feedUrl,
    guid: request.guid,
    skipTranslate: options.skipTranslate,
    withPhone: options.withPhone,
    clipStartSeconds: options.startSeconds,
    clipEndSeconds: options.endSeconds,
  );
}
