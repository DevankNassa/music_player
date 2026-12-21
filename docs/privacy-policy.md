---
title: Privacy Policy
---

# Privacy Policy

_Last updated: 22 December 2026_

Instant Playlist ("the app") is a music player for audio files you already
have on your device, and, if you connect it, for songs from Apple Music. This
policy explains what the app does with your data.

## Data we collect

**None.** The developer does not collect, receive, or share any personal
data or usage data. The app has no accounts of its own, no analytics, no
advertising, and no tracking, and it does not connect to any server run by
the developer. The only services it talks to are Apple's, and only for the
optional features below.

## Data on your device

- **Your music files.** The app reads the audio files in the folders you
  choose so it can play them and show their titles and artists. When you
  tag a song, the tag is written into that song file's own metadata (its
  "genre" field). Your files never leave your device.
- **Chosen folders.** The app remembers which folders you picked so your
  library is still there the next time you open it. This is stored only on
  your device and is removed when you uninstall the app.

## Apple Music (optional)

If you choose to connect Apple Music, iOS asks for your permission first.
The app then uses Apple's MusicKit to show and play songs from your Apple
Music library and subscription. This goes directly between your device and
Apple, under your own Apple Account; the developer never sees your library,
what you play, or your account details. Tags you give Apple Music songs are
saved by the app on your device, keyed by the song's Apple Music ID and
its standard recording code (ISRC), not inside Apple Music. You can turn
access off at any time in Settings → Privacy & Security → Media & Apple
Music.

## iCloud

The app does not sync tags through iCloud. Tags on your own files are saved
inside those files, and tags on Apple Music songs stay on your device and are
removed when you delete the app. Test versions of 1.1 on TestFlight, up to
build 11, included an unfinished sync feature that used your own **private**
iCloud database, which the developer cannot read. If sync is added later,
this policy will be updated first.

## On-device features

Listening to a song's tempo, energy and vocals for suggested tags, and
"Ask for a mix", which turns a sentence into a mix, run entirely on your
device using Apple's built-in models. Your songs and what you type are not
sent anywhere (recognising a song with Shazam, below, sends only a
fingerprint).

## Recognising songs with Shazam (iOS)

To suggest tags such as a song's genre or whether it's explicit, the app can
ask Apple's Shazam service which song one of your files is. It sends a short
audio fingerprint made from about 12 seconds of the song, not the audio
itself, directly to Apple. Apple returns the song's title, artist, genres
and explicit rating, which the app keeps on your device. The developer
never receives any of this. If you've connected Apple Music, the app also
looks the song up in the Apple Music catalogue for its release year and
whether it has lyrics.

## Permissions

- **Music and audio (Android) / chosen folders (iOS):** to find and play
  your songs and to save tags into them.
- **Apple Music (iOS, optional):** to play and tag songs from Apple Music.
- **Notifications and background playback:** to keep playing music and show
  playback controls when the app isn't on screen.

## Children

The app does not collect data from anyone, including children.

## Changes

If this policy changes, the updated version will be posted on this page
with a new "Last updated" date.

## Contact

Questions about this policy: open an issue at
https://github.com/DevankNassa/music_player/issues
