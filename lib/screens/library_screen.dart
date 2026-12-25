import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../models/song.dart';
import '../services/library_service.dart';
import '../state/apple_music_store.dart';
import '../state/library_store.dart';
import '../state/queue_player.dart';
import '../theme/organic.dart';
import '../widgets/accessibility.dart';
import '../widgets/folder_actions.dart';
import '../widgets/now_playing_bar.dart';
import '../widgets/organic.dart';
import 'apple_music_screen.dart';
import 'settings_screen.dart';
import 'setup_screen.dart';

class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key});

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  bool _loading = false;
  bool _searching = false;

  /// Showing the Apple Music half of the library rather than the files.
  bool _appleMusicSide = false;
  final _query = TextEditingController();

  /// Waits for a pause in typing before saying how many songs were found.
  Timer? _announceResults;

  @override
  void dispose() {
    _announceResults?.cancel();
    _query.dispose();
    super.dispose();
  }

  void _closeSearch() {
    _announceResults?.cancel();
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _searching = false;
      _query.clear();
    });
  }

  void _onQueryChanged(String query) {
    setState(() {});
    _announceResults?.cancel();
    if (query.trim().isEmpty) return;
    _announceResults = Timer(const Duration(milliseconds: 800), () {
      if (!mounted) return;
      final n = _matching(context.read<LibraryStore>().songs, _query.text).length;
      announce(context, switch (n) {
        0 => 'No songs found',
        1 => '1 song found',
        _ => '$n songs found',
      });
    });
  }

  /// Songs whose title, artist or any tag contains the query.
  static List<Song> _matching(List<Song> songs, String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return songs;
    bool has(String? text) => text != null && text.toLowerCase().contains(q);
    return songs.where((s) => has(s.title) || has(s.artist) || s.tags.any(has)).toList();
  }

  Future<void> _addSongs() async {
    setState(() => _loading = true);
    try {
      final picked = await LibraryService.pickSongs();
      if (!mounted) return;
      context.read<LibraryStore>().addSongs(picked);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Couldn't add songs: $e")));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _addFolder() async {
    final folder = await pickFolderWithFeedback(context);
    if (folder == null || !mounted) return;
    setState(() => _loading = true);
    await context.read<LibraryStore>().addFolder(folder);
    if (!mounted) return;
    setState(() => _loading = false);
  }

  void _openAppleMusic() =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const AppleMusicScreen()));

  Future<void> _showAddSheet() async {
    final appleMusic = context.read<AppleMusicStore>().isSupported;
    // iOS and Android hand back individually picked songs as throwaway
    // copies, so tags wouldn't reach the originals; a picked folder is
    // tagged in place.
    if (Platform.isAndroid || (Platform.isIOS && !appleMusic)) return _addFolder();
    final c = Organic.of(context);
    final choice = await showOrganicSheet<_AddChoice>(
      context: context,
      label: 'Add music',
      builder: (context) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SheetRow(
            filled: true,
            padding: const EdgeInsets.all(12),
            onTap: () => Navigator.of(context).pop(_AddChoice.folder),
            child: _AddOption(
              icon: Icons.folder_open_rounded,
              background: c.accent2_200,
              foreground: c.accent2_800,
              title: 'Add a folder',
              subtitle: 'New files added to it later are picked up automatically',
            ),
          ),
          const SizedBox(height: 4),
          if (Platform.isIOS)
            SheetRow(
              padding: const EdgeInsets.all(12),
              onTap: () => Navigator.of(context).pop(_AddChoice.appleMusic),
              child: _AddOption(
                icon: Icons.music_note_rounded,
                background: c.accent200,
                foreground: c.accent800,
                title: 'Apple Music',
                subtitle: 'Your library and playlists',
              ),
            )
          else
            SheetRow(
              padding: const EdgeInsets.all(12),
              onTap: () => Navigator.of(context).pop(_AddChoice.files),
              child: _AddOption(
                icon: Icons.music_note_rounded,
                background: c.accent200,
                foreground: c.accent800,
                title: 'Add individual songs',
              ),
            ),
        ],
      ),
    );
    if (choice == _AddChoice.folder) {
      await _addFolder();
    } else if (choice == _AddChoice.files) {
      await _addSongs();
    } else if (choice == _AddChoice.appleMusic) {
      _openAppleMusic();
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = Organic.of(context);
    final libraryStore = context.watch<LibraryStore>();
    final appleMusic = context.watch<AppleMusicStore>();
    final split = libraryStore.appleMusicSongs.isNotEmpty && libraryStore.fileSongs.isNotEmpty;
    final onAppleMusic = split ? _appleMusicSide : libraryStore.fileSongs.isEmpty;
    final library = !split
        ? libraryStore.songs
        : onAppleMusic
        ? libraryStore.appleMusicSongs
        : libraryStore.fileSongs;
    final untagged = library.where((s) => s.tags.isEmpty).length;
    final tagCount = split
        ? library.expand((s) => s.tags).toSet().length
        : libraryStore.allTags.length;
    final queuePlayer = context.watch<QueuePlayer>();
    // Searching looks on both sides, files and Apple Music.
    final songs = _searching && _query.text.trim().isNotEmpty
        ? _matching(libraryStore.songs, _query.text)
        : library;

    return SafeArea(
      bottom: false,
      // At the largest text sizes the title, buttons and counts could fill
      // the screen; they get at most half of it and scroll inside that.
      child: LayoutBuilder(
        builder: (context, constraints) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ConstrainedBox(
              constraints: BoxConstraints(maxHeight: constraints.maxHeight / 2),
              child: SingleChildScrollView(
                primary: false,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_searching)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
                        child: Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _query,
                                autofocus: true,
                                textInputAction: TextInputAction.search,
                                onChanged: _onQueryChanged,
                                style: const TextStyle(fontSize: 15),
                                decoration: InputDecoration(
                                  hintText: 'Songs, artists or tags',
                                  prefixIcon: Icon(Icons.search_rounded, color: c.neutral700),
                                  filled: true,
                                  fillColor: c.surface,
                                  contentPadding: const EdgeInsets.symmetric(vertical: 14),
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(999),
                                    borderSide: BorderSide.none,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 4),
                            TextButton(onPressed: _closeSearch, child: const Text('Cancel')),
                          ],
                        ),
                      )
                    else
                      _LibraryHeader(
                        title: Semantics(
                          container: true,
                          header: true,
                          child: Text('Library', style: Organic.headingStyle(30)),
                        ),
                        actions: [
                          IconButton(
                            tooltip: 'Search',
                            icon: const Icon(Icons.search_rounded),
                            onPressed: () => setState(() => _searching = true),
                          ),
                          IconButton(
                            tooltip: 'Settings',
                            icon: const Icon(Icons.settings_outlined),
                            onPressed: () => Navigator.of(
                              context,
                            ).push(MaterialPageRoute<void>(builder: (_) => const SettingsScreen())),
                          ),
                          const SizedBox(width: 4),
                          Semantics(
                            container: true,
                            button: true,
                            label: 'Add',
                            hint: Platform.isAndroid || (Platform.isIOS && !appleMusic.isSupported)
                                ? 'Adds a music folder'
                                : 'Adds music',
                            onTap: _showAddSheet,
                            excludeSemantics: true,
                            child: FilledButton(
                              onPressed: _showAddSheet,
                              child: const Text('+ Add'),
                            ),
                          ),
                        ],
                      ),
                    if (libraryStore.isScanning && libraryStore.scanTotal > 0 && !_searching)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(22, 0, 14, 8),
                        child: Text(
                          'Reading your music folder… '
                          '${libraryStore.scanDone} of ${libraryStore.scanTotal}',
                          style: TextStyle(
                            fontSize: 13,
                            color: c.accent700,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    if (library.isNotEmpty && !_searching)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(22, 0, 14, 10),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                '${songsText(library.length)} · ${tagCount == 1 ? '1 tag' : '$tagCount tags'}',
                                style: TextStyle(fontSize: 13, color: c.neutral700),
                              ),
                            ),
                            PillButton(
                              label: 'Shuffle',
                              hint: 'Plays the whole library in random order',
                              icon: Icons.shuffle_rounded,
                              color: c.surface,
                              onTap: () {
                                HapticFeedback.selectionClick();
                                queuePlayer.setQueue([...library]..shuffle());
                              },
                            ),
                          ],
                        ),
                      ),
                    if (split && !_searching)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
                        child: SegmentedButton<bool>(
                          showSelectedIcon: false,
                          segments: [
                            ButtonSegment(
                              value: false,
                              label: Text(
                                'On this phone · ${libraryStore.fileSongs.length}',
                                textAlign: TextAlign.center,
                              ),
                            ),
                            ButtonSegment(
                              value: true,
                              label: Text(
                                'Apple Music · ${libraryStore.appleMusicSongs.length}',
                                textAlign: TextAlign.center,
                              ),
                            ),
                          ],
                          selected: {_appleMusicSide},
                          onSelectionChanged: (v) => setState(() => _appleMusicSide = v.first),
                        ),
                      ),
                    if (library.isNotEmpty && !_searching && (split || onAppleMusic))
                      Padding(
                        padding: const EdgeInsets.fromLTRB(22, 0, 22, 10),
                        child: Text(
                          [
                            onAppleMusic
                                ? 'Apple Music songs can’t be written to, so their tags are kept in '
                                      'the app${appleMusic.cloud.name == 'available' ? ' and synced with iCloud' : ''}.'
                                : 'Tags are written into the song files on this phone.',
                            if (untagged > 0)
                              '$untagged of ${library.length} songs have no tags yet.',
                          ].join(' '),
                          style: TextStyle(fontSize: 12, color: c.neutral700),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: library.isEmpty && (_loading || libraryStore.isScanning)
                  ? const _PlaceholderRows()
                  : library.isEmpty
                  ? EmptyState(
                      title: 'No songs yet',
                      text: 'Bring in the music you already have.',
                      action: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          FilledButton.icon(
                            onPressed: _addFolder,
                            icon: const Icon(Icons.folder_open_rounded),
                            label: const Text('Add a folder'),
                          ),
                          if (appleMusic.isSupported) ...[
                            const SizedBox(height: 8),
                            OutlinedButton.icon(
                              onPressed: _openAppleMusic,
                              icon: const Icon(Icons.music_note_rounded),
                              label: const Text('Connect Apple Music'),
                            ),
                          ],
                          const SizedBox(height: 4),
                          TextButton(
                            onPressed: () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => const SetupScreen(replay: true),
                              ),
                            ),
                            child: const Text('How does tagging work?'),
                          ),
                        ],
                      ),
                    )
                  : songs.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.fromLTRB(26, 28, 26, 0),
                      child: Text(
                        'No songs, artists or tags match "${_query.text.trim()}".',
                        style: TextStyle(fontSize: 14, color: c.neutral700),
                      ),
                    )
                  : ListView.builder(
                      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                      padding: EdgeInsets.fromLTRB(
                        14,
                        0,
                        14,
                        queuePlayer.currentSong == null ? 16 : NowPlayingBar.clearanceOf(context),
                      ),
                      itemCount: songs.length,
                      itemBuilder: (context, index) {
                        final song = songs[index];
                        final isCurrent = queuePlayer.currentSong?.filePath == song.filePath;
                        return _SongRow(
                          song: song,
                          isCurrent: isCurrent,
                          playing: isCurrent && queuePlayer.isPlaying,
                          onTap: () {
                            if (isCurrent) {
                              queuePlayer.togglePlayPause();
                            } else {
                              queuePlayer.setQueue(songs, startIndex: index);
                            }
                          },
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The Library title and its buttons on one line; from 150% text up the
/// buttons move under the title so it isn't squeezed into a sliver.
class _LibraryHeader extends StatelessWidget {
  final Widget title;
  final List<Widget> actions;

  const _LibraryHeader({required this.title, required this.actions});

  @override
  Widget build(BuildContext context) {
    final stacked = MediaQuery.textScalerOf(context).scale(10) / 10 >= 1.5;
    if (stacked) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(22, 12, 14, 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            title,
            Wrap(
              alignment: WrapAlignment.end,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 4,
              children: actions,
            ),
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 12, 14, 6),
      child: Row(
        children: [
          Expanded(child: title),
          ...actions,
        ],
      ),
    );
  }
}

/// Song row: a round play/pause button, the title, then the artist and the
/// song's tags as sage chips. The current song gets a warm highlight and an
/// accent button.
class _SongRow extends StatelessWidget {
  final Song song;
  final bool isCurrent;
  final bool playing;
  final VoidCallback onTap;

  const _SongRow({
    required this.song,
    required this.isCurrent,
    required this.playing,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = Organic.of(context);
    final tags = song.tags.toList()..sort();
    // One VoiceOver item per song: "Now playing: Holocene, Bon Iver. Tags:
    // chill, rain".
    final name = [
      song.title,
      if (song.artist != null) song.artist!,
      if (song.isAppleMusic) 'Apple Music',
    ].join(', ');
    return Semantics(
      container: true,
      button: true,
      label: [
        if (playing) 'Now playing: $name' else if (isCurrent) 'Paused: $name' else name,
        if (tags.isNotEmpty) 'Tags: ${tags.join(', ')}',
      ].join('. '),
      hint: playing ? 'Pauses' : (isCurrent ? 'Resumes' : 'Plays this song'),
      onTap: onTap,
      excludeSemantics: true,
      child: _visual(c, tags),
    );
  }

  Widget _visual(OrganicColors c, List<String> tags) {
    return Material(
      color: isCurrent ? c.accent100 : Colors.transparent,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        hoverColor: c.neutral200,
        highlightColor: c.neutral200,
        splashColor: Colors.transparent,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: isCurrent ? c.accent : c.neutral200,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                  size: 22,
                  color: isCurrent ? c.bg : c.text,
                  semanticLabel: playing ? 'Pause' : 'Play',
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      song.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 15,
                        height: 1.2,
                      ),
                    ),
                    if (song.artist != null || tags.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 4,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          if (song.isAppleMusic) const AppleMusicMark(),
                          if (song.artist != null)
                            Padding(
                              padding: const EdgeInsets.only(right: 2),
                              child: Text(
                                song.artist!,
                                style: TextStyle(fontSize: 12, color: c.neutral700),
                              ),
                            ),
                          for (final tag in tags) _TagChip(tag),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Soft rows that pulse where songs will appear while a folder is read.
class _PlaceholderRows extends StatelessWidget {
  const _PlaceholderRows();

  @override
  Widget build(BuildContext context) {
    final c = Organic.of(context);
    Widget bar(double width, double height) => Container(
      width: width,
      height: height,
      decoration: BoxDecoration(color: c.neutral200, borderRadius: BorderRadius.circular(999)),
    );
    return Semantics(
      container: true,
      label: 'Loading songs',
      excludeSemantics: true,
      child: Shimmer(
        child: ListView(
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: 14),
          children: [
            for (final width in const [0.62, 0.48, 0.7, 0.55, 0.4, 0.66, 0.5])
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
                child: Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(color: c.neutral200, shape: BoxShape.circle),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: LayoutBuilder(
                        builder: (context, constraints) => Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            bar(constraints.maxWidth * width, 14),
                            const SizedBox(height: 8),
                            bar(constraints.maxWidth * width * 0.6, 10),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _TagChip extends StatelessWidget {
  final String tag;

  const _TagChip(this.tag);

  @override
  Widget build(BuildContext context) {
    final c = Organic.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
      decoration: BoxDecoration(color: c.accent2_100, borderRadius: BorderRadius.circular(999)),
      child: Text(tag, style: TextStyle(fontSize: 11, letterSpacing: 0.2, color: c.accent2_800)),
    );
  }
}

class _AddOption extends StatelessWidget {
  final IconData icon;
  final Color background;
  final Color foreground;
  final String title;
  final String? subtitle;

  const _AddOption({
    required this.icon,
    required this.background,
    required this.foreground,
    required this.title,
    this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    final c = Organic.of(context);
    return Row(
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(color: background, shape: BoxShape.circle),
          child: Icon(icon, size: 22, color: foreground),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
              if (subtitle != null)
                Text(subtitle!, style: TextStyle(fontSize: 12, color: c.neutral700)),
            ],
          ),
        ),
      ],
    );
  }
}

enum _AddChoice { folder, files, appleMusic }
