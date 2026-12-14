import 'package:flutter/services.dart';

import '../models/song.dart';
import 'apple_services.dart';
import 'json_file.dart';

class TagSuggestion {
  final String tag;

  /// Not one of the user's tags yet.
  final bool isNew;

  const TagSuggestion(this.tag, {this.isNew = false});

  @override
  bool operator ==(Object other) =>
      other is TagSuggestion && other.tag == tag && other.isNew == isNew;

  @override
  int get hashCode => Object.hash(tag, isNew);

  @override
  String toString() => isNew ? '$tag (new)' : tag;
}

/// Words the sound of a song suggests, each with the tags people use for
/// it. The first spelling is used when it becomes a new tag.
const _words = {
  'slow': ['slow'],
  'fast': ['fast'],
  'calm': ['calm', 'chill', 'mellow', 'relaxed', 'relax', 'soft'],
  'upbeat': ['upbeat', 'energetic', 'high energy', 'hype', 'party'],
  'instrumental': ['instrumental', 'no vocals'],
  'loud': ['loud'],
  'quiet': ['quiet'],
};

/// Share of the song with a voice heard below which it counts as
/// instrumental. Music Understanding only marks the stretches where it's
/// sure of a voice, so rap and vocals low in the mix can cover well under a
/// tenth of a song with lyrics: only call it instrumental when there is
/// next to no voice at all.
const instrumentalBelow = 0.02;

/// What [f] sounds like, as keys of [_words].
List<String> soundWords(SongFeatures f) => [
  if (f.energy != null && f.energy! < 0.35) 'calm',
  if (f.energy != null && f.energy! > 0.7) 'upbeat',
  if (f.vocals != null && f.vocals! < instrumentalBelow) 'instrumental',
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

/// Tags to suggest for a song: the user's own tags that match what it
/// sounds like (or, for Apple Music, its genre, decade and rating), then the
/// on-device model's picks from the user's tags, then at most one new tag.
/// Tags the song already has are left out.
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
  final out = <TagSuggestion>[];
  final seen = <String>{...has};
  String? newTag;

  void add(String tag, {bool isNew = false}) {
    if (seen.add(tag.toLowerCase())) out.add(TagSuggestion(tag, isNew: isNew));
  }

  for (final word in features == null ? const <String>[] : soundWords(features)) {
    final spellings = _words[word]!;
    final mine = spellings.map((s) => byLower[s]).whereType<String>().firstOrNull;
    if (mine != null) {
      add(mine);
    } else if (!spellings.any(has.contains)) {
      newTag ??= spellings.first;
    }
  }
  final fromInfo = infoTags(info, userTags);
  fromInfo.mine.forEach(add);
  if (fromInfo.newTag case final t? when !has.contains(t) && !byLower.containsKey(t)) {
    newTag ??= t;
  }
  final about = '${title ?? ''} ${artist ?? ''}'.toLowerCase();
  for (final tag in modelPicks) {
    if (!userTags.contains(tag)) continue;
    // The model guesses artist tags from the title alone: only keep one
    // when the song is actually by (or featuring) that artist.
    final lower = tag.toLowerCase();
    if (artists.any((a) => a.contains(lower)) && !about.contains(lower)) continue;
    add(tag);
  }
  final existing = out.take(newTag == null ? max : max - 1).toList();
  if (newTag != null && !seen.contains(newTag)) existing.add(TagSuggestion(newTag, isNew: true));
  return existing;
}

/// "72 bpm · Low energy · No vocals": what the Tag screen shows was heard.
({String bpm, String energy, String vocals}) describe(SongFeatures f) => (
  bpm: f.bpm == null ? '–' : '${f.bpm!.round()}',
  energy: switch (f.energy) {
    null => '–',
    < 0.35 => 'Low',
    > 0.7 => 'High',
    _ => 'Medium',
  },
  vocals: switch (f.vocals) {
    null => '–',
    < instrumentalBelow => 'None',
    < 0.4 => 'Some',
    _ => 'Lots',
  },
);

/// Runs Music Understanding and the on-device model for a song, keeping
/// each file's analysis so it's only done once.
class TagSuggester {
  static const _cacheFile = JsonFile('sound_analysis.json');
  static Map<String, SongFeatures>? _cache;

  /// Analysis results for [song], or null when it can't be listened to
  /// (an Apple Music song, an older iPhone, or a file iOS can't decode).
  static Future<SongFeatures?> features(Song song) async {
    if (song.isAppleMusic) return null;
    final cache = await _loadCache();
    final key = song.filePath;
    if (cache.containsKey(key)) return cache[key];
    final SongFeatures? f;
    try {
      f = await IntelligenceService.analyze(song.filePath);
    } on PlatformException {
      // The model picks and the user's tags still make suggestions.
      return null;
    }
    if (f != null) {
      cache[key] = f;
      await _cacheFile.write({for (final e in cache.entries) e.key: e.value.toJson()});
    }
    return f;
  }

  /// [library] is every song, to tell which tags are artist names.
  static Future<({SongFeatures? features, List<TagSuggestion> tags})> suggest(
    Song song,
    Set<String> userTags, {
    Iterable<Song> library = const [],
  }) async {
    final f = await features(song);
    List<String> picks;
    try {
      picks = await IntelligenceService.pickTags(
        title: song.title,
        artist: song.artist,
        features: f,
        info: song.info,
        tags: (userTags.difference(song.tags).toList()..sort()),
      );
    } on PlatformException {
      picks = const [];
    }
    return (
      features: f,
      tags: suggestTags(
        features: f,
        info: song.info,
        userTags: userTags,
        onSong: song.tags,
        modelPicks: picks,
        title: song.title,
        artist: song.artist,
        artists: {
          for (final s in library)
            if (s.artist case final a? when a.isNotEmpty) a.toLowerCase(),
        },
      ),
    );
  }

  static Future<Map<String, SongFeatures>> _loadCache() async {
    if (_cache != null) return _cache!;
    final json = await _cacheFile.read();
    return _cache = {
      if (json is Map)
        for (final MapEntry(:key, :value) in json.entries)
          if (key is String && value is Map) key: SongFeatures.fromMap(value),
    };
  }
}
