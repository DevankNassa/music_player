import 'dart:io';

import 'package:audiotags/audiotags.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Tags to add to and remove from a song. Saves go by what changes, not by
/// the whole set, so tags another device put in the file meanwhile stay.
class TagChange {
  final Set<String> add;
  final Set<String> remove;

  const TagChange({this.add = const {}, this.remove = const {}});

  TagChange.between(Set<String> before, Set<String> after)
    : add = after.difference(before),
      remove = before.difference(after);

  Set<String> applyTo(Set<String> tags) => {...tags.difference(remove), ...add};

  /// This change followed by [next].
  TagChange then(TagChange next) => TagChange(
    add: {...add.difference(next.remove), ...next.add},
    remove: {...remove.difference(next.add), ...next.remove},
  );
}

/// Reads/writes Instant Playlist tags using the song file's own metadata.
///
/// Tags are stored in the standard "genre" field (ID3 TCON / equivalent),
/// semicolon-separated, since that's the metadata field closest in meaning
/// to a free-form label and is supported across formats by [AudioTags].
class TagService {
  static const _separator = ';';

  static Future<Tag?> readRawTag(String filePath) => AudioTags.read(filePath);

  static Set<String> extractTags(Tag? tag) {
    final genre = tag?.genre;
    if (genre == null || genre.trim().isEmpty) return <String>{};
    return genre
        .split(_separator)
        .map((t) => t.trim())
        .where((t) => t.isNotEmpty)
        .toSet();
  }

  /// Applies [change] to the tags in the file as it is now, and returns the
  /// tags it then has.
  ///
  /// The song itself is only touched at the very end: a copy is tagged and
  /// read back, and [replace] then puts it in the song's place. If anything
  /// goes wrong before that, the song is as it was.
  static Future<Set<String>> changeTags(
    String filePath,
    TagChange change, {
    Future<void> Function(File tagged, String filePath) replace = swapIn,
  }) async {
    // A link stays a link; the file it points to is the one that changes.
    final path = await File(filePath).resolveSymbolicLinks();
    final original = await AudioTags.read(path);
    final before = extractTags(original);
    final after = change.applyTo(before);
    if (setEquals(before, after)) return after;

    final copy = File(
      p.join(
        (await getTemporaryDirectory()).path,
        '$tempPrefix${DateTime.now().microsecondsSinceEpoch}${p.extension(path)}',
      ),
    );
    try {
      await copy.parent.create(recursive: true);
      await File(path).copy(copy.path);
      await AudioTags.write(copy.path, _withGenre(original, after.join(_separator)));
      await _check(copy, original, after);
      await replace(copy, path);
    } finally {
      if (copy.existsSync()) await copy.delete();
    }
    return after;
  }

  /// Names of the files made while saving start with this, so a scan never
  /// takes one for a song.
  static const tempPrefix = '.instant-playlist-';

  /// Puts [tagged] in the place of the file at [path] in one step, so being
  /// closed or running out of space can't leave half a song.
  @visibleForTesting
  static Future<void> swapIn(File tagged, String path) async {
    try {
      await tagged.rename(path);
      return;
    } on FileSystemException {
      // On another disk than the temp folder: bring it next to the song first.
    }
    final beside = File(p.join(p.dirname(path), p.basename(tagged.path)));
    try {
      await tagged.copy(beside.path);
      await beside.rename(path);
    } on FileSystemException catch (e) {
      // EPERM or EACCES: files can be changed here, but not added. Then the
      // song has to be written over.
      if (e.osError?.errorCode case 1 || 13) {
        await tagged.copy(path);
      } else {
        rethrow;
      }
    } finally {
      if (beside.existsSync()) await beside.delete();
    }
  }

  /// The plugin only changes the fields that differ from the file's own, so
  /// everything but the genre is passed back as it was read.
  static Tag _withGenre(Tag? old, String genre) => Tag(
    title: old?.title,
    trackArtist: old?.trackArtist,
    album: old?.album,
    albumArtist: old?.albumArtist,
    year: old?.year,
    genre: genre,
    trackNumber: old?.trackNumber,
    trackTotal: old?.trackTotal,
    discNumber: old?.discNumber,
    discTotal: old?.discTotal,
    lyrics: old?.lyrics,
    pictures: old?.pictures ?? const [],
    bpm: old?.bpm,
  );

  /// Reads the tagged copy back and throws unless it's the same song with
  /// the new tags.
  static Future<void> _check(File copy, Tag? original, Set<String> tags) async {
    final saved = await AudioTags.read(copy.path);
    final same =
        setEquals(extractTags(saved), tags) &&
        saved?.title == original?.title &&
        saved?.trackArtist == original?.trackArtist &&
        saved?.album == original?.album &&
        (saved?.pictures.length ?? 0) == (original?.pictures.length ?? 0) &&
        (original?.duration == null || saved == null || saved.duration == original!.duration);
    if (!same) throw const FileSystemException("The tagged copy didn't match the song");
  }
}
