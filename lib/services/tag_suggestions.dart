import 'package:flutter/services.dart';

import '../models/song.dart';
import 'apple_services.dart';
import 'json_file.dart';

class TagSuggestion {
  final String tag;

  /// Not one of the user's tags yet.
  final bool isNew;

  /// A fact about the song from Shazam or Apple Music (its genre, decade,
  /// explicit rating, no lyrics), rather than a guess from the sound or the
  /// on-device model.
  final bool sure;

  const TagSuggestion(this.tag, {this.isNew = false, this.sure = false});

  @override
  bool operator ==(Object other) =>
      other is TagSuggestion && other.tag == tag && other.isNew == isNew && other.sure == sure;

  @override
  int get hashCode => Object.hash(tag, isNew, sure);

  @override
  String toString() => '$tag${isNew ? ' (new)' : ''}${sure ? ' (sure)' : ''}';
}

/// Words the sound of a song suggests, each with the tags people use for
/// it. The first spelling is used when it becomes a new tag.
const _words = {
  'slow': ['slow'],
  'fast': ['fast'],
  'calm': ['calm', 'chill', 'mellow', 'relaxed', 'relax', 'soft'],
  'upbeat': ['upbeat', 'energetic', 'high energy', 'hype', 'party'],
  'instrumental': ['instrumental', 'no vocals'],
  'explicit': ['explicit', 'nsfw'],
  'loud': ['loud'],
  'quiet': ['quiet'],
};

/// Tags only a fact may suggest: whether a song has lyrics or is explicit
/// isn't something the sound or the on-device model can tell reliably.
final _factOnly = {..._words['instrumental']!, ..._words['explicit']!, 'clean', 'vocals'};

/// Share of the song with a voice heard below which it may be
/// instrumental. Music Understanding only marks the stretches where it's
/// sure of a voice, so rap and vocals low in the mix can cover well under a
/// tenth of a song with lyrics.
const instrumentalBelow = 0.02;

/// Instrumental only when both agree: Apple has no lyrics for the song
/// and next to no voice was heard. Apple having lyrics rules it out, and
/// an unrecognised song is never called instrumental.
bool isInstrumental(SongFeatures? f, SongInfo info) =>
    info.lyrics == false && f?.vocals != null && f!.vocals! < instrumentalBelow;

/// What [f] sounds like, as keys of [_words]: guesses, so never
/// instrumental or explicit.
List<String> soundWords(SongFeatures f) => [
  if (f.energy != null && f.energy! < 0.35) 'calm',
  if (f.energy != null && f.energy! > 0.7) 'upbeat',
  if (f.bpm != null && f.bpm! < 90) 'slow',
  if (f.bpm != null && f.bpm! >= 125) 'fast',
  if (f.loudness != null && f.loudness! > -9) 'loud',
  if (f.loudness != null && f.loudness! < -18) 'quiet',
];

/// Apple Music genres whose usual tag isn't the genre's own name.
const _genreTags = {
  'bollywood': ['hindi', 'bollywood'],
  'indian pop': ['hindi', 'indian'],
  'punjabi': ['punjabi'],
  'punjabi pop': ['punjabi'],
  'hip-hop/rap': ['hip-hop', 'hip hop', 'rap'],
  'r&b/soul': ['r&b', 'rnb', 'soul'],
  'singer/songwriter': ['singer-songwriter', 'acoustic'],
  'holiday': ['christmas', 'holiday'],
  'christmas': ['christmas', 'holiday'],
  'soundtrack': ['soundtrack', 'movie'],
  'dance': ['dance', 'party'],
  'electronic': ['electronic', 'edm'],
  'classical': ['classical', 'instrumental'],
  'children\'s music': ['kids', 'family'],
};

/// The user's tags Apple Music's [info] points to, by name: a genre ("Pop",
/// "Hip-Hop/Rap"), a decade ("90s", "1990s") or "explicit"; then, when none
/// of the genres is a tag yet, the first genre as a new tag.
({List<String> mine, String? newTag}) infoTags(SongInfo info, Set<String> userTags) {
  final byLower = {for (final t in userTags) t.toLowerCase(): t};
  final mine = <String>[];
  void match(Iterable<String> spellings) {
    for (final s in spellings) {
      final tag = byLower[s];
      if (tag != null && !mine.contains(tag)) {
        mine.add(tag);
        return;
      }
    }
  }

  var genreMatched = false;
  for (final genre in info.genres) {
    final g = genre.toLowerCase();
    final before = mine.length;
    match([g, ...?_genreTags[g], ...g.split(RegExp(r'\s*[/&,]\s*'))]);
    genreMatched |= mine.length > before;
  }
  if (info.year case final y?) {
    final decade = y ~/ 10 * 10;
    final short = (decade % 100).toString().padLeft(2, '0');
    match(['${short}s', "$short's", '${decade}s', "$decade's"]);
  }
  if (info.explicit) match(['explicit']);
  final first = info.genres.firstOrNull?.toLowerCase();
  return (mine: mine, newTag: genreMatched || first == null ? null : first);
}

