import 'dart:async';

import '../models/filter_switch.dart';
import '../models/saved_mix.dart';
import '../services/apple_services.dart';
import 'filtering.dart';
import 'library_store.dart';
import 'mix_state.dart';
import 'queue_player.dart';
import 'saved_mixes.dart';

/// Carries out what Siri, the Shortcuts app or the Action button asked for
/// (App Intents in ios/Runner/AppIntents.swift), and keeps Siri's list of
/// tags and saved mixes up to date.
class SiriController implements SiriHandler {
  final LibraryStore library;
  final QueuePlayer player;
  final MixState mix;
  final SavedMixes savedMixes;
  Timer? _pending;

  /// Done when the songs are in: Siri can start the app and ask before then.
  final Future<void> _loaded;
  bool _isLoaded = false;

  /// How long Siri is kept waiting for a big library. Afterwards it gets
  /// what's there so far.
  static const _longestWait = Duration(seconds: 10);

  SiriController({
    required this.library,
    required this.player,
    required this.mix,
    required this.savedMixes,
    Future<void>? libraryLoaded,
  }) : _loaded = (libraryLoaded ?? Future<void>.value()).catchError((Object _) {});

  Future<void> start() async {
    library.addListener(_vocabularyChanged);
    savedMixes.addListener(_vocabularyChanged);
    unawaited(
      _loaded.then((_) {
        _isLoaded = true;
        _vocabularyChanged();
      }),
    );
    await SiriService.listen(this);
  }

  Future<void> _waitForSongs() => _loaded.timeout(_longestWait, onTimeout: () {});

  static const _stillLoading = 'Your music is still loading. Try again in a moment.';

  @override
  Future<String> playMix({
    String? mixId,
    List<String> only = const [],
    List<String> any = const [],
    List<String> never = const [],
  }) async {
    final saved = mixId == null ? null : savedMixes.byId(mixId);
    final faders = saved?.faders ?? MixState.fadersFrom(only: only, any: any, never: never);
    if (faders.isEmpty) return 'Which tags should the mix use?';
    await _waitForSongs();
    saved != null ? mix.applyMix(saved) : mix.apply(faders);
    final matches = applyFilters(library.songs, [
      for (final f in faders) FilterSwitch(tag: f.tag, position: f.position),
    ]);
    if (matches.isEmpty && !_isLoaded) return _stillLoading;
    if (matches.isEmpty) return 'No songs match ${saved?.name ?? describeFaders(faders)} yet.';
    await player.setQueue([...matches]..shuffle(), source: QueueSource.mix, shuffled: true);
    final count = matches.length == 1 ? '1 song' : '${matches.length} songs';
    return 'Playing ${saved?.name ?? describeFaders(faders)}: $count.';
  }

  @override
  Future<String> shuffleLibrary() async {
    await _waitForSongs();
    final songs = library.songs;
    if (songs.isEmpty && !_isLoaded) return _stillLoading;
    if (songs.isEmpty) return 'Your library is empty. Add music in Instant Playlist first.';
    await player.setQueue([...songs]..shuffle());
    return 'Shuffling ${songs.length} songs.';
  }

  @override
  Future<String> tagPlayingSong(String tag) async {
    final playing = player.currentSong;
    if (playing == null) return 'Nothing is playing in Instant Playlist.';
    final song = library.songs.where((s) => s.filePath == playing.filePath).firstOrNull ?? playing;
    final name = tag.trim();
    if (name.isEmpty) return 'Which tag?';
    if (song.tags.contains(name)) return '${song.title} is already tagged $name.';
    try {
      await library.setTags(song, {...song.tags, name});
    } on TagWriteException {
      return "Couldn't save the tag to ${song.title}.";
    }
    return 'Tagged ${song.title} as $name.';
  }

  void _vocabularyChanged() {
    // Until then most tags are missing, and Siri still knows the ones from
    // last time.
    if (!_isLoaded) return;
    _pending?.cancel();
    _pending = Timer(const Duration(seconds: 2), _sendVocabulary);
  }

  void _sendVocabulary() => SiriService.updateVocabulary(
    tags: library.allTags.toList()..sort(),
    mixes: [for (final m in savedMixes.mixes) (id: m.id, name: m.name)],
  );
}

/// "road trip, never explicit", how Siri reads a mix back.
String describeFaders(List<Fader> faders) {
  List<String> at(SwitchPosition p) => [for (final f in faders) if (f.position == p) f.tag];
  final only = at(SwitchPosition.require), any = at(SwitchPosition.neutral);
  final never = at(SwitchPosition.exclude);
  return [
    if (only.isNotEmpty) only.join(' and '),
    if (any.isNotEmpty) '${only.isEmpty ? '' : 'with '}any of ${any.join(', ')}',
    if (never.isNotEmpty) 'never ${never.join(' or ')}',
  ].join(', ');
}
