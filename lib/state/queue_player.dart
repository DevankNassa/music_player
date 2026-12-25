import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart';

import '../models/song.dart';
import '../services/apple_services.dart';

export 'package:just_audio/just_audio.dart' show LoopMode;

/// Where the playing queue came from. Only a Mix queue follows the faders.
enum QueueSource { library, mix }

/// Plays through a list of songs in order. Shared across screens so
/// playback survives switching tabs, and so the Library, Quick Tag Mode and
/// the Mix tab all reuse the same sequencing.
///
/// A queue of files is handed to just_audio as one playlist, so the native
/// player moves on to the next song by itself, even with the screen locked,
/// instead of waiting for the app to react to the end of each song.
///
/// A queue with Apple Music songs in it ("mixed") is played in runs: each
/// run of files goes to just_audio and each run of Apple Music songs to
/// MusicKit's player (AppleMusicService), and when a run ends the next one
/// starts. Within a run the native player still advances by itself.
///
/// A long queue of files ("long") is handed over a stretch at a time, topped
/// up as it plays: the native players prepare every song they're given, so
/// thousands at once made each tap and skip slow.
class QueuePlayer extends ChangeNotifier {
  final AudioPlayer _player = AudioPlayer(maxSkipsOnError: 3);
  QueueSource? _source;

  /// The queue was shuffled before it was handed over (a saved mix), so it
  /// keeps its order when the Mix changes.
  bool _shuffled = false;
  final _random = math.Random();

  /// Fires with a song that couldn't be played and was skipped.
  Stream<Song> get skipped => _skipped.stream;
  final _skipped = StreamController<Song>.broadcast();

  /// Playlist edits are applied one at a time, in order.
  Future<void> _edits = Future.value();

  // Mixed queues only.
  bool _mixed = false;
  List<Song> _items = const [];

  /// The run handed to the active backend, and the playing song's place in it.
  List<Song> _run = const [];
  int _runIndex = 0;
  bool _runIsAppleMusic = false;
  AppleMusicPlayback? _am;

  /// The song the queue expects to be playing; a backend moving to any
  /// other song (an old entry after the Mix changed) is corrected.
  String? _expected;
  bool _runEnded = false;
  StreamSubscription<AppleMusicPlayback>? _amEvents;

  // Long queues only.
  /// Queues of files with more songs than this are long.
  static const _longOver = 500;

  /// How many songs before and after the playing one the player is given,
  /// and how few may be left ahead of it before it gets more.
  static const _behind = 20;
  static const _ahead = 100;
  static const _topUpBelow = 50;

  /// While true, [_items] holds the queue in list order, [_order] the places
  /// in it in play order, and the player plays its stretch straight through:
  /// shuffle and repeating the queue are done here.
  bool _long = false;
  List<int> _order = const [];
  bool _longShuffle = false;
  LoopMode _longLoop = LoopMode.off;

  /// The player's song [_anchorIndex] is at [_anchorPlace] in play order.
  /// Its songs before [_validFrom] are left over from before a change.
  int _anchorIndex = 0;
  int _anchorPlace = 0;
  int _validFrom = 0;

  /// The playing position, on its own channel. Position ticks arrive
  /// several times a second, so they don't go through [notifyListeners]:
  /// only the seek bar, progress rings and time labels listen to this, and
  /// the rest of the screen stays put while a song plays. Apple Music runs
  /// feed it from their own events.
  final ValueNotifier<Duration> _position = ValueNotifier(Duration.zero);
  final ValueNotifier<double> _progress = ValueNotifier(0);

