import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../models/song.dart';
import '../services/apple_services.dart';
import '../services/tag_suggestions.dart';
import '../state/library_store.dart';
import '../theme/organic.dart';
import '../widgets/organic.dart';
import '../widgets/tag_actions.dart';
import 'settings_screen.dart';

/// Settings › Suggested tags: listens to every song file on this iPhone and
/// lists the tags that fit each, to accept one song at a time or all at
/// once. Apple Music songs are skipped; they can't be analysed.
class BulkSuggestScreen extends StatefulWidget {
  const BulkSuggestScreen({super.key});

  @override
  State<BulkSuggestScreen> createState() => _BulkSuggestScreenState();
}

class _BulkSuggestScreenState extends State<BulkSuggestScreen> {
  bool? _canAnalyze;
  bool _running = false;
  bool _stop = false;
  int _done = 0;
  int _total = 0;
  final List<({Song song, List<TagSuggestion> tags})> _review = [];

  @override
  void initState() {
    super.initState();
    IntelligenceService.canAnalyze().then((v) {
      if (mounted) setState(() => _canAnalyze = v);
    });
  }

  @override
  void dispose() {
    _stop = true;
    super.dispose();
  }

  Future<void> _start() async {
    final library = context.read<LibraryStore>();
    final songs = library.fileSongs;
    setState(() {
      _running = true;
      _stop = false;
      _done = 0;
      _total = songs.length;
      _review.clear();
    });
    for (final song in songs) {
      if (_stop || !mounted) break;
      try {
        final r = await TagSuggester.suggest(song, library.allTags, library: library.songs);
        if (r.tags.isNotEmpty && mounted) _review.add((song: song, tags: r.tags));
      } on PlatformException {
        // Skip files iOS can't decode.
      }
      if (mounted) setState(() => _done++);
    }
    if (mounted) setState(() => _running = false);
  }

  Future<void> _accept(int index) async {
    final item = _review[index];
    final song = currentLibraryCopy(context.read<LibraryStore>(), item.song);
    setState(() => _review.removeAt(index));
    await saveTags(context, song, {...song.tags, for (final t in item.tags) t.tag});
  }

  Future<void> _acceptAll() async {
    while (_review.isNotEmpty && mounted) {
      await _accept(0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = Organic.of(context);
    final library = context.watch<LibraryStore>();
    final skipped = library.appleMusicSongs.length;

    return SettingsPage(
      title: 'Suggested tags',
      children: [
        if (_canAnalyze == false)
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(28)),
            child: Text(
              'Listening to songs needs iOS 27. The Tag tab still suggests tags from your '
              'own tags when Apple Intelligence is on.',
              style: TextStyle(fontSize: 14, height: 1.4, color: c.neutral700),
            ),
          )
        else ...[
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(28)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  _running
                      ? 'Listening to your songs… $_done of $_total'
                      : _total == 0
                      ? 'Listen to your songs and suggest tags'
                      : 'Listened to $_done of $_total songs',
                  style: Organic.headingStyle(20),
                ),
                const SizedBox(height: 10),
                if (_running || _total > 0)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: LinearProgressIndicator(
                      value: _total == 0 ? null : _done / _total,
                      minHeight: 6,
                    ),
                  ),
                const SizedBox(height: 10),
                Text(
                  'On this iPhone, nothing is uploaded. Keep the app open.',
                  style: TextStyle(fontSize: 13, color: c.neutral700),
                ),
                if (skipped > 0)
                  Text(
                    '${songsText(skipped)} from Apple Music are skipped; they can’t be '
                    'listened to.',
                    style: TextStyle(fontSize: 13, color: c.neutral700),
                  ),
                const SizedBox(height: 12),
                _running
                    ? OutlinedButton(
                        onPressed: () => setState(() => _stop = true),
                        child: const Text('Stop'),
                      )
                    : FilledButton(
                        onPressed: _canAnalyze == true && library.fileSongs.isNotEmpty
                            ? _start
                            : null,
                        child: Text(_total == 0 ? 'Start listening' : 'Listen again'),
                      ),
              ],
            ),
          ),
          if (_review.isNotEmpty) ...[
            SectionHeader(
              'To review',
              padding: const EdgeInsets.fromLTRB(8, 12, 8, 0),
              note: songsText(_review.length),
            ),
            SettingsCard(
              children: [
                for (final (i, item) in _review.indexed)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                item.song.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontWeight: FontWeight.w600),
                              ),
                              Text(
                                item.tags
                                    .map((t) => t.isNew ? '${t.tag} (new)' : t.tag)
                                    .join(' · '),
                                style: TextStyle(fontSize: 12, color: c.accent2_700),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'Skip',
                          icon: const Icon(Icons.close_rounded),
                          onPressed: () => setState(() => _review.removeAt(i)),
                        ),
                        IconButton(
                          tooltip: 'Add these tags',
                          icon: Icon(Icons.check_rounded, color: c.accent2_700),
                          onPressed: () => _accept(i),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
            if (!_running)
              FilledButton(onPressed: _acceptAll, child: const Text('Accept all')),
          ],
        ],
      ],
    );
  }
}
