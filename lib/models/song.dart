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

  Song({
    required this.filePath,
    required this.title,
    this.artist,
    Set<String>? tags,
    this.source = SongSource.file,
    this.appleMusicId,
    this.isrc,
  }) : tags = tags ?? <String>{};

  /// An Apple Music song, identified by MusicKit's [id].
  factory Song.appleMusic({
    required String id,
    required String title,
    String? artist,
    String? isrc,
    Set<String>? tags,
  }) => Song(
    filePath: appleMusicKey(id),
    title: title,
    artist: artist,
    tags: tags,
    source: SongSource.appleMusic,
    appleMusicId: id,
    isrc: isrc,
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
    );
  }
}
