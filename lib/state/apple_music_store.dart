import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../models/song.dart';
import '../services/apple_services.dart';
import '../services/json_file.dart';
import 'library_store.dart';

/// Apple Music in the library: whether it's connected, which songs to bring
/// in (library songs and chosen playlists), and the tags of those songs.
///
/// Apple Music songs can't be written to, so their tags are kept here in a
/// JSON file and copied to the user's private iCloud database, keyed by the
/// song's ISRC (or its Apple Music id when there's none) so they reach the
/// user's other devices and survive a reinstall.
class AppleMusicStore extends ChangeNotifier {
  static const _prefsFile = JsonFile('apple_music.json');
  static const _tagsFile = JsonFile('apple_music_tags.json');
  static const _songsFile = JsonFile('apple_music_songs.json');

  final LibraryStore library;

  AppleMusicAuth _auth = AppleMusicAuth.unsupported;
  bool _enabled = false;
  bool? _canPlayCatalog;
  CloudStatus _cloud = CloudStatus.unsupported;
  bool _loading = false;
  String? _cloudError;
  bool _cloudWarningDismissed = false;

  bool _includeLibrary = true;
  final Set<String> _playlistIds = {};
  List<AppleMusicPlaylist> _playlists = const [];

  List<AppleMusicTrack> _tracks = const [];
  final Map<String, ({Set<String> tags, DateTime modified})> _tags = {};

  AppleMusicStore(this.library) {
    library.appleMusicTagWriter = saveTags;
  }

  AppleMusicAuth get auth => _auth;

  /// Apple Music needs iOS 16 or later and an iPhone.
  bool get isSupported => _auth != AppleMusicAuth.unsupported;
  bool get isConnected => _enabled && _auth == AppleMusicAuth.authorized;
  bool get isDenied =>
      _auth == AppleMusicAuth.denied || _auth == AppleMusicAuth.restricted;

  /// False when connected without a subscription: only bought songs play.
  bool? get canPlayCatalog => _canPlayCatalog;
  CloudStatus get cloud => _cloud;
  bool get cloudOff => _cloud == CloudStatus.noAccount || _cloud == CloudStatus.restricted;
  String? get cloudError => _cloudError;

  /// The user chose "Keep them on this iPhone" when iCloud was off.
  bool get cloudWarningDismissed => _cloudWarningDismissed;
  bool get loading => _loading;
  bool get includeLibrary => _includeLibrary;
  Set<String> get playlistIds => Set.unmodifiable(_playlistIds);
  List<AppleMusicPlaylist> get playlists => _playlists;
  int get songCount => _tracks.length;

  static String tagKey(Song song) =>
      song.isrc != null && song.isrc!.isNotEmpty ? 'isrc:${song.isrc}' : 'id:${song.appleMusicId}';

  /// Loads what was saved last time, shows the cached songs straight away,
  /// then refreshes from Apple Music and iCloud in the background.
  Future<void> load() async {
    final prefs = await _prefsFile.read();
    if (prefs is Map) {
      _enabled = prefs['enabled'] == true;
      _includeLibrary = prefs['library'] != false;
      _cloudWarningDismissed = prefs['keepLocal'] == true;
      _playlistIds
        ..clear()
        ..addAll((prefs['playlists'] as List? ?? const []).whereType<String>());
    }
    final tags = await _tagsFile.read();
    if (tags is Map) {
      for (final MapEntry(:key, :value) in tags.entries) {
        if (key is! String || value is! Map) continue;
        _tags[key] = (
          tags: {...(value['tags'] as List? ?? const []).whereType<String>()},
          modified: DateTime.fromMillisecondsSinceEpoch((value['modified'] as num?)?.toInt() ?? 0),
        );
      }
    }
    final cached = await _songsFile.read();
    if (_enabled && cached is List) {
      _tracks = [
        for (final m in cached.whereType<Map<Object?, Object?>>())
          if (m['id'] is String) AppleMusicTrack.fromMap(m),
      ];
      _publish();
    }
    _auth = await AppleMusicService.authorization();
    notifyListeners();
    if (isConnected) unawaited(refresh());
  }

  /// Asks for access (iOS shows its prompt the first time) and brings the
  /// songs in. Returns the permission the user gave.
  Future<AppleMusicAuth> connect() async {
    _auth = await AppleMusicService.requestAuthorization();
    if (_auth == AppleMusicAuth.authorized) {
      _enabled = true;
      _savePrefs();
      await refresh();
    }
    notifyListeners();
    return _auth;
  }

  /// Takes the Apple Music songs out of the library. Their tags are kept,
  /// so they come back if Apple Music is connected again.
  void disconnect() {
    _enabled = false;
    _tracks = const [];
    _savePrefs();
    _songsFile.write(const []);
    library.setAppleMusicSongs(const []);
    notifyListeners();
  }

