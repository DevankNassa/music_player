import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../models/song.dart';
import '../services/library_index.dart';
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
  /// Changes the tags in a file and returns the ones it then has; tests pass
  /// their own.
  final Future<Set<String>> Function(String filePath, TagChange change) _writeFile;

  LibraryStore({Future<Set<String>> Function(String filePath, TagChange change)? writeFile})
    : _writeFile = writeFile ?? _changeTags;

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

  /// The folder is listed (and watched) straight away; its songs follow as
  /// they're read.
  Future<void> addFolder(String folderPath, {bool builtIn = false}) {
    if (builtIn) _builtInFolder = folderPath;
    if (!_watchedFolders.contains(folderPath)) {
      _watchedFolders.add(folderPath);
      _watchFolder(folderPath);
    }
    final scan = _scanFolder(folderPath, builtIn: builtIn);
    _scans.add(scan);
    return scan.whenComplete(() => _scans.remove(scan));
  }

  /// The folder scans running now.
  final Set<Future<void>> _scans = {};

  Future<void> _scanFolder(String folderPath, {required bool builtIn}) async {
    bool removed() => !_watchedFolders.contains(folderPath);
    _scansRunning++;
    notifyListeners();
    try {
      final index = LibraryIndex(folderPath, builtIn: builtIn);
      final (:files, :upToDate) = await index.scan();
      if (removed()) return;
      // Files that haven't changed since last time show up at once.
      final known = [for (final f in files) ?f.song];
      addSongs(known);
      final unread = [
        for (final f in files)
          if (f.song == null && !_knownPaths.contains(f.path)) f,
      ];
      _scanTotal += unread.length;
      notifyListeners();
      // The rest appear in batches as they're read, so a big folder fills in
      // instead of showing nothing until the end.
      final batch = <Song>[];
      for (var i = 0; i < unread.length; i += _readsAtOnce) {
        final files = unread.skip(i).take(_readsAtOnce).toList();
        final read = await Future.wait([for (final f in files) LibraryService.readSong(f.path)]);
        if (removed()) return;
        for (final (j, r) in read.indexed) {
          batch.add(r.song);
          // One that couldn't be read is tried again next time.
          if (r.readable) files[j].song = r.song;
        }
        _scanDone += files.length;
        if (batch.length >= 24) {
          addSongs([...batch]);
          batch.clear();
        }
      }
      addSongs(batch);
      if (known.isNotEmpty && unread.isNotEmpty) _sortLike(files);
      if (!upToDate) unawaited(index.save(files));
    } finally {
      if (--_scansRunning == 0) {
        _scanDone = 0;
        _scanTotal = 0;
      }
      notifyListeners();
    }
  }

  /// Reading a file is mostly waiting, so a few go at once.
  static const _readsAtOnce = 8;

  /// Puts a folder's songs in the order of [files], among the places they
  /// already have, so a song that had to be read again doesn't move.
  void _sortLike(List<ScannedFile> files) {
    final order = {for (final (i, f) in files.indexed) f.path: i};
    final places = [
      for (final (i, s) in _songs.indexed)
        if (order.containsKey(s.filePath)) i,
    ];
    final sorted = [for (final i in places) _songs[i]]
      ..sort((a, b) => order[a.filePath]!.compareTo(order[b.filePath]!));
    for (final (i, place) in places.indexed) {
      _songs[place] = sorted[i];
    }
    notifyListeners();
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
    await LibraryIndex(folderPath).delete();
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
    // While a song still has it, its pin and fader stay too.
    if (failed == 0) _tagDeleted.add(tag);
    return failed;
  }

  /// Picks up songs added to, changed in or deleted from the folders while
  /// the app wasn't watching, e.g. synced by Syncthing while in the
  /// background, or on iOS, where folders can't be watched at all.
  Future<void> rescanFolders() {
    // One at a time; a change noticed during a rescan gets another one.
    if (_rescan case final running?) {
      _rescanAgain = true;
      return running;
    }
    return _rescan = () async {
      try {
        do {
          _rescanAgain = false;
          // A folder still being read isn't complete enough to compare with.
          await Future.wait([..._scans]);
          await _rescanOnce();
        } while (_rescanAgain);
      } finally {
        _rescan = null;
      }
    }();
  }

  Future<void>? _rescan;
  bool _rescanAgain = false;

  Future<void> _rescanOnce() async {
    // Folders added from here on have their own scan.
    final folders = [..._watchedFolders];
    final onDisk = <String>{};
    final found = <String, Song>{};
    final savesBefore = _saveCount;
    for (final folder in folders) {
      final index = LibraryIndex(folder, builtIn: folder == _builtInFolder);
      final (:files, :upToDate) = await index.scan();
      for (final file in files) {
        onDisk.add(file.path);
        if (file.song == null) {
          final (:song, :readable) = await LibraryService.readSong(file.path);
          if (readable) file.song = song;
          // One that can't be read right now keeps what's known about it.
          if (!readable && _knownPaths.contains(file.path)) continue;
          found[file.path] = song;
        } else {
          found[file.path] = file.song!;
        }
      }
      if (!upToDate) await index.save(files);
    }

    final before = _songs.length;
    _songs.removeWhere((s) {
      final inFolder = folders.any((f) => p.isWithin(f, s.filePath));
      final gone = inFolder && !onDisk.contains(s.filePath);
      if (gone) _knownPaths.remove(s.filePath);
      return gone;
    });
    var changed = _songs.length != before;

    for (final (i, old) in _songs.indexed) {
      final now = found.remove(old.filePath);
      if (now == null) continue;
      // Being saved, or saved since the scan started: what the scan read may
      // be from before that.
      if (_saves.containsKey(old.filePath)) continue;
      if ((_savedAt[old.filePath] ?? 0) > savesBefore) continue;
      if (now.title == old.title && now.artist == old.artist && setEquals(now.tags, old.tags)) {
        continue;
      }
      _songs[i] = now;
      changed = true;
    }
    for (final MapEntry(key: path, value: song) in found.entries) {
      // The folder may have been removed during the scan.
      if (!_watchedFolders.any((f) => p.isWithin(f, path)) || !_knownPaths.add(path)) continue;
      _songs.add(song);
      changed = true;
    }
    if (changed) notifyListeners();
  }

  void _watchFolder(String folderPath) {
    if (!FileSystemEntity.isWatchSupported) return;
    final sub = Directory(folderPath)
        .watch(recursive: true)
        .listen((event) {
      final paths = [event.path, if (event is FileSystemMoveEvent) ?event.destination];
      if (!event.isDirectory && !paths.any(isAudioFile)) return;
      // A song being copied in keeps changing; read it once that stops.
      _settled?.cancel();
      _settled = Timer(_settleTime, () => unawaited(rescanFolders()));
    }, onError: (_) {});
    _watchSubscriptions[folderPath] = sub;
  }

  Timer? _settled;
  static const _settleTime = Duration(seconds: 2);

  /// Shows [tags] on [song] at once and saves them to its file, one save at
  /// a time per file. Throws [TagWriteException] and puts the old tags back
  /// if the file couldn't be written, so the UI can tell the user instead of
  /// the tag silently not sticking.
  ///
  /// Only the difference between [song]'s tags and [tags] is applied: the
  /// copy the caller had may be a tap behind, and another device may have
  /// tagged the file since it was read.
  Future<void> setTags(Song song, Set<String> tags) async {
    final change = TagChange.between(song.tags, tags);
    final path = song.filePath;
    if (song.isAppleMusic) {
      final i = _appleMusic.indexWhere((s) => s.filePath == path);
      final now = change.applyTo(i == -1 ? song.tags : _appleMusic[i].tags);
      if (i != -1) {
        _appleMusic = List.unmodifiable([..._appleMusic]..[i] = song.copyWith(tags: now));
        notifyListeners();
      }
      await appleMusicTagWriter?.call(song, now);
      return;
    }
    final shown = _songs.where((s) => s.filePath == path).firstOrNull?.tags ?? song.tags;
    final saves = _saves.putIfAbsent(path, () => _FileSaves(shown));
    // Shown straight away; saving rewrites the whole file, which takes a
    // while for a big one.
    _showTags(path, change.applyTo(shown));
    final previous = saves.last;
    final done = Completer<void>();
    saves.last = done.future;
    try {
      // Two writes to one file at the same time cut the song short.
      await previous;
      final whole = saves.missed.then(change);
      try {
        saves.inFile = await _writeFile(path, whole);
        saves.missed = const TagChange();
        _savedAt[path] = ++_saveCount;
      } catch (_) {
        // The next save in line, if there is one, tries again.
        saves.missed = whole;
        rethrow;
      }
    } catch (e) {
      throw TagWriteException("Couldn't save tags to this file: $e");
    } finally {
      if (saves.last == done.future) {
        // What's really in the file: the old tags after a failure, and any
        // that came from another device.
        _saves.remove(path);
        _showTags(path, saves.inFile);
      }
      done.complete();
    }
  }

  final Map<String, _FileSaves> _saves = {};

  /// Saves done so far, and which of them was the last for each file.
  int _saveCount = 0;
  final Map<String, int> _savedAt = {};

  void _showTags(String path, Set<String> tags) {
    final index = _songs.indexWhere((s) => s.filePath == path);
    if (index == -1 || setEquals(_songs[index].tags, tags)) return;
    _songs[index] = _songs[index].copyWith(tags: tags);
    notifyListeners();
  }

  /// Android blocks path writes to files another app (e.g. Syncthing)
  /// created, so there the tagged copy is written back through the picked
  /// folder's grant.
  static Future<Set<String>> _changeTags(String filePath, TagChange change) => Platform.isAndroid
      ? TagService.changeTags(
          filePath,
          change,
          replace: (tagged, _) => LibraryService.writeBack(filePath, tagged.path),
        )
      : TagService.changeTags(filePath, change);

  @override
  void dispose() {
    _settled?.cancel();
    for (final sub in _watchSubscriptions.values) {
      sub.cancel();
    }
    _tagDeleted.close();
    super.dispose();
  }
}

/// The saves running and waiting for one file.
class _FileSaves {
  /// The tags known to be in the file.
  Set<String> inFile;

  /// What failed saves were meant to change.
  TagChange missed = const TagChange();

  /// Done when the last save in line is.
  Future<void>? last;

  _FileSaves(this.inFile);
}

class TagWriteException implements Exception {
  final String message;
  const TagWriteException(this.message);

  @override
  String toString() => message;
}
