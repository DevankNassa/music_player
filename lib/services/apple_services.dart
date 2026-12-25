import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../models/song.dart';

/// Dart ends of the Swift code in ios/Runner: Apple Music (MusicKit), tags
/// in iCloud (CloudKit), Apple Intelligence (Foundation Models and Music
/// Understanding) and Siri (App Intents). Off iOS, or when the Swift side
/// isn't there (tests), every call reports the feature as unavailable
/// instead of throwing.

Future<T?> _call<T>(MethodChannel channel, String method, [Object? args]) async {
  if (!Platform.isIOS && !debugPretendIOS) return null;
  try {
    return await channel.invokeMethod<T>(method, args);
  } on MissingPluginException {
    return null;
  }
}

/// Lets tests answer the channels below.
@visibleForTesting
bool debugPretendIOS = false;

// ---------------------------------------------------------------------------
// Apple Music

enum AppleMusicAuth { unsupported, notDetermined, denied, restricted, authorized }

class AppleMusicPlaylist {
  final String id;
  final String name;

  const AppleMusicPlaylist(this.id, this.name);
}

/// One Apple Music song as MusicKit describes it.
class AppleMusicTrack {
  final String id;
  final String title;
  final String? artist;
  final String? isrc;
  final SongInfo info;

  const AppleMusicTrack({
    required this.id,
    required this.title,
    this.artist,
    this.isrc,
    this.info = SongInfo.none,
  });

  factory AppleMusicTrack.fromMap(Map<Object?, Object?> m) => AppleMusicTrack(
    id: m['id'] as String,
    title: (m['title'] as String?) ?? 'Unknown song',
    artist: m['artist'] as String?,
    isrc: m['isrc'] as String?,
    info: SongInfo.fromMap(m),
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'title': title,
    'artist': artist,
    'isrc': isrc,
    ...info.toJson(),
  };
}

/// What the Apple Music player is doing, pushed from Swift while it plays.
class AppleMusicPlayback {
  /// Index of the playing song in the ids last given to [AppleMusicService.play].
  final int index;
  final bool playing;
  final Duration position;
  final Duration duration;

  /// The last song in the queue finished.
  final bool ended;

  const AppleMusicPlayback({
    required this.index,
    required this.playing,
    required this.position,
    required this.duration,
    required this.ended,
  });

  factory AppleMusicPlayback.fromMap(Map<Object?, Object?> m) => AppleMusicPlayback(
    index: (m['index'] as int?) ?? 0,
    playing: (m['playing'] as bool?) ?? false,
    position: Duration(milliseconds: ((m['position'] as num?) ?? 0).round()),
    duration: Duration(milliseconds: ((m['duration'] as num?) ?? 0).round()),
    ended: (m['ended'] as bool?) ?? false,
  );
}

class AppleMusicService {
  static const _channel = MethodChannel('insta_playlist/apple_music');
  static const _events = EventChannel('insta_playlist/apple_music/events');

  static AppleMusicAuth _auth(String? s) => switch (s) {
    'notDetermined' => AppleMusicAuth.notDetermined,
    'denied' => AppleMusicAuth.denied,
    'restricted' => AppleMusicAuth.restricted,
    'authorized' => AppleMusicAuth.authorized,
    _ => AppleMusicAuth.unsupported,
  };

  /// Current permission, without asking.
  static Future<AppleMusicAuth> authorization() async =>
      _auth(await _call<String>(_channel, 'authorization'));

  /// Shows the iOS permission prompt the first time; afterwards returns the
  /// user's earlier answer.
  static Future<AppleMusicAuth> requestAuthorization() async =>
      _auth(await _call<String>(_channel, 'requestAuthorization'));

  /// Whether the user has a subscription that plays the Apple Music
  /// catalogue (songs bought in iTunes play without one).
  static Future<bool> canPlayCatalog() async =>
      await _call<bool>(_channel, 'canPlayCatalog') ?? false;

  static Future<List<AppleMusicPlaylist>> playlists() async {
    final list = await _call<List<Object?>>(_channel, 'playlists') ?? const [];
    return [
      for (final m in list.cast<Map<Object?, Object?>>())
        AppleMusicPlaylist(m['id'] as String, (m['name'] as String?) ?? 'Playlist'),
    ];
  }

  /// The songs in the user's library (when [library]) and in the given
  /// playlists, without duplicates.
  static Future<List<AppleMusicTrack>> songs({
    required bool library,
    required List<String> playlistIds,
  }) async {
    final list =
        await _call<List<Object?>>(_channel, 'songs', {
          'library': library,
          'playlists': playlistIds,
        }) ??
        const [];
    return [for (final m in list.cast<Map<Object?, Object?>>()) AppleMusicTrack.fromMap(m)];
  }

  static Future<void> play(List<String> ids, {int startIndex = 0}) =>
      _call<void>(_channel, 'play', {'ids': ids, 'index': startIndex});
  static Future<void> pause() => _call<void>(_channel, 'pause');
  static Future<void> resume() => _call<void>(_channel, 'resume');
  static Future<void> stop() => _call<void>(_channel, 'stop');
  static Future<void> next() => _call<void>(_channel, 'next');
  static Future<void> previous() => _call<void>(_channel, 'previous');
  static Future<void> seek(Duration position) =>
      _call<void>(_channel, 'seek', {'ms': position.inMilliseconds});