/// Tags to suggest for a song, facts first: the user's tags that match
/// its genre, decade and explicit rating (from Shazam or Apple Music) and
/// instrumental when that's certain, then guesses: what it sounds like and
/// the on-device model's picks from the user's tags. At most two new tags,
/// and a guess only becomes a new tag when no fact did. Tags the song
/// already has are left out.
List<TagSuggestion> suggestTags({
  SongFeatures? features,
  SongInfo info = SongInfo.none,
  required Set<String> userTags,
  required Set<String> onSong,
  List<String> modelPicks = const [],
  String? title,
  String? artist,
  Set<String> artists = const {},
  int max = 4,
}) {
  final byLower = {for (final t in userTags) t.toLowerCase(): t};
  final has = {for (final t in onSong) t.toLowerCase()};
  final seen = <String>{...has};
  final sure = <TagSuggestion>[];
  final guesses = <TagSuggestion>[];
  final newSure = <String>[];
  String? newGuess;

  void add(List<TagSuggestion> to, String tag, {bool isNew = false}) {
    if (seen.add(tag.toLowerCase())) {
      to.add(TagSuggestion(tag, isNew: isNew, sure: identical(to, sure)));
    }
  }

  /// The user's spelling of [word], or null after noting it as a new tag.
  void word(String word, {required bool fact}) {
    final spellings = _words[word]!;
    final mine = spellings.map((s) => byLower[s]).whereType<String>().firstOrNull;
    if (mine != null) {
      add(fact ? sure : guesses, mine);
    } else if (!spellings.any(has.contains)) {
      fact ? newSure.add(spellings.first) : newGuess ??= spellings.first;
    }
  }

  final fromInfo = infoTags(info, userTags);
  for (final t in fromInfo.mine) {
    add(sure, t);
  }
  if (info.explicit && !fromInfo.mine.any((t) => _words['explicit']!.contains(t.toLowerCase()))) {
    word('explicit', fact: true);
  }
  if (isInstrumental(features, info)) word('instrumental', fact: true);
  if (fromInfo.newTag case final t? when !has.contains(t) && !byLower.containsKey(t)) {
    newSure.add(t);
  }

  for (final w in features == null ? const <String>[] : soundWords(features)) {
    word(w, fact: false);
  }
  final about = '${title ?? ''} ${artist ?? ''}'.toLowerCase();
  for (final tag in modelPicks) {
    if (!userTags.contains(tag)) continue;
    final lower = tag.toLowerCase();
    if (_factOnly.contains(lower)) continue;
    // The model guesses artist tags from the title alone: only keep one
    // when the song is actually by (or featuring) that artist.
    if (artists.any((a) => a.contains(lower)) && !about.contains(lower)) continue;
    add(guesses, tag);
  }

  final news = [
    for (final t in newSure.take(2))
      if (seen.add(t.toLowerCase())) TagSuggestion(t, isNew: true, sure: true),
  ];
  if (news.isEmpty && newGuess != null && seen.add(newGuess!.toLowerCase())) {
    news.add(TagSuggestion(newGuess!, isNew: true));
  }
  final mine = [...sure, ...guesses].take(max - news.length);
  final out = [...mine, ...news];
  // Facts before guesses, new tags last within each.
  return [...out.where((t) => t.sure), ...out.where((t) => !t.sure)];
}

/// "72 bpm · Low energy · No vocals": what the Tag screen shows was heard.
/// [info]'s lyrics correct the vocals when Apple knows the song is sung.
({String bpm, String energy, String vocals}) describe(
  SongFeatures f, [
  SongInfo info = SongInfo.none,
]) => (
  bpm: f.bpm == null ? '–' : '${f.bpm!.round()}',
  energy: switch (f.energy) {
    null => '–',
    < 0.35 => 'Low',
    > 0.7 => 'High',
    _ => 'Medium',
  },
  vocals: switch (f.vocals) {
    null => info.lyrics == true ? 'Some' : '–',
    < instrumentalBelow when info.lyrics == true => 'Some',
    < instrumentalBelow => 'None',
    < 0.4 => 'Some',
    _ => 'Lots',
  },
);

