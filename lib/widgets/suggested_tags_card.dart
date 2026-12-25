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

/// On the Tag tab: while a file is listened to and looked up, a "Finding
/// tags…" card with each step; then what was heard and found (or, for an
/// Apple Music song, what Apple Music says about it) and the tags that fit,
/// facts first. Nothing is written until a tag is tapped; tapping an added
/// tag takes it off again. Hidden off iOS and when there's nothing to
/// suggest.
class SuggestedTagsCard extends StatefulWidget {
  final Song song;

  const SuggestedTagsCard({super.key, required this.song});

  @override
  State<SuggestedTagsCard> createState() => _SuggestedTagsCardState();
}

class _SuggestedTagsCardState extends State<SuggestedTagsCard> {
  /// Songs whose suggestions were dismissed with "Not now" or "Cancel" this
  /// session.
  static final Set<String> _dismissed = {};
  static bool? _canAnalyze;
  static bool? _canIdentify;

  SongFeatures? _features;
  SongMatch? _match;
  bool _featuresDone = false;
  bool _matchDone = false;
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

  bool _still(Song song) => mounted && widget.song.filePath == song.filePath && _loading;

  Future<void> _load() async {
    final song = widget.song;
    _features = null;
    _match = null;
    _featuresDone = false;
    _matchDone = false;
    _tags = const [];
    _loading = false;
    if (!Platform.isIOS || _dismissed.contains(song.filePath)) {
      if (mounted) setState(() {});
      return;
    }
    final library = context.read<LibraryStore>();
    setState(() => _loading = true);
    _canAnalyze ??= await IntelligenceService.canAnalyze();
    _canIdentify ??= await IntelligenceService.canIdentify();
    try {
      final features = TagSuggester.features(song).then((f) {
        if (_still(song)) {
          setState(() {
            _features = f;
            _featuresDone = true;
          });
        }
        return f;
      });
      final match = TagSuggester.match(song).then((m) {
        if (_still(song)) {
          setState(() {
            _match = m;
            _matchDone = true;
          });
        }
        return m;
      });
      final (f, m) = await (features, match).wait;
      if (!_still(song)) return;
      final tags = await TagSuggester.tagsFor(
        song,
        library.allTags,
        features: f,
        match: m,
        library: library.songs,
      );
      if (!_still(song)) return;
      setState(() => _tags = tags);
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

  void _dismiss() => setState(() {
    _dismissed.add(widget.song.filePath);
    _loading = false;
    _tags = const [];
  });

  @override
  Widget build(BuildContext context) {
    final c = Organic.of(context);
    final song = widget.song;
    if (_loading) {
      final listens = _canAnalyze == true || _canIdentify == true;
      if (song.isAppleMusic || !listens) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
          child: Text('Finding suggestions…', style: TextStyle(fontSize: 12, color: c.neutral700)),
        );
      }
      return _FindingCard(
        listening: _canAnalyze == true,
        lookingUp: _canIdentify == true,
        features: _featuresDone
            ? (_features == null ? null : describe(_features!, _match?.info ?? SongInfo.none))
            : null,
        featuresDone: _featuresDone,
        match: _match,
        matchDone: _matchDone,
        onCancel: _dismiss,
      );
    }
    if (_tags.isEmpty) return const SizedBox.shrink();

    // Watched so the chips follow taps made here and on the pad below.
    final onSong = currentLibraryCopy(context.watch<LibraryStore>(), song).tags;
    final allAdded = _tags.every((t) => onSong.contains(t.tag));
    final info = TagSuggester.infoFor(song, _match);
    final heard = _features == null ? null : describe(_features!, info);
    final found = _match != null && _match!.matched;
    final stats = heard != null
        ? [(heard.bpm, 'bpm'), (heard.energy, 'energy'), (heard.vocals, 'vocals')]
        : !info.isEmpty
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
                  heard == null ? Icons.album_outlined : Icons.graphic_eq_rounded,
                  size: 20,
                  color: c.accent700,
                ),
                const SizedBox(width: 8),
                Text(
                  heard != null
                      ? 'Heard in the song'
                      : song.isAppleMusic
                      ? 'From Apple Music'
                      : 'Found by Shazam',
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
                ? 'Suggested from the song’s details. Tags are kept in '
                      '${iCloudTagsEnabled ? 'iCloud' : 'the app'}, not in Apple Music.'
                : found
                ? 'Shazam knows this song: its details come first, then what it sounds like. '
                      'Nothing is written to the file until you add it.'
                : 'Suggested from the sound. Nothing is written to the file until you add it.',
            style: TextStyle(fontSize: 14, height: 1.35, color: c.neutral700),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final t in _tags)
                SuggestionChip(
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
                child: TextButton(onPressed: _dismiss, child: Text(allAdded ? 'Done' : 'Not now')),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// "Finding tags…": a step for each thing being listened for or looked up,
/// ticked as it comes back, over dashed spaces where the tags will go.
class _FindingCard extends StatelessWidget {
  final bool listening;
  final bool lookingUp;
  final ({String bpm, String energy, String vocals})? features;
  final bool featuresDone;
  final SongMatch? match;
  final bool matchDone;
  final VoidCallback onCancel;

  const _FindingCard({
    required this.listening,
    required this.lookingUp,
    required this.features,
    required this.featuresDone,
    required this.match,
    required this.matchDone,
    required this.onCancel,
  });

  @override
  Widget build(BuildContext context) {
    final c = Organic.of(context);
    final f = features;
    final heard = featuresDone && f != null;
    final steps = <(String, String, bool)>[
      if (listening) ...[
        (
          'Tempo',
          heard
              ? '${f.bpm} bpm'
              : featuresDone
              ? 'Couldn’t tell'
              : 'Listening…',
          featuresDone,
        ),
        (
          'Energy',
          heard
              ? f.energy
              : featuresDone
              ? 'Couldn’t tell'
              : 'Listening…',
          featuresDone,
        ),
        (
          'Vocals',
          heard
              ? f.vocals
              : featuresDone
              ? 'Couldn’t tell'
              : 'Listening…',
          featuresDone,
        ),
      ],
      if (lookingUp)
        (
          'Shazam',
          !matchDone
              ? 'Looking up…'
              : match == null
              ? 'Offline'
              : match!.matched
              ? [match!.title, match!.artist].whereType<String>().join(' · ')
              : 'Not known',
          matchDone,
        ),
    ];
    final done = steps.where((s) => s.$3).length;

    return Container(
      margin: const EdgeInsets.fromLTRB(14, 0, 14, 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(28)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.graphic_eq_rounded, size: 20, color: c.accent700),
              const SizedBox(width: 8),
              Text('Finding tags…', style: Organic.headingStyle(18)),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: steps.isEmpty ? null : (done + 0.5) / (steps.length + 1),
              minHeight: 8,
            ),
          ),
          const SizedBox(height: 12),
          for (final (name, value, ok) in steps)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  Container(
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: ok ? c.accent2_600 : null,
                      border: ok ? null : Border.all(color: c.accent, width: 2),
                    ),
                    child: ok ? Icon(Icons.check_rounded, size: 15, color: c.neutral100) : null,
                  ),
                  const SizedBox(width: 10),
                  Text(name, style: const TextStyle(fontSize: 15)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      value,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.end,
                      style: TextStyle(fontSize: 14, color: c.neutral700),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 4),
          ExcludeSemantics(
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final w in const [84.0, 124.0, 70.0])
                  Container(
                    width: w,
                    height: 36,
                    decoration: ShapeDecoration(
                      shape: StadiumBorder(side: BorderSide(color: c.neutral400, width: 1.5)),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Text(
            lookingUp
                ? 'Listening on this iPhone. Shazam gets a short fingerprint of the song, never the '
                      'audio. Suggestions show up here in a few seconds.'
                : 'Listening on this iPhone, nothing is uploaded. Suggestions show up here in a few '
                      'seconds.',
            style: TextStyle(fontSize: 14, height: 1.35, color: c.neutral700),
          ),
          const SizedBox(height: 4),
          Center(
            child: TextButton(onPressed: onCancel, child: const Text('Cancel')),
          ),
        ],
      ),
    );
  }
}

/// "+ calm" until it's on the song, then a filled "✓ calm".
class SuggestionChip extends StatelessWidget {
  final String label;
  final bool added;
  final VoidCallback onTap;

  /// Smaller, for the rows of Settings › Suggested tags.
  final bool small;

  const SuggestionChip({
    super.key,
    required this.label,
    required this.added,
    required this.onTap,
    this.small = false,
  });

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
            height: small ? 30 : 36,
            padding: EdgeInsets.symmetric(horizontal: small ? 11 : 14),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  added ? Icons.check_rounded : Icons.add_rounded,
                  size: small ? 14 : 16,
                  color: added ? c.neutral100 : c.accent700,
                ),
                SizedBox(width: small ? 4 : 6),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: small ? 13 : 15,
                      color: added ? c.neutral100 : c.accent700,
                    ),
                  ),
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