  static Future<void> openSettings() => _call<void>(_channel, 'openSettings');
  static Future<void> openSubscribe() => _call<void>(_channel, 'openSubscribe');

  static Stream<AppleMusicPlayback> get events {
    if (!Platform.isIOS) return const Stream.empty();
    return _events
        .receiveBroadcastStream()
        .map((e) => AppleMusicPlayback.fromMap(e as Map<Object?, Object?>))
        .handleError((Object _) {});
  }
}

// ---------------------------------------------------------------------------
// Tags in iCloud

/// Needs the CloudKit schema in Production; see "iCloud tag sync" in
/// RELEASE.md. While off, nothing calls CloudKit, tags on Apple Music songs
/// stay on the phone, and the texts say so.
const bool iCloudTagsEnabled = true;

enum CloudStatus { unsupported, available, noAccount, restricted, unknown }

class CloudTagRecord {
  /// `isrc:<code>` or `id:<Apple Music id>`; see AppleMusicStore.tagKey.
  final String key;
  final Set<String> tags;
  final DateTime modified;

  const CloudTagRecord(this.key, this.tags, this.modified);
}

class CloudTagsService {
  static const _channel = MethodChannel('insta_playlist/cloud_tags');

  static Future<CloudStatus> status() async => switch (await _call<String>(_channel, 'status')) {
    'available' => CloudStatus.available,
    'noAccount' => CloudStatus.noAccount,
    'restricted' => CloudStatus.restricted,
    null => CloudStatus.unsupported,
    _ => CloudStatus.unknown,
  };

  /// Every record in the user's private database. Throws a
  /// [PlatformException] if iCloud can't be reached.
  static Future<List<CloudTagRecord>> fetchAll() async {
    final list = await _call<List<Object?>>(_channel, 'fetchAll') ?? const [];
    return [
      for (final m in list.cast<Map<Object?, Object?>>())
        CloudTagRecord(m['key'] as String, {
          ...(m['tags'] as List? ?? const []).cast<String>(),
        }, DateTime.fromMillisecondsSinceEpoch((m['modified'] as num?)?.toInt() ?? 0)),
    ];
  }

  /// CloudKit takes at most 400 records at once.
  static const _atOnce = 200;

  /// Saves [records] over what iCloud has. Throws a [PlatformException] if
  /// it couldn't.
  static Future<void> save(List<CloudTagRecord> records) async {
    for (var i = 0; i < records.length; i += _atOnce) {
      await _call<void>(_channel, 'save', {
        'records': [
          for (final r in records.skip(i).take(_atOnce))
            {
              'key': r.key,
              'tags': r.tags.toList(),
              'modified': r.modified.millisecondsSinceEpoch,
            },
        ],
      });
    }
  }

  static Future<void> openSettings() => _call<void>(_channel, 'openSettings');
}

// ---------------------------------------------------------------------------
// Apple Intelligence

enum AskAvailability { available, notEnabled, notEligible, notReady, unsupported }

/// The faders "Ask for a mix" chose, each from the user's own tags.
class MixAnswer {
  final List<String> only;
  final List<String> any;
  final List<String> never;

  const MixAnswer({this.only = const [], this.any = const [], this.never = const []});

  bool get isEmpty => only.isEmpty && any.isEmpty && never.isEmpty;
}

/// What Music Understanding heard in a song.
class SongFeatures {
  final double? bpm;

  /// Pace, 0 (calm) to 1 (high energy).
  final double? energy;

  /// Share of the song with singing, 0 to 1.
  final double? vocals;

  /// Integrated loudness in LUFS (around -8 is loud, -20 quiet).
  final double? loudness;

  const SongFeatures({this.bpm, this.energy, this.vocals, this.loudness});

  factory SongFeatures.fromMap(Map<Object?, Object?> m) => SongFeatures(
    bpm: (m['bpm'] as num?)?.toDouble(),
    energy: (m['energy'] as num?)?.toDouble(),
    vocals: (m['vocals'] as num?)?.toDouble(),
    loudness: (m['loudness'] as num?)?.toDouble(),
  );

  Map<String, Object?> toJson() => {
    'bpm': bpm,
    'energy': energy,
    'vocals': vocals,
    'loudness': loudness,
  };
}

/// Which song Shazam says a file is, with what it and the Apple Music
/// catalogue know about it.
class SongMatch {
  /// False when Shazam didn't recognise the song.
  final bool matched;
  final String? title;
  final String? artist;
  final String? isrc;
  final String? appleMusicId;

  /// Genres, explicit rating, and (when Apple Music is connected) album,
  /// year and whether it has lyrics.
  final SongInfo info;

  const SongMatch({
    required this.matched,
    this.title,
    this.artist,
    this.isrc,
    this.appleMusicId,
    this.info = SongInfo.none,
  });

  static const noMatch = SongMatch(matched: false);