  QueuePlayer() {
    _player.playerStateStream.listen((state) {
      if (_mixed && !_runIsAppleMusic && state.processingState == ProcessingState.completed) {
        _onRunEnded();
      }
      notifyListeners();
    }, onError: (_) {});
    _player.currentIndexStream.listen((index) {
      if (_mixed && !_runIsAppleMusic && index != null) _onRunMoved(index);
      if (!_onAppleMusic) _setPosition(_player.position);
      if (_isLong && _songsAhead < _topUpBelow) unawaited(_edit(_topUp));
      notifyListeners();
    });
    _player.sequenceStream.listen((_) => notifyListeners());
    _player.durationStream.listen((_) {
      _progress.value = progress;
      notifyListeners();
    });
    _player.shuffleModeEnabledStream.listen((_) => notifyListeners());
    _player.loopModeStream.listen((_) => notifyListeners());
    _player.positionStream.listen((position) {
      if (!_onAppleMusic) _setPosition(position);
    });
  }

  void _setPosition(Duration position) {
    _position.value = position;
    _progress.value = progressAt(position);
  }

  /// Listen to this for the position; see [_position].
  ValueListenable<Duration> get positionListenable => _position;

  /// [progress], as a listenable for the progress rings.
  ValueListenable<double> get progressListenable => _progress;

  List<IndexedAudioSource> get _sequence => _player.sequence;

  Song? get currentSong {
    if (_mixed) return _run.isEmpty ? null : _run[_runIndex.clamp(0, _run.length - 1)];
    final index = _player.currentIndex;
    if (index == null || index >= _sequence.length) return null;
    return _sequence[index].tag as Song?;
  }

  /// The songs queued, in play order.
  List<Song> get queue => _mixed || _long ? _items : [for (final s in _sequence) s.tag as Song];

  QueueSource? get source => _source;

  bool get _onAppleMusic => _mixed && _runIsAppleMusic;

  /// Where the playing song is in [queue]; -1 if the Mix dropped it.
  int get _mixedIndex {
    final current = currentSong;
    return current == null ? -1 : _items.indexWhere((s) => s.filePath == current.filePath);
  }

  bool get isPlaying {
    if (_onAppleMusic) return (_am?.playing ?? false) && !_runEnded;
    if (_mixed && _runEnded) return false;
    return _player.playing && _player.processingState != ProcessingState.completed;
  }

  bool get hasNext {
    if (_isLong) return _longLoop != LoopMode.off || _place + 1 < _items.length;
    return _mixed ? _mixedIndex + 1 < _items.length : _player.hasNext;
  }

  bool get hasPrevious {
    if (_isLong) return _longLoop != LoopMode.off || _place > 0;
    return _mixed ? _mixedIndex > 0 : _player.hasPrevious;
  }

  Duration get position => _onAppleMusic ? (_am?.position ?? Duration.zero) : _player.position;
  Duration get duration =>
      _onAppleMusic ? (_am?.duration ?? Duration.zero) : _player.duration ?? Duration.zero;
  int get queueIndex {
    if (_isLong) return _order[_place];
    return _mixed ? _mixedIndex.clamp(0, _items.length) : _player.currentIndex ?? 0;
  }

  int get queueLength => _mixed || _long ? _items.length : _sequence.length;

  /// The playing song's place in play order (0-based): with shuffle on,
  /// that's its place in the shuffled order, not in the list.
  int get playOrderIndex {
    if (_mixed) return queueIndex;
    if (_long) return _place;
    final index = _player.currentIndex;
    if (index == null) return 0;
    final order = _player.effectiveIndices;
    final at = order.indexOf(index);
    return at == -1 ? index : at;
  }

  /// Shuffle and repeat work on queues of files. A queue with Apple Music
  /// songs in it plays its runs in list order, so they're off there.
  bool get canShuffleAndRepeat => !_mixed;
  bool get shuffle => !_mixed && (_long ? _longShuffle : _player.shuffleModeEnabled);
  LoopMode get loopMode => _mixed ? LoopMode.off : (_long ? _longLoop : _player.loopMode);

  /// How far through the current song, 0..1 (0 until the duration is known).
  double get progress => progressAt(position);

  /// [progress] for a position read from [positionListenable].
  double progressAt(Duration position) {
    final d = duration;
    if (d <= Duration.zero) return 0;
    return (position.inMilliseconds / d.inMilliseconds).clamp(0.0, 1.0);
  }