/// Runs Music Understanding, Shazam and the on-device model for a song,
/// keeping each file's analysis and match so they're only done once.
class TagSuggester {
  static const _featuresFile = JsonFile('sound_analysis.json');
  static const _matchesFile = JsonFile('song_matches.json');
  static Map<String, SongFeatures>? _features;
  static Map<String, SongMatch>? _matches;

  /// Analysis results for [song], or null when it can't be listened to
  /// (an Apple Music song, an older iPhone, or a file iOS can't decode).
  static Future<SongFeatures?> features(Song song) async {
    if (song.isAppleMusic) return null;
    final cache = await _loadFeatures();
    final key = song.filePath;
    if (cache.containsKey(key)) return cache[key];
    final SongFeatures? f;
    try {
      f = await IntelligenceService.analyze(song.filePath);
    } on PlatformException {
      // Shazam, the model picks and the user's tags still make suggestions.
      return null;
    }
    if (f != null) {
      cache[key] = f;
      await _featuresFile.write({for (final e in cache.entries) e.key: e.value.toJson()});
    }
    return f;
  }

  /// Which song Shazam says the file is ([SongMatch.noMatch] if it doesn't
  /// know it), or null for Apple Music songs, without ShazamKit, or when
  /// Shazam can't be reached (tried again next time).
  static Future<SongMatch?> match(Song song) async {
    if (song.isAppleMusic) return null;
    final cache = await _loadMatches();
    final key = song.filePath;
    if (cache.containsKey(key)) return cache[key];
    final SongMatch? m;
    try {
      m = await IntelligenceService.identify(song.filePath);
    } on PlatformException {
      return null;
    }
    if (m != null) {
      cache[key] = m;
      await _matchesFile.write({for (final e in cache.entries) e.key: e.value.toJson()});
    }
    return m;
  }

  /// Files already listened to or looked up, which the whole-library pass
  /// skips.
  static Future<Set<String>> checked() async => {
    ...(await _loadFeatures()).keys,
    ...(await _loadMatches()).keys,
  };

  /// What's known about [song]: Apple Music's details for an Apple Music
  /// song, Shazam's for a file it recognised.
  static SongInfo infoFor(Song song, SongMatch? match) =>
      song.isAppleMusic || match == null || !match.matched ? song.info : match.info;

  /// Tags for [song] from what [features] and [match] found. [library] is
  /// every song, to tell which tags are artist names.
  static Future<List<TagSuggestion>> tagsFor(
    Song song,
    Set<String> userTags, {
    SongFeatures? features,
    SongMatch? match,
    Iterable<Song> library = const [],
  }) async {
    final info = infoFor(song, match);
    List<String> picks;
    try {
      picks = await IntelligenceService.pickTags(
        title: song.title,
        artist: song.artist,
        features: features,
        info: info,
        tags: (userTags.difference(song.tags).toList()..sort()),
      );
    } on PlatformException {
      picks = const [];
    }
    return suggestTags(
      features: features,
      info: info,
      userTags: userTags,
      onSong: song.tags,
      modelPicks: picks,
      title: song.title,
      artist: song.artist,
      artists: {
        for (final s in library)
          if (s.artist case final a? when a.isNotEmpty) a.toLowerCase(),
      },
    );
  }

  /// Listens to and looks up [song] at the same time, then suggests tags.
  static Future<({SongFeatures? features, SongMatch? match, List<TagSuggestion> tags})> suggest(
    Song song,
    Set<String> userTags, {
    Iterable<Song> library = const [],
  }) async {
    final (f, m) = await (features(song), match(song)).wait;
    final tags = await tagsFor(song, userTags, features: f, match: m, library: library);
    return (features: f, match: m, tags: tags);
  }

  static Future<Map<String, SongFeatures>> _loadFeatures() async {
    if (_features != null) return _features!;
    final json = await _featuresFile.read();
    return _features = {
      if (json is Map)
        for (final MapEntry(:key, :value) in json.entries)
          if (key is String && value is Map) key: SongFeatures.fromMap(value),
    };
  }

  static Future<Map<String, SongMatch>> _loadMatches() async {
    if (_matches != null) return _matches!;
    final json = await _matchesFile.read();
    return _matches = {
      if (json is Map)
        for (final MapEntry(:key, :value) in json.entries)
          if (key is String && value is Map) key: SongMatch.fromMap(value),
    };
  }
}
