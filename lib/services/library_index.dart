import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../models/song.dart';
import 'library_service.dart';

/// A song file found in a folder. [song] is what was read from it last
/// time, or null when it has to be read (again).
class ScannedFile {
  final String path;

  /// Size, modified and changed times, which move whenever the file does.
  final List<int> stamp;
  Song? song;

  ScannedFile(this.path, this.stamp, this.song);
}

/// Remembers what was read from a music folder's files, so a launch only
/// opens the files that are new or have changed since.
///
/// It's only a copy: the tags live in the files. It's kept in the cache
/// directory, where the system may delete it; the files are then read again.
class LibraryIndex {
  static const _version = 1;

  final String folder;

  /// How the folder is known between launches: the app's own folder moves
  /// with each update on iOS, so it can't go by its path.
  final String _key;

  LibraryIndex(this.folder, {bool builtIn = false}) : _key = builtIn ? 'app' : folder;

  /// The audio files anywhere under the folder, in the order the system
  /// lists them. [upToDate] is false when [save] would store something new.
  Future<({List<ScannedFile> files, bool upToDate})> scan() async {
    final index = await _file();
    final (folder, key) = (this.folder, _key);
    return Isolate.run(() => _scan(folder, key, index));
  }

  /// Remembers the [files] that have been read.
  Future<void> save(List<ScannedFile> files) async {
    final index = await _file();
    if (index == null) return;
    final (folder, key) = (this.folder, _key);
    await Isolate.run(() {
      try {
        final json = jsonEncode({
          'version': _version,
          'folder': key,
          'files': {
            for (final f in files)
              if (f.song case final song?)
                p.relative(f.path, from: folder): [
                  ...f.stamp,
                  song.title,
                  song.artist,
                  song.tags.toList(),
                ],
          },
        });
        index.parent.createSync(recursive: true);
        // Swapped in whole, so being closed halfway can't leave half a file.
        File('${index.path}.new')
          ..writeAsStringSync(json)
          ..renameSync(index.path);
      } catch (_) {}
    });
  }

  Future<void> delete() async {
    try {
      await (await _file())?.delete();
    } catch (_) {}
  }

  Future<File?> _file() async {
    try {
      final dir = await getApplicationCacheDirectory();
      // FNV-1a: a short file name that's the same on every launch.
      var hash = 0x811c9dc5;
      for (final byte in utf8.encode(_key)) {
        hash = ((hash ^ byte) * 0x01000193) & 0xffffffff;
      }
      return File(p.join(dir.path, 'library_index_${hash.toRadixString(16)}.json'));
    } catch (_) {
      return null;
    }
  }

  static ({List<ScannedFile> files, bool upToDate}) _scan(String folder, String key, File? index) {
    final known = _read(key, index);
    final files = <ScannedFile>[];
    var reused = 0;
    final dir = Directory(folder);
    if (dir.existsSync()) {
      for (final entity in dir.listSync(recursive: true, followLinks: false)) {
        if (entity is! File || !isAudioFile(entity.path)) continue;
        final stat = entity.statSync();
        final stamp = [
          stat.size,
          stat.modified.microsecondsSinceEpoch,
          stat.changed.microsecondsSinceEpoch,
        ];
        final song = _songFrom(entity.path, stamp, known[p.relative(entity.path, from: folder)]);
        if (song != null) reused++;
        files.add(ScannedFile(entity.path, stamp, song));
      }
    }
    return (files: files, upToDate: reused == files.length && reused == known.length);
  }

  static Map<String, Object?> _read(String key, File? index) {
    try {
      final json = jsonDecode(index!.readAsStringSync()) as Map<String, Object?>;
      if (json['version'] == _version && json['folder'] == key) {
        return json['files']! as Map<String, Object?>;
      }
    } catch (_) {
      // Missing or damaged: every file is read again.
    }
    return const {};
  }

  static Song? _songFrom(String path, List<int> stamp, Object? entry) {
    if (entry case [
      final int size,
      final int modified,
      final int changed,
      final String title,
      final String? artist,
      final List<Object?> tags,
    ] when size == stamp[0] && modified == stamp[1] && changed == stamp[2]) {
      return Song(filePath: path, title: title, artist: artist, tags: {...tags.cast<String>()});
    }
    return null;
  }
}