  Future<void> setShuffle(bool on) async {
    if (_mixed) return;
    if (_long) {
      return _edit(() async {
        final playing = queueIndex;
        _longShuffle = on;
        await _reorderAround(playing);
        notifyListeners();
      });
    }
    if (on) await _player.shuffle();
    await _player.setShuffleModeEnabled(on);
  }

  /// Off → repeat the queue → repeat this song → off.
  Future<void> cycleLoopMode() async {
    if (_mixed) return;
    final mode = switch (loopMode) {
      LoopMode.off => LoopMode.all,
      LoopMode.all => LoopMode.one,
      LoopMode.one => LoopMode.off,
    };
    if (!_long) return _player.setLoopMode(mode);
    await _edit(() async {
      _longLoop = mode;
      await _player.setLoopMode(mode == LoopMode.one ? mode : LoopMode.off);
      // The songs after the last one come or go.
      await _refill(_place);
      notifyListeners();
    });
  }

  /// Turns shuffle and repeat off as a queue becomes mixed (see
  /// [canShuffleAndRepeat]); left on, just_audio would reorder or loop a run.
  Future<void> _endModes() async {
    if (_player.shuffleModeEnabled) await _player.setShuffleModeEnabled(false);
    if (_player.loopMode != LoopMode.off) await _player.setLoopMode(LoopMode.off);
  }

  Future<void> seek(Duration position) {
    // Show the new spot straight away rather than on the next tick.
    _setPosition(position);
    return _onAppleMusic ? AppleMusicService.seek(position) : _player.seek(position);
  }

  Future<void> setQueue(
    List<Song> queue, {
    int startIndex = 0,
    QueueSource source = QueueSource.library,
    bool shuffled = false,
  }) async {
    if (queue.isEmpty) return;
    _source = source;
    _shuffled = shuffled;
    final (wasShuffle, wasLoop) = (shuffle, loopMode);
    if (queue.any((s) => s.isAppleMusic)) {
      _mixed = true;
      _long = false;
      _items = List.unmodifiable(queue);
      await _endModes();
      await _edit(() => _playFrom(startIndex.clamp(0, queue.length - 1)));
      return;
    }
    if (_mixed) {
      _mixed = false;
      _items = const [];
      _run = const [];
      if (_runIsAppleMusic) unawaited(AppleMusicService.stop());
    }
    final start = startIndex.clamp(0, queue.length - 1);
    await _edit(() async {
      if (queue.length > _longOver) {
        await _becomeLong(queue, wasShuffle, wasLoop);
        return _loadAt(_orderFrom(start));
      }
      if (_long) {
        _long = false;
        _items = const [];
        await _player.setShuffleModeEnabled(wasShuffle);
        await _player.setLoopMode(wasLoop);
      }
      await _player.setAudioSources([
        for (final song in queue) _sourceFor(song),
      ], initialIndex: start);
    });
    _start();
  }

  /// Follows the Mix tab's results while a Mix queue plays. If the playing
  /// song is still in [matches], the queue becomes [matches] around it; if
  /// not, it finishes and [matches] plays from the top. Either way the
  /// playing song isn't interrupted.
  ///
  /// A shuffled queue isn't put back in list order: the songs that still
  /// match stay where they are and new ones land somewhere after the playing
  /// song.
  Future<void> updateMixQueue(List<Song> results) => _edit(() async {
    final current = currentSong;
    if (_source != QueueSource.mix || current == null) return;
    final matches = _shuffled ? _inQueueOrder(results, current) : results;
    if (_mixed || matches.any((s) => s.isAppleMusic)) return _updateMixedQueue(current, matches);
    final index = _player.currentIndex;
    if (index == null) return;

    final at = matches.indexWhere((s) => s.filePath == current.filePath);
    final before = at == -1 ? <Song>[] : matches.sublist(0, at);
    final after = at == -1 ? matches : matches.sublist(at + 1);

    final queued = [for (final s in queue) s.filePath];
    final wanted = [...before, current, ...after].map((s) => s.filePath).toList();
    if (listEquals(queued, wanted)) return;

    if (_long || wanted.length > _longOver) {
      await _becomeLong([...before, current, ...after], shuffle, loopMode);
      await _reorderAround(before.length);
      return notifyListeners();
    }

    // Clear everything around the playing song, then rebuild both sides.
    if (index + 1 < _sequence.length) {
      await _player.removeAudioSourceRange(index + 1, _sequence.length);
    }
    if (index > 0) await _player.removeAudioSourceRange(0, index);
    if (before.isNotEmpty) await _player.insertAudioSources(0, before.map(_sourceFor).toList());
    if (after.isNotEmpty) await _player.addAudioSources(after.map(_sourceFor).toList());
  });

