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

/// On the Tag tab: what Music Understanding heard in the playing song and
/// the tags that fit it. Nothing is written until a tag is tapped. Hidden
/// off iOS, on iPhones that can't analyse, for Apple Music songs and when
/// there's nothing to suggest.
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
    if (!Platform.isIOS || song.isAppleMusic || _dismissed.contains(song.filePath)) {
      if (mounted) setState(() {});
      return;
    }
    final library = context.read<LibraryStore>();
    final userTags = library.allTags;
    setState(() => _loading = true);
    try {
      final r = await TagSuggester.suggest(song, userTags, library: library.songs);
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

  void _add(Iterable<String> tags) {
    HapticFeedback.selectionClick();
    final song = currentLibraryCopy(context.read<LibraryStore>(), widget.song);
    saveTags(context, song, {...song.tags, ...tags});
    setState(() => _tags = [for (final t in _tags) if (!tags.contains(t.tag)) t]);
  }

  @override
  Widget build(BuildContext context) {
    final c = Organic.of(context);
    if (_loading && _features == null) {
      return Platform.isIOS && !widget.song.isAppleMusic
          ? Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
              child: Text(
                'Listening for suggestions…',
                style: TextStyle(fontSize: 12, color: c.neutral700),
              ),
            )
          : const SizedBox.shrink();
    }
    if (_tags.isEmpty) return const SizedBox.shrink();
    final heard = _features == null ? null : describe(_features!);

    return Container(
      margin: const EdgeInsets.fromLTRB(14, 0, 14, 12),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
      decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(26)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (heard != null) ...[
            Text('HEARD IN THE SONG', style: Organic.eyebrowStyle(c.accent700)),
            const SizedBox(height: 8),
            Row(
              children: [
                _Stat(label: 'bpm', value: heard.bpm),
                _Stat(label: 'energy', value: heard.energy),
                _Stat(label: 'vocals', value: heard.vocals),
              ],
            ),
            const SizedBox(height: 12),
          ],
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final t in _tags)
                ActionChip(
                  avatar: Icon(Icons.add_rounded, size: 16, color: c.accent2_800),
                  label: Text(t.isNew ? '${t.tag} · new tag' : t.tag),
                  backgroundColor: t.isNew ? c.bg : c.accent2_100,
                  side: t.isNew ? BorderSide(color: c.accent2_400) : BorderSide.none,
                  shape: const StadiumBorder(),
                  onPressed: () => _add([t.tag]),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Suggested from the sound. Nothing is written to the file until you add it.',
            style: TextStyle(fontSize: 11, color: c.neutral700),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                onPressed: () => setState(() {
                  _dismissed.add(widget.song.filePath);
                  _tags = const [];
                }),
                child: const Text('Not now'),
              ),
              if (_tags.length > 1)
                TextButton(
                  onPressed: () => _add([for (final t in _tags) t.tag]),
                  child: const Text('Add all'),
                ),
            ],
          ),
        ],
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
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(value, style: Organic.headingStyle(20)),
          Text(label, style: TextStyle(fontSize: 11, color: c.neutral700)),
        ],
      ),
    );
  }
}
