// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../screens/listening_player_screen.dart';
import '../state/mobile_app_state.dart';
import '../theme/mobile_theme.dart';

class MiniPlayerBar extends StatelessWidget {
  const MiniPlayerBar({super.key});

  @override
  Widget build(BuildContext context) {
    final playback = context.read<MobileAppState>().playback;
    final palette = MobileAppPalette.of(context);

    return ListenableBuilder(
      listenable: playback,
      builder: (context, _) {
        final episode = playback.currentEpisode;
        if (episode == null) return const SizedBox.shrink();

        final subtitleText = playback.subtitles.isNotEmpty &&
                playback.activeSentenceIndex < playback.subtitles.length
            ? playback.subtitles[playback.activeSentenceIndex].text
            : episode.series;

        return Material(
          color: palette.panelTint,
          child: InkWell(
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => ListeningPlayerScreen(
                    episode: episode,
                    autoPrepare: false,
                  ),
                ),
              );
            },
            child: Container(
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: palette.greenBorder)),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: palette.greenSoft,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: palette.greenBorder),
                    ),
                    child: Icon(
                      Icons.headphones,
                      size: 18,
                      color: palette.greenDeep,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          episode.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            color: palette.ink,
                            fontSize: 13.5,
                          ),
                        ),
                        Text(
                          subtitleText,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: palette.muted,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: '上一句',
                    onPressed: playback.previousSentence,
                    icon: Icon(Icons.skip_previous, color: palette.inkSoft),
                  ),
                  IconButton(
                    tooltip: playback.isPlaying ? '暂停' : '播放',
                    onPressed: playback.togglePlayPause,
                    icon: Icon(
                      playback.isPlaying
                          ? Icons.pause_circle
                          : Icons.play_circle,
                      size: 32,
                      color: palette.accent,
                    ),
                  ),
                  IconButton(
                    tooltip: '下一句',
                    onPressed: playback.nextSentence,
                    icon: Icon(Icons.skip_next, color: palette.inkSoft),
                  ),
                  IconButton(
                    tooltip: '关闭播放器',
                    onPressed: playback.stopAndClear,
                    icon: Icon(Icons.close, size: 18, color: palette.muted),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