  List<Song> _inQueueOrder(List<Song> matches, Song current) {
    final added = {for (final s in matches) s.filePath: s};
    final songs = [
      for (final s in queue)
        // The playing song stays even if it no longer matches.
        if (added.remove(s.filePath) != null || s.filePath == current.filePath) s,
    ];
    final after = songs.indexWhere((s) => s.filePath == current.filePath) + 1;
    for (final song in added.values.toList()..shuffle(_random)) {
      songs.insert(after + _random.nextInt(songs.length - after + 1), song);
    }
    return songs;
  }

  Future<void> togglePlayPause() async {
    if (currentSong == null) return;
    isPlaying ? await pause() : await play();
  }

  Future<void> play() async {
    if (currentSong == null || isPlaying) return;
    if (_mixed) {
      // After the last song, start it again.
      if (_runEnded) return _edit(() => _playFrom(_mixedIndex.clamp(0, _items.length - 1)));
      if (_runIsAppleMusic) return AppleMusicService.resume();
    }
    // At the end of the queue, play the last song again from the start.
    if (_player.processingState == ProcessingState.completed) {
      await _player.seek(Duration.zero, index: _player.currentIndex);
    }
    _start();
  }

  Future<void> pause() => _onAppleMusic ? AppleMusicService.pause() : _player.pause();

  Future<void> next() async {
    if (!hasNext) return;
    if (_mixed) return _edit(() => _jumpTo(_mixedIndex + 1));
    if (_long) return _step(1);
    if (loopMode == LoopMode.one) return _skipInOrder(1);
    await _player.seekToNext();
  }

  Future<void> previous() async {
    if (!hasPrevious) return;
    if (_mixed) return _edit(() => _jumpTo(_mixedIndex - 1));
    if (_long) return _step(-1);
    if (loopMode == LoopMode.one) return _skipInOrder(-1);
    await _player.seekToPrevious();
  }

  /// While one song repeats, the player's own skips stay on it.
  Future<void> _skipInOrder(int by) async {
    final order = _player.effectiveIndices;
    final place = order.indexOf(_player.currentIndex ?? 0);
    if (place == -1) return;
    await _player.seek(Duration.zero, index: order[(place + by) % order.length]);
  }

  // --- Long queues ---------------------------------------------------------

  bool get _isLong => _long && !_mixed;

  /// The playing song's place in play order.
  int get _place {
    final index = _player.currentIndex ?? _anchorIndex;
    return (_anchorPlace + index - _anchorIndex) % _items.length;
  }

  int get _songsAhead => _sequence.length - 1 - (_player.currentIndex ?? 0);

  /// Takes over shuffle and repeat from the player.
  Future<void> _becomeLong(List<Song> songs, bool shuffle, LoopMode loop) async {
    if (_player.shuffleModeEnabled) await _player.setShuffleModeEnabled(false);
    if (_player.loopMode == LoopMode.all) await _player.setLoopMode(LoopMode.off);
    _long = true;
    _longShuffle = shuffle;
    _longLoop = loop;
    _items = List.unmodifiable(songs);
    _order = List.generate(songs.length, (i) => i);
  }

