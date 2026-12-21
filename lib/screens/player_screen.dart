import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../layout/screen_layout.dart';
import '../models/song.dart';
import '../services/apple_services.dart';
import '../services/cover_colors.dart';
import '../state/library_store.dart';
import '../state/queue_player.dart';
import '../state/theme_settings.dart';
import '../theme/organic.dart';
import '../widgets/accessibility.dart';
import '../widgets/disc.dart';
import '../widgets/organic.dart';
import '../widgets/playback_controls.dart';
import '../widgets/seek_bar.dart';
import '../widgets/tag_actions.dart';

/// Full-screen view of the song that's playing. Unlike the Tag pad, which
/// lays out every tag as a toggle, this shows just the song's own tags,
/// each removable, with a picker for adding more.
///
/// When it's opened from the dock, [onClose] puts it back, and pulling it
/// down reports the distance through [onPull] and the let-go through
/// [onRelease], so the frame can move it with the finger.
class PlayerScreen extends StatefulWidget {
  final VoidCallback? onClose;
  final ValueChanged<double>? onPull;
  final ValueChanged<double>? onRelease;

  const PlayerScreen({super.key, this.onClose, this.onPull, this.onRelease});

  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen> {
  /// The disc hangs off the top-right corner, partly offscreen.
  static const _discSize = 330.0;
  static const _discTop = -30.0;

  /// Which way the title slides on a song change: next comes in from the
  /// right, previous from the left.
  String? _lastPath;
  int _lastOrder = 0;
  bool _forward = true;

  /// Cover-art colours for the disc, per song.
  String? _palettePath;
  (Color, Color)? _artColors;

  bool _pulling = false;

  Future<void> _showAddTagSheet(BuildContext context, Song song) async {
    final available =
        context.read<LibraryStore>().allTags.where((t) => !song.tags.contains(t)).toList()..sort();

    final picked = await showOrganicSheet<String>(
      context: context,
      label: 'Add a tag',
      builder: (context) => _AddTagSheet(available: available),
    );
    if (picked == null || !context.mounted) return;
    await addNewTag(context, song, picked);
  }

  void _showFullTitle(BuildContext context, Song song) {
    final c = Organic.of(context);
    showOrganicSheet<void>(
      context: context,
      label: 'Full title',
      builder: (context) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SelectableText(song.title, style: Organic.headingStyle(26, height: 1.15)),
            if (song.artist != null) ...[
              const SizedBox(height: 8),
              SelectableText(song.artist!, style: TextStyle(fontSize: 15, color: c.neutral700)),
            ],
          ],
        ),
      ),
    );
  }

  void _trackSongChange(QueuePlayer queuePlayer, Song song) {
    if (song.filePath == _lastPath) return;
    final order = queuePlayer.playOrderIndex;
    if (_lastPath != null) _forward = order >= _lastOrder;
    _lastPath = song.filePath;
    _lastOrder = order;
  }

  void _loadPalette(Song song, bool fromArt) {
    final path = fromArt ? song.filePath : null;
    if (path == _palettePath) return;
    _palettePath = path;
    _artColors = null;
    if (path == null) return;
    CoverColors.of(path).then((colors) {
      if (mounted && _palettePath == path) setState(() => _artColors = colors);
    });
  }

  /// Turns a downward pull at the top of the list into moving the sheet.
  bool _onScroll(ScrollNotification n) {
    final onPull = widget.onPull;
    if (onPull == null) return false;
    if (n is OverscrollNotification && n.dragDetails != null && n.overscroll < 0) {
      _pulling = true;
      onPull(-n.overscroll);
    } else if (n is ScrollUpdateNotification && _pulling && n.dragDetails != null) {
      onPull(-(n.scrollDelta ?? 0));
    } else if (n is ScrollEndNotification && _pulling) {
      _pulling = false;
      widget.onRelease?.call(n.dragDetails?.primaryVelocity ?? 0);
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final c = Organic.of(context);
    final libraryStore = context.watch<LibraryStore>();
    final queuePlayer = context.watch<QueuePlayer>();
    final fromArt = context.select<ThemeSettings, bool>((t) => t.discFromArt);
    final library = libraryStore.songs;
    final playing = queuePlayer.currentSong;

    if (playing == null) {
      if (library.isEmpty) {
        return const EmptyState(text: 'Nothing playing. Add songs in the Library tab.');
      }
      return EmptyState(
        title: 'Nothing playing',
        text: 'Start with the whole library, or pick a song in the Library tab.',
        action: FilledButton(
          onPressed: () => queuePlayer.setQueue(library),
          child: const Text('Play library'),
        ),
      );
    }

    final current = currentLibraryCopy(libraryStore, playing);
    _trackSongChange(queuePlayer, current);
    _loadPalette(current, fromArt);
    final colors = _artColors;
    final palette = colors == null ? null : CoverColors.palette(colors, c);

    PlayerDisc disc(double size) => PlayerDisc(
      size: size,
      progress: queuePlayer.progressListenable,
      spinning: queuePlayer.isPlaying,
      palette: palette,
    );

    final details = _Details(
      song: current,
      forward: _forward,
      queuePlayer: queuePlayer,
      onTitleTap: () => _showFullTitle(context, current),
      onRemoveTag: (tag) => removeTagWithUndo(context, current, tag),
      onAddTag: () => _showAddTagSheet(context, current),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final landscape = isLandscapeBox(constraints);
        final physics = widget.onPull == null ? null : const ClampingScrollPhysics();
        final header = _Header(
          queuePlayer: queuePlayer,
          onClose: widget.onClose,
          onPull: widget.onPull,
          onRelease: widget.onRelease,
        );

        if (landscape) {
          // The disc on the left, everything else in a column beside it.
          final discSize = (constraints.maxHeight - 40).clamp(160.0, 300.0);
          return SafeArea(
            bottom: false,
            child: Row(
              children: [
                SizedBox(
                  width: discSize + 40,
                  child: GestureDetector(
                    // Pulling the Player down is a touch gesture only;
                    // VoiceOver has the Close button and the scrub.
                    excludeFromSemantics: true,
                    behavior: HitTestBehavior.opaque,
                    onVerticalDragUpdate: widget.onPull == null
                        ? null
                        : (d) => widget.onPull!(d.delta.dy),
                    onVerticalDragEnd: widget.onRelease == null
                        ? null
                        : (d) => widget.onRelease!(d.primaryVelocity ?? 0),
                    child: Center(child: disc(discSize)),
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      header,
                      Expanded(
                        child: NotificationListener<ScrollNotification>(
                          onNotification: _onScroll,
                          child: ListView(
                            physics: physics,
                            padding: const EdgeInsets.fromLTRB(6, 4, 14, 14),
                            children: [details],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        }

        final topInset = MediaQuery.paddingOf(context).top;
        return Stack(
          children: [
            Positioned(right: -70, top: _discTop, child: disc(_discSize)),
            SafeArea(
              bottom: false,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  header,
                  Expanded(
                    child: NotificationListener<ScrollNotification>(
                      onNotification: _onScroll,
                      child: ListView(
                        physics: physics,
                        padding: EdgeInsets.fromLTRB(
                          14,
                          // Start the title just below the disc, wherever the
                          // status bar puts the top of this column.
                          (_discTop + _discSize + 4 - topInset - 44).clamp(16.0, double.infinity),
                          14,
                          14,
                        ),
                        children: [details],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

/// "Now playing · 3 of 18", with a Close button when the Player came up
/// from the dock. Dragging it down pulls the Player down.
class _Header extends StatelessWidget {
  final QueuePlayer queuePlayer;
  final VoidCallback? onClose;
  final ValueChanged<double>? onPull;
  final ValueChanged<double>? onRelease;

  const _Header({required this.queuePlayer, this.onClose, this.onPull, this.onRelease});

  @override
  Widget build(BuildContext context) {
    final c = Organic.of(context);
    final parts = [
      'Now playing · ${queuePlayer.playOrderIndex + 1} of ${queuePlayer.queueLength}',
      if (queuePlayer.shuffle) 'shuffled',
    ];
    final text = parts.join(' · ').toUpperCase();
    // Said in sentence case, so VoiceOver doesn't spell out the capitals.
    final spoken = parts.join(', ').replaceAll(' · ', ', ');
    return GestureDetector(
      excludeFromSemantics: true,
      behavior: HitTestBehavior.opaque,
      onVerticalDragUpdate: onPull == null ? null : (d) => onPull!(d.delta.dy),
      onVerticalDragEnd: onRelease == null ? null : (d) => onRelease!(d.primaryVelocity ?? 0),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44),
        child: Padding(
          padding: EdgeInsets.fromLTRB(22, 4, onClose == null ? 22 : 8, 4),
          child: Row(
            children: [
              Expanded(
                child: Semantics(
                  container: true,
                  header: true,
                  child: Text(
                    text,
                    semanticsLabel: spoken,
                    style: Organic.eyebrowStyle(c.accent700),
                  ),
                ),
              ),
              if (onClose != null)
                IconButton(
                  tooltip: 'Close player',
                  icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 30),
                  onPressed: onClose,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Title, artist, seek bar, transport and the tags card.
class _Details extends StatelessWidget {
  final Song song;
  final bool forward;
  final QueuePlayer queuePlayer;
  final VoidCallback onTitleTap;
  final ValueChanged<String> onRemoveTag;
  final VoidCallback onAddTag;

  const _Details({
    required this.song,
    required this.forward,
    required this.queuePlayer,
    required this.onTitleTap,
    required this.onRemoveTag,
    required this.onAddTag,
  });

  @override
  Widget build(BuildContext context) {
    final c = Organic.of(context);
    final tags = song.tags.toList()..sort();
    final status = [
      if (queuePlayer.shuffle) 'Shuffle on',
      switch (queuePlayer.loopMode) {
        LoopMode.off => null,
        LoopMode.all => 'Repeating the queue',
        LoopMode.one => 'Repeating this song',
      },
    ].whereType<String>().join(' · ');

    // On a song change the old title slides out and the new one in.
    final title = AnimatedSwitcher(
      duration: motion(context, const Duration(milliseconds: 320)),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      layoutBuilder: (current, previous) =>
          Stack(alignment: Alignment.topLeft, children: [...previous, ?current]),
      transitionBuilder: (child, animation) {
        final incoming = child.key == ValueKey(song.filePath);
        final from = (incoming == forward) ? 0.35 : -0.35;
        return ClipRect(
          child: SlideTransition(
            position: Tween(begin: Offset(from, 0), end: Offset.zero).animate(animation),
            child: FadeTransition(opacity: animation, child: child),
          ),
        );
      },
      child: Column(
        key: ValueKey(song.filePath),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            container: true,
            button: true,
            label: song.title,
            hint: 'Shows the whole title',
            onTap: onTitleTap,
            excludeSemantics: true,
            child: KeyboardFocus(
              onActivate: onTitleTap,
              borderRadius: BorderRadius.circular(8),
              child: GestureDetector(
                onTap: onTitleTap,
                child: Text(
                  song.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Organic.headingStyle(30, height: 1.1),
                ),
              ),
            ),
          ),
          if (song.artist != null || song.isAppleMusic)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Row(
                children: [
                  if (song.isAppleMusic) const AppleMusicMark(),
                  if (song.artist != null)
                    Flexible(
                      child: MarqueeText(
                        song.artist!,
                        style: TextStyle(fontSize: 15, color: c.neutral700),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // The tags card is 8px wider than this text column.
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              title,
              const SizedBox(height: 20),
              SeekBar(queuePlayer: queuePlayer),
              const SizedBox(height: 12),
              PlaybackControls(queuePlayer: queuePlayer, showModes: true),
              AnimatedSize(
                duration: motion(context, const Duration(milliseconds: 200)),
                child: status.isEmpty
                    ? const SizedBox(width: double.infinity, height: 18)
                    : Padding(
                        padding: const EdgeInsets.only(top: 8, bottom: 10),
                        child: Text(
                          status,
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 13, color: c.neutral700),
                        ),
                      ),
              ),
            ],
          ),
        ),
        _TagsCard(
          tags: tags,
          note: song.isAppleMusic ? (iCloudTagsEnabled ? 'Kept in iCloud' : 'Kept in the app') : null,
          onRemove: onRemoveTag,
          onAdd: onAddTag,
        ),
      ],
    );
  }
}

class _TagsCard extends StatelessWidget {
  final List<String> tags;
  final ValueChanged<String> onRemove;
  final VoidCallback onAdd;

  /// Where the tags live, when it's not the song file.
  final String? note;

  const _TagsCard({required this.tags, required this.onRemove, required this.onAdd, this.note});

  @override
  Widget build(BuildContext context) {
    final c = Organic.of(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 16),
      decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(28)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Expanded(
                child: Semantics(
                  container: true,
                  header: true,
                  child: Text.rich(
                    TextSpan(
                      text: 'Tags',
                      style: Organic.headingStyle(18),
                      children: [
                        if (note != null)
                          TextSpan(
                            text: ' · $note',
                            style: TextStyle(fontSize: 12, color: c.neutral700),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              Flexible(
                child: Text(
                  '${tags.length} on this song',
                  textAlign: TextAlign.end,
                  style: TextStyle(fontSize: 12, color: c.neutral700),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (final tag in tags) TagPill(tag: tag, onRemove: () => onRemove(tag)),
              if (tags.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(right: 4),
                  child: Text('No tags yet.', style: TextStyle(fontSize: 13, color: c.neutral700)),
                ),
              PillButton(label: '+ Add tag', onTap: onAdd),
            ],
          ),
        ],
      ),
    );
  }
}

/// Lists the library's other tags; "New tag…" turns into an inline field.
/// Pops with the chosen or typed tag name.
class _AddTagSheet extends StatefulWidget {
  final List<String> available;

  const _AddTagSheet({required this.available});

  @override
  State<_AddTagSheet> createState() => _AddTagSheetState();
}

class _AddTagSheetState extends State<_AddTagSheet> {
  bool _typing = false;

  @override
  Widget build(BuildContext context) {
    final c = Organic.of(context);
    return ListView(
      shrinkWrap: true,
      children: [
        if (_typing)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: TextField(
              autofocus: true,
              textInputAction: TextInputAction.done,
              decoration: const InputDecoration(hintText: 'New tag, e.g. family-road-trip'),
              onSubmitted: (value) => Navigator.of(context).pop(value),
            ),
          )
        else
          SheetRow(
            filled: true,
            padding: const EdgeInsets.all(12),
            semanticLabel: 'New tag',
            onTap: () => setState(() => _typing = true),
            child: Row(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(color: c.accent, shape: BoxShape.circle),
                  child: Icon(Icons.add_rounded, size: 20, color: c.neutral100),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Text(
                    'New tag…',
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: 2),
        for (final tag in widget.available)
          SheetRow(
            onTap: () => Navigator.of(context).pop(tag),
            child: Text(tag, style: const TextStyle(fontSize: 15)),
          ),
      ],
    );
  }
}