  void dismissCloudWarning() {
    _cloudWarningDismissed = true;
    _savePrefs();
    notifyListeners();
  }

  void setIncludeLibrary(bool value) {
    _includeLibrary = value;
    _savePrefs();
    unawaited(refresh());
  }

  void togglePlaylist(String id) {
    _playlistIds.contains(id) ? _playlistIds.remove(id) : _playlistIds.add(id);
    _savePrefs();
    unawaited(refresh());
  }

  /// Reloads permission, subscription, playlists and songs, then the tags
  /// from iCloud.
  Future<void> refresh() async {
    _auth = await AppleMusicService.authorization();
    if (!isConnected) return notifyListeners();
    _loading = true;
    notifyListeners();
    try {
      _canPlayCatalog = await AppleMusicService.canPlayCatalog();
      _playlists = await AppleMusicService.playlists();
      _playlistIds.removeWhere((id) => !_playlists.any((p) => p.id == id));
      final tracks = await AppleMusicService.songs(
        library: _includeLibrary,
        playlistIds: _playlistIds.toList(),
      );
      // Disconnected meanwhile: don't bring the songs back.
      if (!_enabled) return;
      _tracks = tracks;
      _songsFile.write([for (final t in _tracks) t.toJson()]);
      _publish();
    } on PlatformException {
      // Keep showing the songs from last time.
    } finally {
      _loading = false;
      notifyListeners();
    }
    await syncFromCloud();
  }

  /// Merges the tags in iCloud with the ones here: the newer change of
  /// each song wins, and newer ones here are uploaded.
  Future<void> syncFromCloud() async {
    if (!iCloudTagsEnabled) return;
    _cloud = await CloudTagsService.status();
    if (_cloud != CloudStatus.available) return notifyListeners();
    try {
      final remote = await CloudTagsService.fetchAll();
      // Whole milliseconds, as they're stored.
      final remoteTimes = <String, int>{};
      var changed = false;
      for (final r in remote) {
        final time = remoteTimes[r.key] = r.modified.millisecondsSinceEpoch;
        final local = _tags[r.key];
        if (local == null || time > local.modified.millisecondsSinceEpoch) {
          _tags[r.key] = (tags: r.tags, modified: r.modified);
          changed = true;
        }
      }
      if (changed) {
        _saveTags();
        _publish();
      }
      // New here, or changed here while iCloud couldn't be reached.
      await CloudTagsService.save([
        for (final MapEntry(:key, :value) in _tags.entries)
          if (value.modified.millisecondsSinceEpoch > (remoteTimes[key] ?? -1))
            CloudTagRecord(key, value.tags, value.modified),
      ]);
      _cloudError = null;
    } on PlatformException catch (e) {
      _cloudError = e.message;
    }
    notifyListeners();
  }

  /// Saves [song]'s tags here straight away and in iCloud when it can.
  Future<void> saveTags(Song song, Set<String> tags) async {
    final key = tagKey(song);
    final modified = DateTime.now();
    _tags[key] = (tags: tags, modified: modified);
    await _saveTags();
    if (_cloud == CloudStatus.available) unawaited(_upload(key));
  }

  /// Uploads changes one after the other, so an older one can't arrive last.
  /// What fails goes up with the next sync.
  Future<void> _upload(String key) {
    return _uploads = _uploads.then((_) async {
      final (:tags, :modified) = _tags[key]!;
      try {
        await CloudTagsService.save([CloudTagRecord(key, tags, modified)]);
        if (_cloudError == null) return;
        _cloudError = null;
      } on PlatformException catch (e) {
        _cloudError = e.message;
      }
      notifyListeners();
    });
  }

  Future<void> _uploads = Future.value();

  void _publish() {
    library.setAppleMusicSongs([
      for (final t in _tracks)
        Song.appleMusic(
          id: t.id,
          title: t.title,
          artist: t.artist,
          isrc: t.isrc,
          info: t.info,
          tags: {..._tagsFor(t)},
        ),
    ]);
  }

  Set<String> _tagsFor(AppleMusicTrack t) {
    final byIsrc = t.isrc == null ? null : _tags['isrc:${t.isrc}'];
    return byIsrc?.tags ?? _tags['id:${t.id}']?.tags ?? const {};
  }

  void _savePrefs() => _prefsFile.write({
    'enabled': _enabled,
    'library': _includeLibrary,
    'playlists': _playlistIds.toList(),
    'keepLocal': _cloudWarningDismissed,
  });

  Future<void> _saveTags() => _tagsFile.write({
    for (final MapEntry(:key, :value) in _tags.entries)
      key: {'tags': value.tags.toList(), 'modified': value.modified.millisecondsSinceEpoch},
  });
}