  /// Sets the play order with [item] playing: first when shuffled, or at its
  /// own place. Returns that place.
  int _orderFrom(int item) {
    _order = List.generate(_items.length, (i) => i);
    if (!_longShuffle) return item;
    _order
      ..removeAt(item)
      ..shuffle()
      ..insert(0, item);
    return 0;
  }

  Song _songAt(int place) => _items[_order[place % _items.length]];

  /// Hands the player the stretch around [place] and starts there.
  Future<void> _loadAt(int place) async {
    final from = math.max(0, place - _behind);
    _anchorIndex = place - from;
    _anchorPlace = place;
    _validFrom = 0;
    await _player.setAudioSources([
      for (var i = from; i <= _lastPlace(place); i++) _sourceFor(_songAt(i)),
    ], initialIndex: _anchorIndex);
  }

  /// The last place to queue with [place] playing. Repeating the queue
  /// carries on from the top past its end.
  int _lastPlace(int place) => _longLoop == LoopMode.all
      ? place + _ahead
      : math.min(place + _ahead, _items.length - 1);

  Future<void> _reorderAround(int item) => _refill(_orderFrom(item));

  /// Keeps the playing song, now at [place], and replaces what follows it.
  Future<void> _refill(int place) async {
    final index = _player.currentIndex ?? 0;
    _anchorIndex = _validFrom = index;
    _anchorPlace = place;
    if (index + 1 < _sequence.length) {
      await _player.removeAudioSourceRange(index + 1, _sequence.length);
    }
    await _topUp();
  }

  Future<void> _topUp() async {
    if (!_isLong || _songsAhead >= _topUpBelow) return;
    final place = _place;
    final more = [
      for (var i = place + _songsAhead + 1; i <= _lastPlace(place); i++) _sourceFor(_songAt(i)),
    ];
    if (more.isNotEmpty) await _player.addAudioSources(more);
  }

  /// Skips to the next or previous song.
  Future<void> _step(int by) async {
    final index = (_player.currentIndex ?? 0) + by;
    if (index >= _validFrom && index < _sequence.length) {
      return _player.seek(Duration.zero, index: index);
    }
    // Further back than the player was given.
    await _edit(() => _loadAt((_place + by) % _items.length));
  }

  // --- Mixed queues --------------------------------------------------------

  /// Plays [_items] from [index]: the run of same-source songs starting
  /// there goes to its backend.
  Future<void> _playFrom(int index) async {
    var end = index;
    final appleMusic = _items[index].isAppleMusic;
    while (end < _items.length && _items[end].isAppleMusic == appleMusic) {
      end++;
    }
    final run = _items.sublist(index, end);
    final wasAppleMusic = _runIsAppleMusic && _run.isNotEmpty;
    _run = run;
    _runIndex = 0;
    _runIsAppleMusic = appleMusic;
    _runEnded = false;
    _expected = run.first.filePath;
    if (appleMusic) {
      _am = null;
      _setPosition(Duration.zero);
      await _player.pause();
      _amEvents ??= AppleMusicService.events.listen(_onAppleMusicEvent);
      try {
        await AppleMusicService.play([for (final s in run) s.appleMusicId!]);
      } on PlatformException {
        // Offline, or no subscription. Carry on with the next files rather
        // than stopping without a word.
        _skipped.add(run.first);
        if (end < _items.length) return _playFrom(end);
        _runEnded = true;
      }
    } else {
      if (wasAppleMusic) await AppleMusicService.stop();
      await _player.setAudioSources([for (final s in run) _sourceFor(s)]);
      _start();
    }
    notifyListeners();
  }

