import 'package:flutter/material.dart';

import '../theme/organic.dart';
import 'disc.dart';

/// The disc and the app's name, as on the App Store art. The iOS launch
/// screen is a picture of this (ios/Runner/Assets.xcassets/LaunchImage),
/// so the launch and the first Flutter frame line up exactly.
class LaunchMark extends StatelessWidget {
  final Animation<double>? turns;

  const LaunchMark({super.key, this.turns});

  static const discSize = 168.0;

  @override
  Widget build(BuildContext context) {
    final c = Organic.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        RecordDisc(size: discSize, turns: turns),
        const SizedBox(height: 22),
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Text(
            'Instant Playlist',
            textScaler: TextScaler.noScaling,
            // It sits above the app's Material, so it sets every text
            // property itself.
            style: Organic.headingStyle(
              30,
              height: 1.2,
              color: c.text,
            ).copyWith(decoration: TextDecoration.none),
          ),
        ),
      ],
    );
  }
}

/// Covers the app for its first moment with the launch screen, turns the
/// disc once while the library starts loading, then fades away.
class LaunchCover extends StatefulWidget {
  final Widget child;

  const LaunchCover({super.key, required this.child});

  @override
  State<LaunchCover> createState() => _LaunchCoverState();
}

class _LaunchCoverState extends State<LaunchCover> with SingleTickerProviderStateMixin {
  late final AnimationController _intro = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1250),
  )..forward();

  /// One turn of the label over the first 900 ms…
  late final Animation<double> _turn = CurvedAnimation(
    parent: _intro,
    curve: const Interval(0, 0.72, curve: Curves.easeInOutCubic),
  );

  /// …then the cover fades out over the rest.
  late final Animation<double> _fade = Tween(begin: 1.0, end: 0.0).animate(
    CurvedAnimation(
      parent: _intro,
      curve: const Interval(0.72, 1, curve: Curves.easeOut),
    ),
  );

  @override
  void initState() {
    super.initState();
    _intro.addStatusListener((status) {
      if (status == AnimationStatus.completed) setState(() {});
    });
  }

  @override
  void dispose() {
    _intro.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = Organic.of(context);
    final still = MediaQuery.disableAnimationsOf(context);
    // The app stays at the same spot in the tree, so it keeps its state
    // when the cover goes.
    return Stack(
      children: [
        widget.child,
        if (!_intro.isCompleted)
          Positioned.fill(
            child: IgnorePointer(
              child: ExcludeSemantics(
                child: FadeTransition(
                  opacity: _fade,
                  child: ColoredBox(
                    color: c.bg,
                    child: Center(child: LaunchMark(turns: still ? null : _turn)),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
