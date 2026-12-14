import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../models/song.dart';
import '../services/apple_services.dart';
import '../services/tag_suggestions.dart';
import '../state/library_store.dart';
import '../theme/organic.dart';
import 'tag_actions.dart';

/// On the Tag tab: what Music Understanding heard in the playing song (or,
/// for an Apple Music song, what Apple Music says about it) and the tags that
/// fit. Nothing is written until a tag is tapped; tapping an added tag takes
/// it off again. Hidden off iOS and when there's nothing to suggest.
class SuggestedTagsCard extends StatefulWidget {
  final Song song;

  const SuggestedTagsCard({super.key, required this.song});

  @override
  State<SuggestedTagsCard> createState() => _SuggestedTagsCardState();
}

class _SuggestedTagsCardState extends State<SuggestedTagsCard> {
  /// Songs whose suggestions were dismissed with "Not now" this session.
  static final Set<String> _dismissed = {};

  SongFeatures? _features;
  List<TagSuggestion> _tags = const [];
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(SuggestedTagsCard old) {
    super.didUpdateWidget(old);
    if (old.song.filePath != widget.song.filePath) _load();
  }

  Future<void> _load() async {
    final song = widget.song;
    _features = null;
    _tags = const [];
    _loading = false;
    if (!Platform.isIOS || _dismissed.contains(song.filePath)) {
      if (mounted) setState(() {});
      return;
    }
    final library = context.read<LibraryStore>();
    setState(() => _loading = true);
    try {
      final r = await TagSuggester.suggest(song, library.allTags, library: library.songs);
      if (!mounted || widget.song.filePath != song.filePath) return;
      setState(() {
        _features = r.features;
        _tags = r.tags;
      });
    } on PlatformException {
      // Leave the card hidden.
    } finally {
      if (mounted && widget.song.filePath == song.filePath) setState(() => _loading = false);
    }
  }

  /// The playing song as the library has it now, tags included.
  Song get _song => currentLibraryCopy(context.read<LibraryStore>(), widget.song);

  void _toggle(String tag) {
    HapticFeedback.selectionClick();
    final song = _song;
    final tags = {...song.tags};
    tags.contains(tag) ? tags.remove(tag) : tags.add(tag);
    saveTags(context, song, tags);
  }

  void _addAll() {
    HapticFeedback.selectionClick();
    final song = _song;
    saveTags(context, song, {...song.tags, for (final t in _tags) t.tag});
  }

  @override
  Widget build(BuildContext context) {
    final c = Organic.of(context);
    final song = widget.song;
    if (_loading) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
        child: Text(
          song.isAppleMusic ? 'Finding suggestions…' : 'Listening for suggestions…',
          style: TextStyle(fontSize: 12, color: c.neutral700),
        ),
      );
    }
    if (_tags.isEmpty) return const SizedBox.shrink();

    // Watched so the chips follow taps made here and on the pad below.
    final onSong = currentLibraryCopy(context.watch<LibraryStore>(), song).tags;
    final allAdded = _tags.every((t) => onSong.contains(t.tag));
    final heard = _features == null ? null : describe(_features!);
    final info = song.info;
    final stats = heard != null
        ? [(heard.bpm, 'bpm'), (heard.energy, 'energy'), (heard.vocals, 'vocals')]
        : song.isAppleMusic && !info.isEmpty
        ? [
            if (info.genres.isNotEmpty) (info.genres.first, 'genre'),
            if (info.year != null) ('${info.year}', 'released'),
            (info.explicit ? 'Explicit' : 'Clean', 'lyrics'),
          ]
        : null;

    return Container(
      margin: const EdgeInsets.fromLTRB(14, 0, 14, 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(28)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (stats != null) ...[
            Row(
              children: [
                Icon(
                  song.isAppleMusic ? Icons.album_outlined : Icons.graphic_eq_rounded,
                  size: 20,
                  color: c.accent700,
                ),
                const SizedBox(width: 8),
                Text(
                  song.isAppleMusic ? 'From Apple Music' : 'Heard in the song',
                  style: Organic.headingStyle(18),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                for (final (i, (value, label)) in stats.indexed) ...[
                  if (i > 0) const SizedBox(width: 8),
                  Expanded(
                    child: _Stat(value: value, label: label),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 12),
          ],
          Text(
            song.isAppleMusic
                ? 'Suggested from the song’s details. Tags are kept in iCloud, not in Apple Music.'
                : 'Suggested from the sound. Nothing is written to the file until you add it.',
            style: TextStyle(fontSize: 14, height: 1.35, color: c.neutral700),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final t in _tags)
                _SuggestionChip(
                  label: t.isNew ? '${t.tag} · new tag' : t.tag,
                  added: onSong.contains(t.tag),
                  onTap: () => _toggle(t.tag),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              if (_tags.length > 1) ...[
                Expanded(
                  child: FilledButton(
                    onPressed: allAdded ? null : _addAll,
                    child: const Text('Add all'),
                  ),
                ),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: TextButton(
                  onPressed: () => setState(() {
                    _dismissed.add(song.filePath);
                    _tags = const [];
                  }),
                  child: Text(allAdded ? 'Done' : 'Not now'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// "+ calm" until it's on the song, then a filled "✓ calm".
class _SuggestionChip extends StatelessWidget {
  final String label;
  final bool added;
  final VoidCallback onTap;

  const _SuggestionChip({required this.label, required this.added, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final c = Organic.of(context);
    final color = added ? c.accent2_600 : c.accent;
    return Semantics(
      button: true,
      selected: added,
      child: Material(
        color: added ? c.accent2_600 : Colors.transparent,
        shape: StadiumBorder(side: BorderSide(color: color, width: 1.5)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            height: 36,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  added ? Icons.check_rounded : Icons.add_rounded,
                  size: 16,
                  color: added ? c.neutral100 : c.accent700,
                ),
                const SizedBox(width: 6),
                Text(
                  label,
                  style: TextStyle(fontSize: 15, color: added ? c.neutral100 : c.accent700),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  final String label;
  final String value;

  const _Stat({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final c = Organic.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(color: c.bg, borderRadius: BorderRadius.circular(16)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Organic.headingStyle(20),
          ),
          Text(label, style: TextStyle(fontSize: 12, color: c.neutral700)),
        ],
      ),
    );
  }
}
