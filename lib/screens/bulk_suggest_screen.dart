import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../models/song.dart';
import '../services/apple_services.dart';
import '../services/json_file.dart';
import '../services/tag_suggestions.dart';
import '../state/library_store.dart';
import '../theme/organic.dart';
import '../widgets/suggested_tags_card.dart';
import '../widgets/tag_actions.dart';
import 'settings_screen.dart';

/// Settings › Suggested tags: listens to the song files on this iPhone five
/// at a time (and asks Shazam which songs they are), skipping songs already
/// listened to, and lists the tags that fit each. Facts from Shazam or Apple
/// Music start ticked, guesses from the sound don't; "Accept all" adds the
/// ticked tags.
class BulkSuggestScreen extends StatefulWidget {
  const BulkSuggestScreen({super.key});

  @override
  State<BulkSuggestScreen> createState() => _BulkSuggestScreenState();
}

class _Review {
  final Song song;
  final List<TagSuggestion> tags;
  final Set<String> ticked;

  _Review(this.song, this.tags)
    : ticked = {
        for (final t in tags)
          if (t.sure) t.tag,
      };

  _Review._(this.song, this.tags, this.ticked);

  Map<String, Object?> toJson() => {
    'path': song.filePath,
    'tags': [
      for (final t in tags) {'tag': t.tag, 'new': t.isNew, 'sure': t.sure},
    ],
    'ticked': ticked.toList(),
  };

  /// Null when it's damaged or the song is gone.
  static _Review? fromJson(Object? json, Map<String, Song> songs) {
    if (json case {
      'path': final String path,
      'tags': final List<Object?> tags,
      'ticked': final List<Object?> ticked,
    } when songs.containsKey(path)) {
      return _Review._(songs[path]!, [
        for (final t in tags)
          if (t case {'tag': final String tag, 'new': final bool isNew, 'sure': final bool sure})
            TagSuggestion(tag, isNew: isNew, sure: sure),
      ], {...ticked.whereType<String>()});
    }
    return null;
  }
}

class _BulkSuggestScreenState extends State<BulkSuggestScreen> {
  static const _batch = 5;

  bool? _canAnalyze;
  bool? _canIdentify;
  Set<String> _checked = {};
  bool _running = false;
  bool _stop = false;
  final List<_Review> _review = [];

  /// Listened to, but iOS couldn't read them; not tried again until the
  /// screen is opened next time.
  final Set<String> _unreadable = {};

  /// The list to review, since its songs aren't listened to again.
  static const _reviewFile = JsonFile('suggestions_to_review.json');
  void _saveReview() => _reviewFile.write([for (final r in _review) r.toJson()]);

  @override
  void initState() {
    super.initState();
    () async {
      final analyze = await IntelligenceService.canAnalyze();
      final identify = await IntelligenceService.canIdentify();
      final checked = await TagSuggester.checked();
      final saved = await _reviewFile.read();
      if (!mounted) return;
      final songs = {for (final s in context.read<LibraryStore>().songs) s.filePath: s};
      setState(() {
        if (saved is List) {
          _review.addAll([for (final r in saved) ?_Review.fromJson(r, songs)]);
        }
        _canAnalyze = analyze;
        _canIdentify = identify;
        _checked = checked;
      });
    }();
  }

  @override
  void dispose() {
    _stop = true;
    super.dispose();
  }

  bool get _canListen => _canAnalyze == true || _canIdentify == true;

  /// Song files; Apple Music songs can't be listened to.
  List<Song> _files(LibraryStore library) => library.songs.where((s) => !s.isAppleMusic).toList();

  bool _isDone(Song s) => _checked.contains(s.filePath) || _unreadable.contains(s.filePath);

  Future<void> _listenToNext() async {
    final library = context.read<LibraryStore>();
    final next = _files(library).where((s) => !_isDone(s)).take(_batch).toList();
    setState(() {
      _running = true;
      _stop = false;
    });
    for (final song in next) {
      if (_stop || !mounted) break;
      try {
        final r = await TagSuggester.suggest(song, library.allTags, library: library.songs);
        if (r.tags.isNotEmpty) {
          _review.add(_Review(song, r.tags));
          _saveReview();
        }
      } on PlatformException {
        // Skip files iOS can't decode.
      }
      final checked = await TagSuggester.checked();
      if (!checked.contains(song.filePath)) _unreadable.add(song.filePath);
      if (mounted) setState(() => _checked = checked);
    }
    if (mounted) setState(() => _running = false);
  }

  void _toggle(_Review item, String tag) {
    HapticFeedback.selectionClick();
    setState(() => item.ticked.contains(tag) ? item.ticked.remove(tag) : item.ticked.add(tag));
    _saveReview();
  }

