# App Store listing

## Version 1.1.0 (22 December 2026)

Name, subtitle, keywords and screenshots are unchanged from 1.0.1 below.

### Promotional text

```
Tag songs as they play, then flip a few faders for a mix like "road trip, never explicit". Now with Apple Music, Siri and Ask for a mix. No ads. Your files play offline.
```

### Description

```
Instant Playlist builds playlists from tags you choose. Add a folder of MP3, FLAC or M4A files you own, connect Apple Music if you have it, and start tagging. The app has no songs of its own.

TAG SONGS WHILE THEY PLAY
Start a tagging session and your library plays one song after another. Tap the tags that fit on the big tag pad while the music keeps going. Tags are anything you like: mood, language, decade, "road trip", "explicit", a friend's name.

INSTANT PLAYLISTS FROM FADERS
Put up to six tags on faders and set each one:
• Only: play only songs with this tag
• Any: play songs with at least one of these tags
• No: leave out songs with this tag
Mixes like "chill, but never explicit" or "road trip and sing-along" are one tap away, and the queue follows the faders as you move them. Save the mixes you like.

APPLE MUSIC (OPTIONAL)
Bring in your Apple Music library and playlists, tag those songs, and mix them with your own files. Needs an Apple Music subscription and iOS 16 or later.

ASK FOR A MIX
Type "something calm, no Hindi" and the faders set themselves from your own tags. Runs on your iPhone. Needs Apple Intelligence.

SUGGESTED TAGS
Get tag ideas for a song and tap the ones that fit. For your own files, Shazam can recognise the song (iOS 17 or later), and the app can listen for tempo, energy and vocals (iOS 27 or later).

SIRI AND SHORTCUTS
Play a saved mix, play a tag, shuffle your library or tag the song that's playing. Needs iOS 17 or later.

YOUR FILES, YOUR TAGS
For your own files, tags are saved inside the song files themselves, so they stay with your music when you move or sync the files. Tags on Apple Music songs are kept in the app. Add any folder from the Files app, including folders synced from your computer.

PRIVATE BY DESIGN
No ads, no tracking, and no account with us. Your own files play offline and are never uploaded. To recognise a song, only a short audio fingerprint goes to Apple's Shazam service.

Plays MP3, FLAC, M4A, AAC, WAV, OGG and Opus files, with background playback, lock screen controls, and light and dark themes.
```

### What's New

```
• Apple Music: bring in your library and playlists, tag the songs and mix them with your own files
• Ask for a mix: type what you feel like and the faders set themselves (needs Apple Intelligence)
• Suggested tags, with help from Shazam
• Siri and Shortcuts: play a mix or a tag, shuffle, or tag the song that's playing
• Save your favourite mixes
• New landscape layouts, and shuffle and repeat on the Player
• Better VoiceOver support, larger text and a Stronger contrast setting
• Undo when you remove a tag by mistake
```

### Review notes

```
Instant Playlist plays audio files already on the device and, optionally, songs from the user's Apple Music library. It has no account of its own, no server and no in-app purchases. EVERY CORE FEATURE CAN BE TESTED WITHOUT APPLE MUSIC, using the test songs below.

HOW TO TEST (about 3 minutes):
1. In Safari, download the test songs (12 short test tones with made-up titles, already tagged):
   https://www.devank.dev/instant-playlist/demo-music.zip
2. In the Files app, move the zip to On My iPhone > Instant Playlist, then tap it to unzip. This creates a "Demo Music" folder.
3. Open Instant Playlist. On first launch, a short setup offers to add a music folder and connect Apple Music; both can be skipped. Add the "Demo Music" folder there, or later with "+ Add" in Library. 12 songs appear with their tags.
4. Mix tab: tap the "chill" chip to put it on a fader, then tap the TOP of that fader so it shows ONLY. Tap the "explicit" chip, then tap the BOTTOM of its fader so it shows NO. "3 songs match" appears. Tap "Play all".
5. Tag tab: while a song plays, tap any tag to add or remove it. Tags are saved into the song file's own metadata (genre field).
6. Lock the device: playback continues in the background with lock screen controls.

NEW IN 1.1, ALL OPTIONAL:
- Apple Music (MusicKit): Settings > Apple Music > Connect. iOS asks for permission. Playing catalogue songs needs the device's own Apple Music subscription (iOS 16+). If permission is refused, the app keeps working with files. Tags on Apple Music songs are kept only in the app; nothing is written to Apple Music.
- Ask for a mix (Foundation Models, on device): the text box on the Mix tab. It needs Apple Intelligence turned on; otherwise it is greyed out with the reason. It only picks from the user's own tags, so try "chill, no explicit" with the test songs.
- Suggested tags: on the Tag tab. For the user's own files, ShazamKit (iOS 17+) sends a short audio fingerprint to Apple to recognise the song, and Music Understanding (iOS 27+) analyses the sound on the device. The test songs are made-up tones, so Shazam will not recognise them; this is expected. Apple Music songs are never analysed as audio; their suggestions come from details such as genre and year.
- Siri and Shortcuts (App Intents, iOS 17+): for example "Shuffle Instant Playlist" or "Play chill songs in Instant Playlist".

The developer receives no data.
```

# Version 1.0.1

Drafted 2026-12-08 after the Apple "Build and grow your app" event. Check the
character counts in App Store Connect before saving. Rule kept from
`RELEASE.md`: don't name Android or other apps anywhere in the listing.

## What can change when