  /// Moves to [_items][index]: within the playing run if it's the next or
  /// previous song there, otherwise by starting its run.
  Future<void> _jumpTo(int index) async {
    if (index < 0 || index >= _items.length) return;
    final target = _items[index];
    final inRun = _run.indexWhere((s) => s.filePath == target.filePath);
    if (!_runEnded && (inRun == _runIndex + 1 || inRun == _runIndex - 1)) {
      _expected = target.filePath;
      final forward = inRun > _runIndex;
      if (_runIsAppleMusic) {
        await (forward ? AppleMusicService.next() : AppleMusicService.previous());
      } else {
        await (forward ? _player.seekToNext() : _player.seekToPrevious());
      }
      return;
    }
    await _playFrom(index);
  }

  void _onAppleMusicEvent(AppleMusicPlayback event) {
    if (!_onAppleMusic) return;
    _am = event;
    _setPosition(event.position);
    if (event.index != _runIndex) _onRunMoved(event.index);
    if (event.ended) _onRunEnded();
    notifyListeners();
  }

  /// The backend moved to [runIndex] in its run. If that isn't the song the
  /// queue has next (the Mix changed since the run started), play the right
  /// one instead.
  void _onRunMoved(int runIndex) {
    if (runIndex < 0 || runIndex >= _run.length) return;
    final song = _run[runIndex];
    final before = currentSong;
    _runIndex = runIndex;
    if (song.filePath == _expected || before == null) {
      _expected = song.filePath;
      return;
    }
    final from = _items.indexWhere((s) => s.filePath == before.filePath);
    final next = from + 1;
    if (next < _items.length && _items[next].filePath == song.filePath) {
      _expected = song.filePath;
      return;
    }
    if (next < _items.length) {
      _runIndex = _run.indexOf(before).clamp(0, _run.length - 1);
      unawaited(_edit(() => _playFrom(next)));
    } else {
      _runIndex = _run.indexOf(before).clamp(0, _run.length - 1);
      _runEnded = true;
      unawaited(pause());
    }
  }

  /// The playing run finished: start the next run, if there is one.
  void _onRunEnded() {
    if (_runEnded) return;
    final next = _mixedIndex + 1;
    if (next > 0 && next < _items.length) {
      unawaited(_edit(() => _playFrom(next)));
    } else if (next == 0 && _items.isNotEmpty) {
      // The playing song had dropped out of the Mix: the results play
      // from the top.
      unawaited(_edit(() => _playFrom(0)));
    } else {
      _runEnded = true;
      notifyListeners();
    }
  }

  /// Like the file-only version: the queue becomes [matches] around the
  /// playing song, or the song then [matches] if it dropped out.
  Future<void> _updateMixedQueue(Song current, List<Song> matches) async {
    final at = matches.indexWhere((s) => s.filePath == current.filePath);
    final items = at == -1 ? [current, ...matches] : matches;
    if (!_mixed) {
      // A file queue that now needs Apple Music songs: keep the playing
      // file going alone, and carry on through the new queue after it.
      final index = _player.currentIndex ?? 0;
      if (index + 1 < _sequence.length) {
        await _player.removeAudioSourceRange(index + 1, _sequence.length);
      }
      if (index > 0) await _player.removeAudioSourceRange(0, index);
      await _endModes();
      _mixed = true;
      _long = false;
      _run = [current];
      _runIndex = 0;
      _runIsAppleMusic = false;
      _runEnded = false;
      _expected = current.filePath;
    }
    _items = List.unmodifiable(items);
    notifyListeners();
  }

  /// just_audio's play() only completes once playback stops, so it's never
  /// awaited.
  void _start() => unawaited(_player.play().catchError((Object _) {}));

  Future<void> _edit(Future<void> Function() edit) {
    final result = _edits.then((_) => edit());
    _edits = result.catchError((Object _) {});
    return result.catchError((Object _) {});
  }

  static AudioSource _sourceFor(Song song) => AudioSource.file(song.filePath, tag: song);

  @override
  void dispose() {
    _amEvents?.cancel();
    _skipped.close();
    _position.dispose();
    _progress.dispose();
    _player.dispose();
    super.dispose();
  }
}
