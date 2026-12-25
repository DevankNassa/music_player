import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../models/song.dart';
import '../services/library_service.dart';
import '../services/tag_service.dart';

/// The app's shared song library. Tags are persisted straight to each
/// file's own metadata (see TagService), so this store is just an
/// in-memory reflection of what's on disk for the songs added this run.
///
/// Apple Music songs (see AppleMusicStore) sit next to the files. They have
/// no file to write into, so their tags go to [appleMusicTagWriter].
///
/// Folders added via [addFolder] are watched for new files for the rest of
/// the session, so dropping a new track into a watched folder adds it
/// automatically. Picked folders are restored on launch (see
/// LibraryService.restoreFolders).
class LibraryStore extends ChangeNotifier {
  final List<Song> _songs = [];
  List<Song> _appleMusic = const [];

  /// Saves an Apple Music song's tags (in the app and iCloud).
  Future<void> Function(Song song, Set<String> tags)? appleMusicTagWriter;
  final Set<String> _knownPaths = {};
  final List<String> _watchedFolders = [];
  final Map<String, StreamSubscription<FileSystemEvent>> _watchSubscriptions = {};
  final _tagDeleted = StreamController<String>.broadcast();
  String? _builtInFolder;

  /// Every song: files first, then Apple Music.
  List<Song> get songs => _allSongs ??= List.unmodifiable([..._songs, ..._appleMusic]);

  List<Song> get fileSongs => _fileSongs ??= List.unmodifiable(_songs);
  List<Song> get appleMusicSongs => _appleMusic;

  /// Replaces the Apple Music songs (when they load, or the user changes
  /// what to bring in).
  void setAppleMusicSongs(List<Song> songs) {
    _appleMusic = List.unmodifiable(songs);
    notifyListeners();
  }
  List<String> get watchedFolders => List.unmodifiable(_watchedFolders);

  /// The iOS app's own Documents folder, which is always in the library and
  /// can't be removed.
  String? get builtInFolder => _builtInFolder;

  /// Fires with a tag's name after [deleteTag] removes it from every song,
  /// so screens holding on to it (the Mix faders) can let go.
  Stream<String> get tagDeleted => _tagDeleted.stream;

  Set<String> get allTags => _allTags ??= Set.unmodifiable(_songsPerTag.keys);

  int songCountWithTag(String tag) => _songsPerTag[tag] ?? 0;

  /// Worked out once per change, not on every read: the open tabs read these
  /// many times each time anything on screen changes, and with thousands of
  /// songs going through them all each time made every tap stutter.
  List<Song>? _allSongs;
  List<Song>? _fileSongs;
  Set<String>? _allTags;
  Map<String, int>? _tagCounts;

  Map<String, int> get _songsPerTag {
    if (_tagCounts case final counts?) return counts;
    final counts = <String, int>{};
    for (final song in songs) {
      for (final tag in song.tags) {
        counts[tag] = (counts[tag] ?? 0) + 1;
      }
    }
    return _tagCounts = counts;
  }

  /// Every change to the songs ends here, so this is where the lists above
  /// go out of date.
  @override
  void notifyListeners() {
    _allSongs = null;
    _fileSongs = null;
    _allTags = null;
    _tagCounts = null;
    super.notifyListeners();
  }

  int songCountIn(String folder) => _songs.where((s) => p.isWithin(folder, s.filePath)).length;

  void addSongs(List<Song> newSongs) {
    final toAdd = newSongs.where((s) => _knownPaths.add(s.filePath)).toList();
    if (toAdd.isEmpty) return;
    _songs.addAll(toAdd);
    notifyListeners();
  }

  /// Songs read and songs found so far by the folder scans running now;
  /// both 0 when nothing is being scanned.
  int _scanDone = 0;
  int _scanTotal = 0;
  int _scansRunning = 0;

  bool get isScanning => _scansRunning > 0;
  int get scanDone => _scanDone;
  int get scanTotal => _scanTotal;

  Future<void> addFolder(String folderPath, {bool builtIn = false}) async {
    if (builtIn) _builtInFolder = folderPath;
    _scansRunning++;
    notifyListeners();
    try {
      final paths = (await LibraryService.listAudioFiles(folderPath))
          .where((path) => !_knownPaths.contains(path))
          .toList();
      _scanTotal += paths.length;
      notifyListeners();
      // Songs appear in batches as they're read, so a big folder fills in
      // instead of showing nothing until the end.
      final batch = <Song>[];
      for (final path in paths) {
        batch.add(await LibraryService.loadSongFromPath(path));
        _scanDone++;
        if (batch.length == 25) {
          addSongs([...batch]);
          batch.clear();
        }
      }
      addSongs(batch);
    } finally {
      if (--_scansRunning == 0) {
        _scanDone = 0;
        _scanTotal = 0;
      }
      notifyListeners();
    }
    if (!_watchedFolders.contains(folderPath)) {
      _watchedFolders.add(folderPath);
      _watchFolder(folderPath);
    }
  }

