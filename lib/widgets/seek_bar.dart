import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../state/queue_player.dart';
import '../theme/organic.dart';
import 'accessibility.dart';

String formatDuration(Duration d) {
  final minutes = d.inMinutes.toString();
  final seconds = d.inSeconds.remainder(60).toString().padLeft(2, '0');
  return '$minutes:$seconds';
}

/// The Player's seek bar: a thick rounded track with a ringed thumb, elapsed
/// time on the left and time remaining on the right. Tap anywhere on the
/// track to jump there, or drag the thumb.
///
/// To VoiceOver it's an adjustable "Playback position, 1:23 of 3:45": swipe
/// up or down to skip 10 seconds. With a keyboard, → and ← do the same.
///
/// [dark] is the slimmer variant for the dark cards (the Tag tab's
/// transport), styled after the media notification mock: a peach fill on a
/// translucent track, and total length on the right instead of time
/// remaining.
class SeekBar extends StatefulWidget {
  final QueuePlayer queuePlayer;
  final bool dark;

  const SeekBar({super.key, required this.queuePlayer, this.dark = false});

  @override
  State<SeekBar> createState() => _SeekBarState();
}

class _SeekBarState extends State<SeekBar> {
  /// While dragging, the thumb follows the finger; the seek is sent on
  /// release so position ticks don't fight the drag.
  double? _dragFraction;

  bool get _seekable => widget.queuePlayer.duration > Duration.zero;

  double _fractionAt(Offset local, double width) => (local.dx / width).clamp(0.0, 1.0);

  void _seekTo(double fraction) {
    final duration = widget.queuePlayer.duration;
    widget.queuePlayer.seek(duration * fraction);
  }

  void _grab(double fraction) {
    HapticFeedback.selectionClick();
    setState(() => _dragFraction = fraction);
  }

  static const _step = Duration(seconds: 10);

  /// Skips [by] from [from], kept inside the song.
  void _skip(Duration from, Duration by) {
    final duration = widget.queuePlayer.duration;
    var to = from + by;
    if (to < Duration.zero) to = Duration.zero;
    if (to > duration) to = duration;
    HapticFeedback.selectionClick();
    widget.queuePlayer.seek(to);
  }

  void _release(double fraction) {
    HapticFeedback.selectionClick();
    _seekTo(fraction);
    setState(() => _dragFraction = null);
  }

  @override
  Widget build(BuildContext context) {
    // Only this bar rebuilds on each position tick.
    return ValueListenableBuilder<Duration>(
      valueListenable: widget.queuePlayer.positionListenable,
      builder: (context, position, _) => _build(context, position),
    );
  }

  Widget _build(BuildContext context, Duration livePosition) {
    final c = Organic.of(context);
    final queuePlayer = widget.queuePlayer;
    final duration = queuePlayer.duration;
    final fraction = _dragFraction ?? queuePlayer.progressAt(livePosition);
    final position = _dragFraction == null ? livePosition : duration * fraction;
    final remaining = duration - position;
    final dark = widget.dark;
    final trackHeight = dark ? 6.0 : 8.0;
    final thumbSize = dark ? 14.0 : 20.0;
    final fillColor = dark ? c.cardAccent : c.accent;
    final labelStyle = dark
        ? TextStyle(fontSize: 11, color: c.onCard.withValues(alpha: 0.75))
        : TextStyle(fontSize: 12, color: c.neutral700);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            String spoken(Duration at) => '${formatDuration(at)} of ${formatDuration(duration)}';
            final canBack = _seekable && position > Duration.zero;
            final canAhead = _seekable && position < duration;
            Duration clamp(Duration d) =>
                d < Duration.zero ? Duration.zero : (d > duration ? duration : d);
            return Semantics(
              container: true,
              slider: true,
              label: 'Playback position',
              value: spoken(position),
              increasedValue: canAhead ? spoken(clamp(position + _step)) : null,
              decreasedValue: canBack ? spoken(clamp(position - _step)) : null,
              onIncrease: canAhead ? () => _skip(position, _step) : null,
              onDecrease: canBack ? () => _skip(position, -_step) : null,
              excludeSemantics: true,
              child: KeyboardFocus(
                enabled: _seekable,
                borderRadius: BorderRadius.circular(999),
                keys: {
                  const SingleActivator(LogicalKeyboardKey.arrowRight): () =>
                      _skip(widget.queuePlayer.position, _step),
                  const SingleActivator(LogicalKeyboardKey.arrowLeft): () =>
                      _skip(widget.queuePlayer.position, -_step),
                },
                child: GestureDetector(
                  excludeFromSemantics: true,
                  behavior: HitTestBehavior.opaque,
                  onTapUp: _seekable ? (d) => _seekTo(_fractionAt(d.localPosition, width)) : null,
                  onHorizontalDragStart: _seekable
                      ? (d) => _grab(_fractionAt(d.localPosition, width))
                      : null,
                  onHorizontalDragUpdate: _seekable
                      ? (d) => setState(() => _dragFraction = _fractionAt(d.localPosition, width))
                      : null,
                  onHorizontalDragEnd: _seekable
                      ? (_) => _release(_dragFraction ?? fraction)
                      : null,
                  onHorizontalDragCancel: () => setState(() => _dragFraction = null),
                  child: SizedBox(
                    height: dark ? 22 : 24,
                    child: Stack(
                      clipBehavior: Clip.none,
                      alignment: Alignment.centerLeft,
                      children: [
                        Container(
                          height: trackHeight,
                          decoration: BoxDecoration(
                            color: dark ? c.onCard.withValues(alpha: 0.18) : c.neutral300,
                            borderRadius: BorderRadius.circular(999),
                            border: dark ? null : c.controlOutline,
                          ),
                        ),
                        Container(
                          height: trackHeight,
                          width: width * fraction,
                          decoration: BoxDecoration(
                            color: fillColor,
                            borderRadius: BorderRadius.circular(999),
                          ),
                        ),
                        Positioned(
                          left: width * fraction - thumbSize / 2,
                          child: Container(
                            width: thumbSize,
                            height: thumbSize,
                            decoration: BoxDecoration(
                              color: dark ? c.onCard : c.accent,
                              shape: BoxShape.circle,
                              boxShadow: dark
                                  ? null
                                  : [BoxShadow(color: c.bg, spreadRadius: 4), ...c.shadowSm],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        ),
        SizedBox(height: dark ? 0 : 4),
        // The times are in the seek bar's spoken value already.
        ExcludeSemantics(
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(formatDuration(position), style: labelStyle),
              Text(
                dark
                    ? formatDuration(duration)
                    : '-${formatDuration(remaining.isNegative ? Duration.zero : remaining)}',
                style: labelStyle,
              ),
            ],
          ),
        ),
      ],
    );
  }
}
