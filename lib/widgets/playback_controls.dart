import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../state/queue_player.dart';
import '../theme/organic.dart';
import 'organic.dart';

/// The Player's centred transport: outlined prev / big accent play-pause /
/// outlined next, bound to a [QueuePlayer]. With [showModes], shuffle and
/// repeat sit at either end. [compact] is the smaller set for side panels.
class PlaybackControls extends StatelessWidget {
  final QueuePlayer queuePlayer;
  final bool compact;
  final bool showModes;

  const PlaybackControls({
    super.key,
    required this.queuePlayer,
    this.compact = false,
    this.showModes = false,
  });

  @override
  Widget build(BuildContext context) {
    final c = Organic.of(context);
    final skip = compact ? 46.0 : 54.0;
    final play = compact ? 64.0 : 78.0;
    final gap = compact ? 14.0 : 22.0;
    final controls = [
      RoundIconButton(
        icon: Icons.skip_previous_rounded,
        tooltip: 'Previous',
        size: skip,
        iconSize: compact ? 22 : 26,
        onPressed: withHaptic(
          queuePlayer.hasPrevious ? queuePlayer.previous : null,
          HapticFeedback.lightImpact,
        ),
      ),
      SizedBox(width: gap),
      RoundIconButton(
        icon: Icons.play_arrow_rounded,
        tooltip: queuePlayer.isPlaying ? 'Pause' : 'Play',
        kind: RoundButtonKind.primary,
        size: play,
        iconSize: compact ? 30 : 36,
        shadow: c.shadowMd,
        onPressed: withHaptic(queuePlayer.togglePlayPause, HapticFeedback.mediumImpact),
        child: PlayPauseIcon(playing: queuePlayer.isPlaying),
      ),
      SizedBox(width: gap),
      RoundIconButton(
        icon: Icons.skip_next_rounded,
        tooltip: 'Next',
        size: skip,
        iconSize: compact ? 22 : 26,
        onPressed: withHaptic(
          queuePlayer.hasNext ? queuePlayer.next : null,
          HapticFeedback.lightImpact,
        ),
      ),
    ];
    if (!showModes) return Row(mainAxisSize: MainAxisSize.min, children: controls);
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        _ModeButton(
          icon: Icons.shuffle_rounded,
          tooltip: queuePlayer.shuffle ? 'Shuffle on' : 'Shuffle off',
          label: 'Shuffle',
          toggled: queuePlayer.shuffle,
          on: queuePlayer.shuffle,
          onPressed: queuePlayer.canShuffleAndRepeat
              ? () => queuePlayer.setShuffle(!queuePlayer.shuffle)
              : null,
        ),
        Row(mainAxisSize: MainAxisSize.min, children: controls),
        _ModeButton(
          icon: queuePlayer.loopMode == LoopMode.one
              ? Icons.repeat_one_rounded
              : Icons.repeat_rounded,
          tooltip: switch (queuePlayer.loopMode) {
            LoopMode.off => 'Repeat off',
            LoopMode.all => 'Repeating the queue',
            LoopMode.one => 'Repeating this song',
          },
          label: 'Repeat',
          value: switch (queuePlayer.loopMode) {
            LoopMode.off => 'Off',
            LoopMode.all => 'All songs',
            LoopMode.one => 'This song',
          },
          on: queuePlayer.loopMode != LoopMode.off,
          onPressed: queuePlayer.canShuffleAndRepeat ? queuePlayer.cycleLoopMode : null,
        ),
      ],
    );
  }
}

/// Shuffle or repeat: a plain icon when off, on a soft accent disc when on.
/// Shuffle reads as a switch ("Shuffle, off"); repeat as a button with a
/// value ("Repeat, All songs").
class _ModeButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final String label;
  final String? value;
  final bool? toggled;
  final bool on;

  /// Null when the queue has Apple Music songs (see
  /// [QueuePlayer.canShuffleAndRepeat]): the button is dimmed.
  final VoidCallback? onPressed;

  const _ModeButton({
    required this.icon,
    required this.tooltip,
    required this.label,
    this.value,
    this.toggled,
    required this.on,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final c = Organic.of(context);
    final enabled = onPressed != null;
    void press() {
      HapticFeedback.selectionClick();
      onPressed?.call();
    }

    return Semantics(
      container: true,
      button: toggled == null,
      toggled: toggled,
      enabled: enabled,
      label: label,
      value: value,
      hint: !enabled
          ? 'Not available while Apple Music songs are in the queue'
          : value == null
          ? null
          : 'Double-tap to change',
      onTap: enabled ? press : null,
      excludeSemantics: true,
      child: SizedBox.square(
        dimension: 44,
        child: Material(
          color: on ? c.accent200 : Colors.transparent,
          shape: const CircleBorder(),
          clipBehavior: Clip.antiAlias,
          child: Tooltip(
            message: tooltip,
            child: InkWell(
              onTap: enabled ? press : null,
              child: Icon(
                icon,
                size: 22,
                color: on
                    ? c.accent800
                    : enabled
                    ? c.neutral700
                    : c.neutral700.withValues(alpha: 0.38),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
