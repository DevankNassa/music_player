import 'dart:io';
import 'dart:isolate';

import 'package:audiotags/audiotags.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:permission_handler/permission_handler.dart';

import '../models/song.dart';
import 'json_file.dart';
import 'tag_service.dart';

const audioExtensions = {'.mp3', '.flac', '.wav', '.m4a', '.aac', '.ogg', '.opus'};

bool isAudioFile(String filePath) =>
    audioExtensions.contains(p.extension(filePath).toLowerCase()) &&
    !p.basename(filePath).startsWith(TagService.tempPrefix);

/// The audio files anywhere under [dir]. A subfolder that can't be opened is
/// left out, instead of keeping the whole folder from loading.
Iterable<File> audioFilesIn(Directory dir) sync* {
  final List<FileSystemEntity> entries;
  try {
    entries = dir.listSync(followLinks: false);
  } on FileSystemException {
    return;
  }
  for (final entry in entries) {
    if (entry is Directory) {
      yield* audioFilesIn(entry);
    } else if (entry is File && isAudioFile(entry.path)) {
      yield entry;
    }
  }
}

class LibraryService {
  /// Individually SAF-picked files get their own access grant automatically,
  /// but recursively walking a folder path (scanFolder, folder watching)
  /// needs the broader audio/storage permission on Android. No-op on
  /// desktop, where permission_handler has no platform implementation.
  static Future<bool> ensureAudioPermission() async {
    if (!Platform.isAndroid) return true;
    if ((await Permission.audio.request()).isGranted) return true;
    return (await Permission.storage.request()).isGranted;
  }

  /// Picked mobile folders: MusicFolderAccess in ios/Runner/AppDelegate.swift
  /// and android/app/src/main/kotlin/.../MainActivity.kt.
  static const _folders = MethodChannel('insta_playlist/music_folders');

  static bool get _isMobile => Platform.isIOS || Platform.isAndroid;

  /// Opens the system file picker for audio files and returns a [Song] for
  /// each one picked, with metadata (title/artist/tags) read from the file.
  static Future<List<Song>> pickSongs() async {
    final files = await FilePicker.pickFiles(type: FileType.audio);

    final songs = <Song>[];
    for (final file in files) {
      final path = file.path;
      if (path == null) continue;
      songs.add(await loadSongFromPath(path));
    }
    return songs;
  }

  /// Opens the system folder picker and returns its path, or null if
  /// canceled or audio permission was denied.
  ///
  /// On mobile the folder (e.g. a Syncthing folder) is remembered natively
  /// so it stays readable and taggable in place across launches: a
  /// security-scoped bookmark on iOS, a persisted document-tree grant on
  /// Android.
  static Future<String?> pickFolder() async {
    if (!await ensureAudioPermission()) return null;
    if (_isMobile) return _folders.invokeMethod<String>('pickFolder');
    final folder = await FilePicker.getDirectoryPath();
    if (folder != null && _isDesktop) await _rememberDesktopFolder(folder);
    return folder;
  }

  /// Returns the folders picked in earlier sessions, so the library comes
  /// back on launch. On iOS this also regains access to them.
  static Future<List<String>> restoreFolders() async {
    if (_isMobile) {
      return await _folders.invokeListMethod<String>('restoreFolders') ?? [];
    }
    if (!_isDesktop) return [];
    return (await _readDesktopFolders()).where((f) => Directory(f).existsSync()).toList();
  }

  /// Stops remembering a folder picked with [pickFolder], so it's no longer
  /// restored on launch (and on mobile, gives up the access grant).
  static Future<void> forgetFolder(String folder) async {
    if (_isMobile) return _folders.invokeMethod('forgetFolder', {'path': folder});
    if (!_isDesktop) return;
    final folders = await _readDesktopFolders();
    if (folders.remove(folder)) await _desktopFolders.write(folders);
  }

  /// Android only: replaces the song file at [path] with the contents of
  /// [source]. Paths can't write to files another app (e.g. Syncthing)
  /// created, but the picked folder's grant can.
  static Future<void> writeBack(String path, String source) =>
      _folders.invokeMethod('writeBack', {'path': path, 'source': source});

  static bool get _isDesktop => Platform.isLinux || Platform.isWindows || Platform.isMacOS;

  /// Desktop has no bookmark mechanism to lean on; picked folder paths are
  /// just kept in a JSON list in the app support directory.
  static const _desktopFolders = JsonFile('music_folders.json');

  static Future<List<String>> _readDesktopFolders() async => switch (await _desktopFolders.read()) {
    final List<Object?> folders => [...folders.whereType<String>()],
    _ => [],
  };

  static Future<void> _rememberDesktopFolder(String folder) async {
    final folders = await _readDesktopFolders();
    if (!folders.contains(folder)) await _desktopFolders.write([...folders, folder]);
  }

  /// Paths of the audio files anywhere under [folderPath], without reading
  /// their metadata.
  static Future<List<String>> listAudioFiles(String folderPath) =>
      Isolate.run(() => [for (final file in audioFilesIn(Directory(folderPath))) file.path]);

  static Future<Song> loadSongFromPath(String filePath) async => (await readSong(filePath)).song;

  /// [loadSongFromPath], and whether the file's metadata could be read.
  static Future<({Song song, bool readable})> readSong(String filePath) async {
    // A file with unreadable metadata is still playable, so add it under
    // its file name rather than failing the whole add.
    Tag? tag;
    var readable = true;
    try {
      tag = await TagService.readRawTag(filePath);
    } catch (_) {
      readable = false;
    }
    final fileName = p.basenameWithoutExtension(filePath);
    final song = Song(
      filePath: filePath,
      title: (tag?.title?.trim().isNotEmpty ?? false) ? tag!.title! : fileName,
      artist: tag?.trackArtist,
      tags: TagService.extractTags(tag),
    );
    return (song: song, readable: readable);
  }
}
