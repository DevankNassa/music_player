import 'package:flutter_test/flutter_test.dart';

import 'package:insta_playlist/models/filter_switch.dart';
import 'package:insta_playlist/models/saved_mix.dart';
import 'package:insta_playlist/models/song.dart';
import 'package:insta_playlist/services/apple_services.dart';
import 'package:insta_playlist/services/tag_suggestions.dart';
import 'package:insta_playlist/state/apple_music_store.dart';
import 'package:insta_playlist/state/mix_state.dart';
import 'package:insta_playlist/state/siri_controller.dart';

void main() {
  group('suggestTags', () {
    const calmInstrumental = SongFeatures(bpm: 72, energy: 0.2, vocals: 0.01, loudness: -14);

    test('maps the sound to the user\'s own spelling of a tag', () {
      final s = suggestTags(
        features: calmInstrumental,
        userTags: {'chill', 'instrumental', 'road trip'},
        onSong: {},
      );
      expect(s.map((t) => t.tag), ['chill', 'slow']);
      expect(s.where((t) => t.isNew).map((t) => t.tag), ['slow']);
      expect(s.any((t) => t.sure), isFalse);
    });

    test('leaves out tags the song already has and adds model picks', () {
      final s = suggestTags(
        features: calmInstrumental,
        userTags: {'chill', 'instrumental', 'road trip'},
        onSong: {'chill'},
        modelPicks: ['road trip', 'not mine'],
      );
      final tags = s.map((t) => t.tag).toList();
      expect(tags, isNot(contains('chill')));
      expect(tags, contains('road trip'));
      expect(tags, isNot(contains('not mine')));
    });

    test('suggests at most max tags with one new tag', () {
      final s = suggestTags(features: calmInstrumental, userTags: {}, onSong: {}, max: 4);
      expect(s.length, 1);
      expect(s.single.isNew, isTrue);
    });

    test('describe reads the features back', () {
      final d = describe(calmInstrumental);
      expect(d.bpm, '72');
      expect(d.energy, 'Low');
      expect(d.vocals, 'None');
    });
  });

  group('MixState', () {
    test('fadersFrom keeps the first position and caps at six', () {
      final f = MixState.fadersFrom(only: ['a', 'b'], any: ['b', 'c'], never: ['d', 'e', 'f', 'g']);
      expect(f.length, MixState.faderCount);
      expect(f.first, (tag: 'a', position: SwitchPosition.require));
      expect(f.where((x) => x.tag == 'b').single.position, SwitchPosition.require);
    });

    test('apply then undo restores the faders', () {
      final mix = MixState()..toggleTag('chill');
      mix.apply(MixState.fadersFrom(only: ['road trip']), name: 'Trip');
      expect(mix.loadedName, 'Trip');
      expect(mix.faders.single.tag, 'road trip');
      expect(mix.canUndo, isTrue);
      mix.undo();
      expect(mix.faders.single.tag, 'chill');
      expect(mix.canUndo, isFalse);
    });

    test('a hand edit clears undo and the saved name', () {
      final mix = MixState()..apply(MixState.fadersFrom(only: ['x']), name: 'X');
      mix.toggleTag('y');
      expect(mix.canUndo, isFalse);
      expect(mix.loadedName, isNull);
    });
  });

  test('SavedMix survives JSON', () {
    const mix = SavedMix(
      id: 'abc',
      name: 'Road trip',
      faders: [
        (tag: 'road trip', position: SwitchPosition.require),
        (tag: 'explicit', position: SwitchPosition.exclude),
      ],
    );
    final back = SavedMix.fromJson(mix.toJson())!;
    expect(back.id, 'abc');
    expect(back.name, 'Road trip');
    expect(back.faders, mix.faders);
    expect(SavedMix.fromJson({'name': 'no id'}), isNull);
  });

  test('describeFaders reads a mix the way Siri says it', () {
    expect(
      describeFaders(
        MixState.fadersFrom(only: ['road trip'], any: ['sing-along'], never: ['explicit']),
      ),
      'road trip, with any of sing-along, never explicit',
    );
    expect(describeFaders(MixState.fadersFrom(never: ['hindi', 'sad'])), 'never hindi or sad');
  });

  test('Apple Music songs key their tags by ISRC, else by id', () {
    final withIsrc = Song.appleMusic(id: '1', title: 'A', isrc: 'USAB1');
    final without = Song.appleMusic(id: '2', title: 'B');
    expect(withIsrc.isAppleMusic, isTrue);
    expect(withIsrc.filePath, 'applemusic:1');
    expect(AppleMusicStore.tagKey(withIsrc), 'isrc:USAB1');
    expect(AppleMusicStore.tagKey(without), 'id:2');
  });

  test('Model picks of an artist tag need the song to be by that artist', () {
    List<String> pick({String? artist}) => suggestTags(
      userTags: {'Drake', 'gym'},
      onSong: {},
      modelPicks: ['Drake', 'gym'],
      title: 'Some Song',
      artist: artist,
      artists: {'drake', 'drake & future', 'the weeknd'},
    ).map((t) => t.tag).toList();
    expect(pick(artist: 'The Weeknd'), ['gym']);
    expect(pick(artist: 'Drake & Future'), ['Drake', 'gym']);
  });

  group('instrumental and explicit need facts', () {
    const silent = SongFeatures(vocals: 0.0);
    const tags = {'instrumental', 'explicit', 'chill'};

    test('the sound alone never says instrumental', () {
      expect(soundWords(silent), isNot(contains('instrumental')));
      expect(suggestTags(features: silent, userTags: tags, onSong: {}), isEmpty);
    });

    test('Apple having lyrics rules it out, even with no voice heard', () {
      final s = suggestTags(
        features: silent,
        info: const SongInfo(lyrics: true),
        userTags: tags,
        onSong: {},
      );
      expect(s.map((t) => t.tag), isNot(contains('instrumental')));
    });

    test('no lyrics and no voice heard is instrumental, for sure', () {
      final s = suggestTags(
        features: silent,
        info: const SongInfo(lyrics: false),
        userTags: tags,
        onSong: {},
      );
      expect(s.single, const TagSuggestion('instrumental', sure: true));
      // No lyrics on file but a voice heard: not instrumental.
      expect(
        suggestTags(
          features: const SongFeatures(vocals: 0.3),
          info: const SongInfo(lyrics: false),
          userTags: tags,
          onSong: {},
        ),
        isEmpty,
      );
    });

    test('the model can\'t pick instrumental or explicit', () {
      final s = suggestTags(
        userTags: tags,
        onSong: {},
        modelPicks: ['instrumental', 'explicit', 'chill'],
      );
      expect(s.map((t) => t.tag), ['chill']);
    });

    test('explicit from Shazam is suggested, as a new tag if need be', () {
      final s = suggestTags(info: const SongInfo(explicit: true), userTags: {'chill'}, onSong: {});
      expect(s.single, const TagSuggestion('explicit', isNew: true, sure: true));
      final mine = suggestTags(
        info: const SongInfo(explicit: true),
        userTags: {'NSFW'},
        onSong: {},
      );
      expect(mine.single, const TagSuggestion('NSFW', sure: true));
    });

    test('facts come before guesses', () {
      final s = suggestTags(
        features: const SongFeatures(bpm: 130),
        info: const SongInfo(genres: ['Pop'], explicit: true),
        userTags: {'fast', 'pop', 'explicit'},
        onSong: {},
      );
      expect(s.map((t) => (t.tag, t.sure)), [('pop', true), ('explicit', true), ('fast', false)]);
    });

    test('describe trusts Apple\'s lyrics over a quiet voice', () {
      expect(describe(silent).vocals, 'None');
      expect(describe(silent, const SongInfo(lyrics: true)).vocals, 'Some');
    });
  });

  test('SongMatch survives the matches cache', () {
    final m = SongMatch.fromMap(const {
      'matched': true,
      'title': 'Song',
      'artist': 'Band',
      'genres': ['Rock'],
      'explicit': true,
      'lyrics': true,
      'year': 1994,
    });
    final back = SongMatch.fromMap(m.toJson());
    expect(back.matched, isTrue);
    expect(back.title, 'Song');
    expect(back.info.genres, ['Rock']);
    expect(back.info.explicit, isTrue);
    expect(back.info.lyrics, isTrue);
    expect(back.info.year, 1994);
    expect(SongMatch.fromMap(SongMatch.noMatch.toJson()).matched, isFalse);
  });

  group('Apple Music songs', () {
    test('match genre, decade and rating to the user\'s tags', () {
      final s = suggestTags(
        info: const SongInfo(genres: ['Hip-Hop/Rap'], year: 1997, explicit: true),
        userTags: {'rap', '90s', 'explicit', 'chill'},
        onSong: {},
      );
      expect(s.map((t) => t.tag), ['rap', '90s', 'explicit']);
      expect(s.any((t) => t.isNew), isFalse);
    });

    test('suggest the genre as a new tag when none of the genres is a tag', () {
      final s = suggestTags(
        info: const SongInfo(genres: ['Bollywood'], year: 2019),
        userTags: {'2010s'},
        onSong: {'2010s'},
      );
      expect(s.single.tag, 'bollywood');
      expect(s.single.isNew, isTrue);
    });

    test('map genres to the tag people use for them', () {
      final s = suggestTags(
        info: const SongInfo(genres: ['Bollywood']),
        userTags: {'hindi'},
        onSong: {},
      );
      expect(s.map((t) => t.tag), ['hindi']);
    });

    test('track info survives the songs cache', () {
      final t = AppleMusicTrack.fromMap(const {
        'id': '1',
        'title': 'Song',
        'genres': ['Pop'],
        'year': 2001,
        'explicit': true,
      });
      final back = AppleMusicTrack.fromMap(t.toJson());
      expect(back.info.genres, ['Pop']);
      expect(back.info.year, 2001);
      expect(back.info.explicit, isTrue);
    });
  });
}
