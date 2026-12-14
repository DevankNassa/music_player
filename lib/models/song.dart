/// What Apple Music says about a song: the Tag tab suggests tags from it,
/// since Apple Music songs can't be listened to. Empty for files.
class SongInfo {
  final String? album;
  final List<String> genres;
  final int? year;
  final bool explicit;

  /// Whether Apple has lyrics for the song; null when unknown. True means
  /// someone sings in it, so it's never suggested as instrumental. False
  /// only means Apple has none on file.
  final bool? lyrics;

  const SongInfo({
    this.album,
    this.genres = const [],
    this.year,
    this.explicit = false,
    this.lyrics,
  });

  static const none = SongInfo();

  bool get isEmpty => genres.isEmpty && year == null && !explicit && lyrics == null;

  factory SongInfo.fromMap(Map<Object?, Object?> m) => SongInfo(
    album: m['album'] as String?,
    genres: (m['genres'] as List? ?? const []).whereType<String>().toList(),
    year: (m['year'] as num?)?.toInt(),
    explicit: m['explicit'] == true,
    lyrics: m['lyrics'] as bool?,
  );

  Map<String, Object?> toJson() => {
    'album': album,
    'genres': genres,
    'year': year,
    'explicit': explicit,
    'lyrics': lyrics,
  };
}

/// Where a song's audio comes from.
enum SongSource { file, appleMusic }

class Song {
  /// The song's id throughout the app. For a file it's the file's path; for
  /// an Apple Music song it's `applemusic:<id>` (see [appleMusicKey]).
  final String filePath;
  final String title;
  final String? artist;
  final Set<String> tags;
  final SongSource source;

  /// MusicKit's id for an Apple Music song.
  final String? appleMusicId;

  /// The standard recording code (ISRC), when known. Tags of Apple Music
  /// songs are kept under it so they follow the song across devices.
  final String? isrc;

  /// Apple Music's genres, year and rating; empty for files.
  final SongInfo info;

  Song({
    required this.filePath,
    required this.title,
    this.artist,
    Set<String>? tags,
    this.source = SongSource.file,
    this.appleMusicId,
    this.isrc,
    this.info = SongInfo.none,
  }) : tags = tags ?? <String>{};

  /// An Apple Music song, identified by MusicKit's [id].
  factory Song.appleMusic({
    required String id,
    required String title,
    String? artist,
    String? isrc,
    Set<String>? tags,
    SongInfo info = SongInfo.none,
  }) => Song(
    filePath: appleMusicKey(id),
    title: title,
    artist: artist,
    tags: tags,
    source: SongSource.appleMusic,
    appleMusicId: id,
    isrc: isrc,
    info: info,
  );

  static String appleMusicKey(String id) => 'applemusic:$id';

  bool get isAppleMusic => source == SongSource.appleMusic;

  Song copyWith({Set<String>? tags}) {
    return Song(
      filePath: filePath,
      title: title,
      artist: artist,
      tags: tags ?? this.tags,
      source: source,
      appleMusicId: appleMusicId,
      isrc: isrc,
      info: info,
    );
  }
}