| Field | Needs a new version? | Notes |
|---|---|---|
| Promotional text | No, edit any time | Shown above the description. |
| Product page header, search results asset (iOS 27+) | No, once the asset is approved in the Asset Library | The app already has an approved version (1.0), so these can go live on the 1.0 page. |
| Name, subtitle, keywords, description, screenshots | Yes | Send them with 1.0.1. |

The newest TestFlight build (run 2026-11-12, from `master` at `430843a`)
already has everything below in "What's New", so 1.0.1 can be submitted
without a new build.

## Name (30 max)

Keep `Instant Playlist` (16). Optional, for search: `Instant Playlist: Tag Music`
(27). Words in the name count most in search. The home screen name stays
"Instant Playlist" either way.

## Subtitle (30 max)

```
Offline music player with tags
```
30 characters. The old listing had no subtitle stored anywhere; this one says
what the app is and that it doesn't stream.

## Keywords (100 max, commas, no spaces)

```
mp3,flac,smart,mood,local,files,downloaded,library,organize,sort,filter,genre,mix,shuffle,songs,wifi
```
100 characters. Words already in the name or subtitle (instant, playlist,
offline, music, player, tags) are left out because Apple combines words
across the three fields: "smart" + "playlist" matches "smart playlist",
"wifi" matches "music player no wifi", "downloaded" matches "downloaded
music". After 4 to 6 weeks, check App Store Connect → Analytics → Sources →
Search terms and swap the words that bring nothing.

## Promotional text (170 max, no review)

```
Your own music, sorted your way. Tag songs as they play, then flip a few faders for a mix like "road trip, never explicit". No account, no ads. Works offline.
```
158 characters.

## Description

```
Instant Playlist plays the music files you already own, offline, and builds playlists from tags you choose. It doesn't stream and has no songs of its own: add a folder of MP3, FLAC or M4A files and start tagging.

TAG SONGS WHILE THEY PLAY
Start a tagging session and your library plays one song after another. Tap the tags that fit on the big tag pad while the music keeps going. Tags are anything you like: mood, language, decade, "road trip", "explicit", a friend's name.

INSTANT PLAYLISTS FROM FADERS
Put up to six tags on faders and set each one:
• Only: play only songs with this tag
• Any: play songs with at least one of these tags
• No: leave out songs with this tag
Mixes like "chill, but never explicit" or "road trip and sing-along" are one tap away, and the queue follows the faders as you move them.

FIND ANYTHING
Search your library by song, artist or tag. Pin your favourite tags to the top of the tag pad. Shuffle everything.

YOUR FILES, YOUR TAGS
Tags are saved inside the song files themselves, so they stay with your music when you move or sync the files. Add any folder from the Files app, including folders synced from your computer. New songs in those folders show up on their own.

PRIVATE BY DESIGN
No account, no ads, no tracking, no internet connection needed. Your music and your tags never leave your iPhone.

Plays MP3, FLAC, M4A, AAC, WAV, OGG and Opus files, with background playback, lock screen controls, and light and dark themes.
```

## What's New in 1.0.1

```
• Dark theme: follows your iPhone, or pick light or dark in Settings
• Search your library by song, artist or tag
• Pin the tags you use most to the top of the tag pad, and delete tags you no longer need
• Songs move on to the next one by themselves, even with the screen locked
• Play/pause from headphones and car Bluetooth works again
• The tag screen's controls moved down, where your thumb is
```

## Screenshots

`iphone-6.9-1.png` … `iphone-6.9-6.png`, 1320×2868, no alpha. Upload them to
the 6.9" iPhone slot; App Store Connect scales them down for smaller iPhones.
Order matters: the first three show in search results.

1. Mix: "Instant playlists from your own tags"
2. Tag pad: "Tag songs while they play"
3. Library: "Any tag you like"
4. Player: "Plays the music you own"
5. Dark Mix: "Light or dark, your call"
6. Dark Library: "Tags stay in your files"

The screens are the real app screens on this branch (light and dark),
rendered by `src/capture_test.dart` with made-up songs. To redo them after a
UI change:

```sh
flutter test store/appstore/src/capture_test.dart
store/appstore/src/render.sh
```

Heads-up: Apple wants iPhone Duo screenshots (1398×2034 outer, 2007×2853
inner) for submissions from April 2027. `capture_test.dart` can render those
sizes when the time comes.

## Product page header and search results asset (iOS 27+)

- `header-3840x1646.png` (21:9): product page header.
- `search-3840x2560.png` (3:2): shows in search results instead of the
  first screenshots.

Upload both to App Store Connect → the app → Asset Library, wait for
approval, then place them on the 1.0 page (no new version needed). Apple
gives no safe area in pixels; the mix sentence is kept inside the "art safe
area" boxes measured from Apple's template (open `src/graphics.html?header&guides`
to see them). Check the preview tool in App Store Connect before publishing.

## App icon

Concepts in `../icons/concepts/` (1024×1024 PNG + SVG). `0-current` is the
live icon. Changing the icon needs a new build.

1. `1-bold-disc`: the current idea with fewer rings and a real tag shape,
   easier to read at small sizes.
2. `2-faders`: the Mix faders (Only / Any / No) as the icon.
3. `3-tag-record`: one shape, a luggage tag with a record inside.
4. `4-dark-disc`: the current icon on dark. Works as the iOS dark-mode
   icon whichever main icon is picked.

To test before switching for everyone: ship the candidates as alternate
icons in the next build, then run a Product Page Optimization test in App
Store Connect (up to three treatments, up to 90 days).