  Future<void> _acceptAll() async {
    final items = [..._review];
    setState(() => _review.clear());
    _saveReview();
    for (final item in items) {
      if (!mounted) return;
      if (item.ticked.isEmpty) continue;
      final song = currentLibraryCopy(context.read<LibraryStore>(), item.song);
      await saveTags(context, song, {...song.tags, ...item.ticked});
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = Organic.of(context);
    final library = context.watch<LibraryStore>();
    final files = _files(library);
    final done = files.where(_isDone).length;
    final left = files.length - done;
    final hasAppleMusic = library.songs.any((s) => s.isAppleMusic);

    return SettingsPage(
      title: 'Suggested tags',
      children: [
        if (_canAnalyze != null && !_canListen)
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(24)),
            child: Text(
              'Listening to songs needs iOS 27, and looking them up with Shazam needs iOS 17. '
              'The Tag tab still suggests tags from your own tags when Apple Intelligence is on.',
              style: TextStyle(fontSize: 14, height: 1.4, color: c.neutral700),
            ),
          )
        else ...[
          Container(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
            decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(24)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        _running
                            ? 'Listening to your songs…'
                            : left == 0 && files.isNotEmpty
                            ? 'Every song listened to'
                            : 'Listen to your songs',
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                      ),
                    ),
                    Text(
                      '$done of ${files.length}',
                      style: TextStyle(fontSize: 13, color: c.neutral700),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: files.isEmpty ? 0 : done / files.length,
                    minHeight: 8,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  _canIdentify == true
                      ? 'Listened to on this iPhone. Shazam gets a short fingerprint of each song, '
                            'never the audio. Keep the app open.'
                      : 'On this iPhone, nothing is uploaded. Keep the app open.',
                  style: TextStyle(fontSize: 13, height: 1.35, color: c.neutral700),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    if (_running)
                      OutlinedButton(
                        onPressed: () => setState(() => _stop = true),
                        child: const Text('Stop'),
                      )
                    else
                      FilledButton.tonalIcon(
                        onPressed: _canListen && left > 0 ? _listenToNext : null,
                        icon: Icon(Icons.graphic_eq_rounded, size: 18, color: c.accent700),
                        label: Text(
                          left > 0 && left < _batch
                              ? 'Listen to the last $left'
                              : 'Listen to the next $_batch',
                        ),
                      ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Songs already listened to are skipped.',
                        style: TextStyle(fontSize: 12, color: c.neutral700),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (_review.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 4, 0, 0),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'TO REVIEW · ${songsText(_review.length).toUpperCase()}',
                      style: TextStyle(
                        fontSize: 11,
                        letterSpacing: 1.1,
                        fontWeight: FontWeight.w600,
                        color: c.accent700,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: _running ? null : _acceptAll,
                    child: const Text('Accept all'),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text(
                'Ticked tags come from Shazam or Apple Music. The rest are guesses from the '
                'sound: tap one to tick it.',
                style: TextStyle(fontSize: 12, height: 1.35, color: c.neutral700),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
              decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(24)),
              child: Column(
                children: [
                  for (final (i, item) in _review.indexed)
                    Container(
                      padding: const EdgeInsets.symmetric(vertical: 11),
                      decoration: BoxDecoration(
                        border: i < _review.length - 1
                            ? Border(bottom: BorderSide(color: c.divider))
                            : null,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  item.song.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                                ),
                              ),
                              const SizedBox(width: 8),
                              const _ListenedBadge(),
                              const Spacer(),
                              if (item.song.artist case final a? when a.isNotEmpty)
                                Flexible(
                                  child: Text(
                                    a,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(fontSize: 12, color: c.neutral700),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              for (final t in item.tags)
                                SuggestionChip(
                                  small: true,
                                  label: t.isNew ? '${t.tag} · new tag' : t.tag,
                                  added: item.ticked.contains(t.tag),
                                  onTap: () => _toggle(item, t.tag),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
          if (hasAppleMusic)
            Container(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
              decoration: BoxDecoration(
                color: c.accent100,
                borderRadius: BorderRadius.circular(22),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.info_outline_rounded, size: 18, color: c.accent700),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Apple Music songs can’t be listened to, so they aren’t here. The Tag tab '
                      'suggests tags for them from Apple Music’s details.',
                      style: TextStyle(fontSize: 13, height: 1.35, color: c.accent800),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ],
    );
  }
}

/// "Listened": this song won't be listened to again.
class _ListenedBadge extends StatelessWidget {
  const _ListenedBadge();

  @override
  Widget build(BuildContext context) {
    final c = Organic.of(context);
    return Tooltip(
      message: 'Already listened to, won’t be checked again',
      child: Container(
        height: 22,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(color: c.accent2_100, borderRadius: BorderRadius.circular(999)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.graphic_eq_rounded, size: 11, color: c.accent2_800),
            const SizedBox(width: 4),
            Text(
              'Listened',
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: c.accent2_800),
            ),
          ],
        ),
      ),
    );
  }
}
