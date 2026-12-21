import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';

import '../state/queue_player.dart';
import '../theme/organic.dart';
import 'accessibility.dart';
import 'disc.dart';
import 'organic.dart';
import 'seek_bar.dart';

/// Floating dark mini-player dock shown above the tab bar on Library and
/// Mix, so playback stays reachable wherever you are in the app. Tapping the
/// title calls [onOpen] (the Player). Swiping the title left skips to the
/// next song, right goes back. Screens it floats over pad their scroll
/// content by [clearanceOf].
class NowPlayingBar extends StatefulWidget {
  final QueuePlayer queuePlayer;
  final VoidCallback? onOpen;

  const NowPlayingBar({super.key, required this.queuePlayer, this.onOpen});

  /// Bottom padding a scrolling screen needs so its last row can scroll out
  /// from under the dock, at the default text size.
  static const dockClearance = 98.0;

  /// [dockClearance] for the current text size. The dock grows with larger
  /// text (the title takes two lines), so the space under a list has to grow
  /// with it or the last rows stay hidden behind the dock.
  static double clearanceOf(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    final bigText = scaler.scale(16) > 22;
    final title = scaler.scale(16) * 1.3 * (bigText ? 2 : 1);
    final subtitle = scaler.scale(12) * 1.4;
    // 12 pt padding round the dock, 12 pt under it, 12 pt above it.
    final dock = 24 + math.max(50.0, title + subtitle);
    return math.max(dockClearance, dock + 24);
  }

  @override
  State<NowPlayingBar> createState() => _NowPlayingBarState();
}

class _NowPlayingBarState extends State<NowPlayingBar> {
  /// How far the title has been dragged sideways.
  double _drag = 0;

  /// Which way the last swipe went, so the next title slides in from the
  /// opposite side.
  bool _forward = true;

  static const _commitDistance = 70.0;

  static const _nextAction = CustomSemanticsAction(label: 'Next song');
  static const _previousAction = CustomSemanticsAction(label: 'Previous song');

  void _skip({required bool forward}) {
    HapticFeedback.lightImpact();
    _forward = forward;
    forward ? widget.queuePlayer.next() : widget.queuePlayer.previous();
  }

  void _onDragEnd(DragEndDetails details) {
    final queuePlayer = widget.queuePlayer;
    final velocity = details.primaryVelocity ?? 0;
    final next = _drag < -_commitDistance || velocity < -600;
    final previous = _drag > _commitDistance || velocity > 600;
    if (next && queuePlayer.hasNext) {
      HapticFeedback.lightImpact();
      _forward = true;
      queuePlayer.next();
    } else if (previous && queuePlayer.hasPrevious) {
      HapticFeedback.lightImpact();
      _forward = false;
      queuePlayer.previous();
    }
    setState(() => _drag = 0);
  }

  @override
  Widget build(BuildContext context) {
    final c = Organic.of(context);
    final queuePlayer = widget.queuePlayer;
    final song = queuePlayer.currentSong;
    if (song == null) return const SizedBox.shrink();
    // Large text sizes get a second line instead of a cut-off title.
    final bigText = MediaQuery.textScalerOf(context).scale(16) > 22;
    final subtitleStyle = TextStyle(fontSize: 12, color: c.onCard.withValues(alpha: 0.7));

    final transitionTime = motion(context, const Duration(milliseconds: 260));
    final info = Column(
      key: ValueKey(song.filePath),
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          song.title,
          maxLines: bigText ? 2 : 1,
          overflow: TextOverflow.ellipsis,
          style: Organic.headingStyle(16, color: c.onCard, height: 1.3),
        ),
        // Only the time ticks; the rest of the dock stays put.
        ValueListenableBuilder<Duration>(
          valueListenable: queuePlayer.positionListenable,
          builder: (context, position, _) => Text(
            [
              if (song.isAppleMusic) 'Apple Music' else if (song.artist != null) song.artist!,
              formatDuration(position),
            ].join(' · '),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: subtitleStyle,
          ),
        ),
      ],
    );

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: c.cardDecoration(boxShadow: c.shadowLg),
      child: Row(
        children: [
          RingPlayButton(
            size: 50,
            innerSize: 38,
            progress: queuePlayer.progressListenable,
            playing: queuePlayer.isPlaying,
            onPressed: queuePlayer.togglePlayPause,
          ),
          const SizedBox(width: 12),
          Expanded(
            // One VoiceOver item for the song. The swipe to change song
            // becomes Next song / Previous song in the Actions rotor.
            child: Semantics(
              container: true,
              button: widget.onOpen != null,
              label: [
                'Now playing: ${song.title}',
                if (song.isAppleMusic) 'Apple Music' else if (song.artist != null) song.artist!,
              ].join(', '),
              hint: widget.onOpen == null ? null : 'Opens the player',
              onTap: widget.onOpen,
              customSemanticsActions: {
                if (queuePlayer.hasNext) _nextAction: () => _skip(forward: true),
                if (queuePlayer.hasPrevious) _previousAction: () => _skip(forward: false),
              },
              excludeSemantics: true,
              child: KeyboardFocus(
                enabled: widget.onOpen != null,
                onActivate: widget.onOpen,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: widget.onOpen,
                  onHorizontalDragUpdate: (d) => setState(() => _drag += d.delta.dx),
                  onHorizontalDragEnd: _onDragEnd,
                  onHorizontalDragCancel: () => setState(() => _drag = 0),
                  child: ClipRect(
                    child: AnimatedSlide(
                      // Follows the finger, then springs back once let go.
                      offset: Offset(_drag / 220, 0),
                      duration: _drag == 0 ? const Duration(milliseconds: 220) : Duration.zero,
                      curve: Curves.easeOutCubic,
                      child: AnimatedSwitcher(
                        duration: transitionTime,
                        transitionBuilder: (child, animation) {
                          final incoming = child.key == ValueKey(song.filePath);
                          final from = incoming == _forward ? 0.5 : -0.5;
                          return SlideTransition(
                            position: Tween(
                              begin: Offset(from, 0),
                              end: Offset.zero,
                            ).animate(animation),
                            child: FadeTransition(opacity: animation, child: child),
                          );
                        },
                        layoutBuilder: (current, previous) => Stack(
                          alignment: Alignment.centerLeft,
                          children: [...previous, ?current],
                        ),
                        child: info,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          RoundIconButton(
            icon: Icons.skip_previous_rounded,
            tooltip: 'Previous',
            kind: RoundButtonKind.ghost,
            color: c.onCard,
            size: 44,
            iconSize: 24,
            onPressed: withHaptic(queuePlayer.hasPrevious ? queuePlayer.previous : null, () {
              HapticFeedback.lightImpact();
              _forward = false;
            }),
          ),
          RoundIconButton(
            icon: Icons.skip_next_rounded,
            tooltip: 'Next',
            kind: RoundButtonKind.ghost,
            color: c.onCard,
            size: 44,
            iconSize: 24,
            onPressed: withHaptic(queuePlayer.hasNext ? queuePlayer.next : null, () {
              HapticFeedback.lightImpact();
              _forward = true;
            }),
          ),
        ],
      ),
    );
  }
}