  factory SongMatch.fromMap(Map<Object?, Object?> m) => SongMatch(
    matched: m['matched'] == true,
    title: m['title'] as String?,
    artist: m['artist'] as String?,
    isrc: m['isrc'] as String?,
    appleMusicId: m['appleMusicId'] as String?,
    info: SongInfo.fromMap(m),
  );

  Map<String, Object?> toJson() => {
    'matched': matched,
    'title': title,
    'artist': artist,
    'isrc': isrc,
    'appleMusicId': appleMusicId,
    ...info.toJson(),
  };
}

class IntelligenceService {
  static const _channel = MethodChannel('insta_playlist/intelligence');

  /// Whether the on-device model behind "Ask for a mix" can run.
  static Future<AskAvailability> askAvailability() async =>
      switch (await _call<String>(_channel, 'askAvailability')) {
        'available' => AskAvailability.available,
        'notEnabled' => AskAvailability.notEnabled,
        'notEligible' => AskAvailability.notEligible,
        'notReady' => AskAvailability.notReady,
        _ => AskAvailability.unsupported,
      };

  /// Turns [request] into faders using only [tags]. Null if the model
  /// couldn't run; an empty answer if it found nothing that fits.
  static Future<MixAnswer?> askForMix(String request, List<String> tags) async {
    if (tags.isEmpty) return const MixAnswer();
    final m = await _call<Map<Object?, Object?>>(_channel, 'askForMix', {
      'request': request,
      'tags': tags,
    });
    if (m == null) return null;
    List<String> pick(String key) =>
        (m[key] as List? ?? const []).cast<String>().where(tags.contains).toSet().toList();
    return MixAnswer(only: pick('only'), any: pick('any'), never: pick('never'));
  }

  /// Whether Music Understanding (iOS 27) is in this build and this iPhone.
  static Future<bool> canAnalyze() async => await _call<bool>(_channel, 'canAnalyze') ?? false;

  /// Analyses the audio file at [path] on the device. Null if it couldn't.
  static Future<SongFeatures?> analyze(String path) async {
    final m = await _call<Map<Object?, Object?>>(_channel, 'analyze', {'path': path});
    return m == null ? null : SongFeatures.fromMap(m);
  }

  /// Whether ShazamKit (iOS 17) is in this build and this iPhone.
  static Future<bool> canIdentify() async => await _call<bool>(_channel, 'canIdentify') ?? false;

  /// Asks Shazam which song the file at [path] is, from a 12-second
  /// fingerprint. Null if Shazam isn't available; throws a
  /// [PlatformException] when it can't be reached.
  static Future<SongMatch?> identify(String path) async {
    final m = await _call<Map<Object?, Object?>>(_channel, 'identify', {'path': path});
    return m == null ? null : SongMatch.fromMap(m);
  }

  /// Asks the on-device model which of [tags] fit a song. Empty when Apple
  /// Intelligence isn't available.
  static Future<List<String>> pickTags({
    required String title,
    String? artist,
    SongFeatures? features,
    SongInfo info = SongInfo.none,
    required List<String> tags,
  }) async {
    if (tags.isEmpty) return const [];
    final list = await _call<List<Object?>>(_channel, 'pickTags', {
      'title': title,
      'artist': artist,
      'features': features?.toJson(),
      'album': info.album,
      'genres': info.genres,
      'year': info.year,
      'tags': tags,
    });
    return (list ?? const []).cast<String>().where(tags.contains).toList();
  }
}

// ---------------------------------------------------------------------------
// Siri and Shortcuts

/// What Siri asked for, handled by SiriController.
abstract class SiriHandler {
  /// Returns what Siri says back.
  Future<String> playMix({String? mixId, List<String> only, List<String> any, List<String> never});
  Future<String> shuffleLibrary();
  Future<String> tagPlayingSong(String tag);
}

class SiriService {
  static const _channel = MethodChannel('insta_playlist/siri');

  /// Starts taking requests from the App Intents in ios/Runner. Requests
  /// made before the app was running are waiting there and arrive now.
  static Future<void> listen(SiriHandler handler) async {
    if (!Platform.isIOS) return;
    _channel.setMethodCallHandler((call) async {
      final a = (call.arguments as Map<Object?, Object?>?) ?? const {};
      List<String> list(String key) => (a[key] as List? ?? const []).cast<String>();
      return switch (call.method) {
        'playMix' => handler.playMix(
          mixId: a['mixId'] as String?,
          only: list('only'),
          any: list('any'),
          never: list('never'),
        ),
        'shuffle' => handler.shuffleLibrary(),
        'tag' => handler.tagPlayingSong(a['tag'] as String),
        _ => throw MissingPluginException(call.method),
      };
    });
    await _call<void>(_channel, 'ready');
  }

  /// Tells Siri which tags and saved mixes exist, for the names it
  /// understands and the suggestions in the Shortcuts app.
  static Future<void> updateVocabulary({
    required List<String> tags,
    required List<({String id, String name})> mixes,
  }) => _call<void>(_channel, 'update', {
    'tags': tags,
    'mixes': [
      for (final m in mixes) {'id': m.id, 'name': m.name},
    ],
  });
}