  /// Drops [folderPath]'s songs from the library, stops watching it and
  /// forgets the folder so it isn't restored on the next launch. Tags live
  /// in the files, so they come back if the folder is added again.
  Future<void> removeFolder(String folderPath) async {
    if (folderPath == _builtInFolder || !_watchedFolders.remove(folderPath)) return;
    await _watchSubscriptions.remove(folderPath)?.cancel();
    _songs.removeWhere((s) {
      final orphaned =
          p.isWithin(folderPath, s.filePath) &&
          !_watchedFolders.any((f) => p.isWithin(f, s.filePath));
      if (orphaned) _knownPaths.remove(s.filePath);
      return orphaned;
    });
    notifyListeners();
    await LibraryService.forgetFolder(folderPath);
  }

  /// Removes [tag] from every song that has it. Songs whose files couldn't
  /// be written keep the tag; their count is returned.
  Future<int> deleteTag(String tag) async {
    var failed = 0;
    for (final song in songs.where((s) => s.tags.contains(tag)).toList()) {
      try {
        await setTags(song, {...song.tags}..remove(tag));
      } on TagWriteException {
        failed++;
      }
    }
    _tagDeleted.add(tag);
    return failed;
  }

  /// Picks up songs added to or deleted from the folders while the app
  /// wasn't watching, e.g. synced by Syncthing while in the background, or
  /// on iOS, where folders can't be watched at all.
  Future<void> rescanFolders() async {
    final onDisk = <String>{};
    for (final folder in _watchedFolders) {
      onDisk.addAll(await LibraryService.listAudioFiles(folder));
    }

    final before = _songs.length;
    _songs.removeWhere((s) {
      final inFolder = _watchedFolders.any((f) => p.isWithin(f, s.filePath));
      final gone = inFolder && !onDisk.contains(s.filePath);
      if (gone) _knownPaths.remove(s.filePath);
      return gone;
    });
    var changed = _songs.length != before;

    for (final path in onDisk) {
      if (!_knownPaths.add(path)) continue;
      _songs.add(await LibraryService.loadSongFromPath(path));
      changed = true;
    }
    if (changed) notifyListeners();
  }

  void _watchFolder(String folderPath) {
    if (!FileSystemEntity.isWatchSupported) return;
    final sub = Directory(folderPath)
        .watch(events: FileSystemEvent.create, recursive: true)
        .listen((event) async {
      if (event.isDirectory) return;
      if (!isAudioFile(event.path)) return;
      if (!_knownPaths.add(event.path)) return;
      final song = await LibraryService.loadSongFromPath(event.path);
      _songs.add(song);
      notifyListeners();
    }, onError: (_) {});
    _watchSubscriptions[folderPath] = sub;
  }

  /// Throws [TagWriteException] if the file couldn't be written, so the UI
  /// can tell the user instead of the tag silently not sticking.
  Future<void> setTags(Song song, Set<String> tags) async {
    if (song.isAppleMusic) {
      await appleMusicTagWriter?.call(song, tags);
      final i = _appleMusic.indexWhere((s) => s.filePath == song.filePath);
      if (i != -1) {
        _appleMusic = List.unmodifiable([..._appleMusic]..[i] = song.copyWith(tags: tags));
        notifyListeners();
      }
      return;
    }
    try {
      await _writeTags(song.filePath, tags);
    } catch (e) {
      throw TagWriteException("Couldn't save tags to this file: $e");
    }
    final index = _songs.indexWhere((s) => s.filePath == song.filePath);
    if (index != -1) {
      _songs[index] = song.copyWith(tags: tags);
      notifyListeners();
    }
  }

  /// Android blocks path writes to files another app (e.g. Syncthing)
  /// created, so the tags go into a temp copy that's then written back
  /// through the picked folder's grant.
  static Future<void> _writeTags(String filePath, Set<String> tags) async {
    if (!Platform.isAndroid) return TagService.writeTags(filePath, tags);
    final temp = File(p.join(
      (await getTemporaryDirectory()).path,
      'tagging-${DateTime.now().microsecondsSinceEpoch}${p.extension(filePath)}',
    ));
    await File(filePath).copy(temp.path);
    try {
      await TagService.writeTags(temp.path, tags);
      await LibraryService.writeBack(filePath, temp.path);
    } finally {
      await temp.delete();
    }
  }

  @override
  void dispose() {
    for (final sub in _watchSubscriptions.values) {
      sub.cancel();
    }
    _tagDeleted.close();
    super.dispose();
  }
}

class TagWriteException implements Exception {
  final String message;
  const TagWriteException(this.message);

  @override
  String toString() => message;
}
