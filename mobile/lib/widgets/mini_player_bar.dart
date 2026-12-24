// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../screens/listening_player_screen.dart';
import '../state/mobile_app_state.dart';

class MiniPlayerBar extends StatelessWidget {
  const MiniPlayerBar({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<MobileAppState>();
    final playback = state.playback;
    final episode = playback.currentEpisode;
    if (episode == null) return const SizedBox.shrink();

    final cs = Theme.of(context).colorScheme;
    final subtitleText = playback.subtitles.isNotEmpty &&
            playback.activeSentenceIndex < playback.subtitles.length
        ? playback.subtitles[playback.activeSentenceIndex].text
        : episode.series;

    return Material(
      color: cs.primaryContainer,
      elevation: 2,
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
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Row(
            children: [
              Icon(Icons.headphones, color: cs.onPrimaryContainer),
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
                        color: cs.onPrimaryContainer,
                        fontSize: 13.5,
                      ),
                    ),
                    Text(
                      subtitleText,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: cs.onPrimaryContainer.withValues(alpha: 0.8),
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: '上一句',
                onPressed: playback.previousSentence,
                icon: Icon(Icons.skip_previous, color: cs.onPrimaryContainer),
              ),
              IconButton(
                tooltip: playback.isPlaying ? '暂停' : '播放',
                onPressed: playback.togglePlayPause,
                icon: Icon(
                  playback.isPlaying ? Icons.pause_circle : Icons.play_circle,
                  size: 30,
                  color: cs.onPrimaryContainer,
                ),
              ),
              IconButton(
                tooltip: '下一句',
                onPressed: playback.nextSentence,
                icon: Icon(Icons.skip_next, color: cs.onPrimaryContainer),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
