# Instant Playlist — Roadmap Ideas

Ideas for future versions. None of these are committed. They're here to pick from.

## Apple features (from the Apple developer event, 2026-12-04)

Suggested at the event: let Apple's on-device AI tag songs, let people ask for a
mix in plain words, control the app with Siri, and add Apple Music. Checked
against Apple's docs on 2026-12-08.

### Suggested tags (iOS 27)

Two layers, both on the device, both only *suggest*: tags are written into the
user's files, so nothing is saved until the user taps to accept.

1. **Music Understanding** (new in iOS 27). Analyses the audio itself:
   tempo (BPM), pace (energy over time), loudness, key, structure, and how
   active vocals, drums, bass and other instruments are. Turns into
   suggestions like "slow" / "fast", "calm" / "high energy", "instrumental"
   (no vocal activity), "quiet" / "loud". Apple's docs list no device limit
   beyond iOS 27, so it should run on iPhones without Apple Intelligence
   (not checkable on the test iPhone 17, which has Apple Intelligence).
2. **Foundation Models** (Apple Intelligence iPhones only: iPhone 15 Pro and
   later, supported regions). The on-device model gets the title, artist,
   album, the audio results from layer 1, and the user's own tag list, and
   returns suggestions through guided generation (`@Generable`), limited to
   the user's existing tags plus at most one new one. It knows little about
   obscure songs, so the audio results matter more than its "memory".

UI: a "Suggest tags" button on the Tag screen for the playing song, and
"Suggest tags for untagged songs" in Settings with a review list. Analysis
takes a few seconds per song: run it in the background and cache results per
file.

### Ask for a mix (Foundation Models)

A text box on the Mix tab: "something calm for studying, no Hindi". The model
picks Only / Any / No tags from the user's tag list (guided generation with
the list as the allowed values) and the app sets the faders, so the user sees
exactly what it did and can adjust. This is a good fit for the small on-device
model because it only maps words onto a known list. Hidden on iPhones without
Apple Intelligence.

### Siri and Shortcuts (App Intents)

- **Works today (iOS 16+):** App Intents with App Shortcuts. "Play a mix"
  (Only / Any / No tags as parameters), "Tag this song as …", "Shuffle my
  library". Usable from Siri phrases, the Shortcuts app and the Action button.
- **Siri AI (iOS 27.3+):** the same App Intents are what the new Siri uses to
  act in apps, so "play my road trip songs without the explicit ones" would
  work without extra code. Developer preview since 2026-11-03; App Store
  submissions open in spring 2027 (Apple's wording). Build the intents now.
- Flutter side: the intents are Swift in `ios/Runner`; `perform()` asks the
  Dart side over a method channel (open the app when run), and the tag list
  for the parameter picker comes from Dart the same way.

### Order

Test device: iPhone 17 (Apple Intelligence, iOS 27), so every step below
can be tested on it.

1. App Intents (ships now).
2. Suggested tags with Music Understanding (iOS 27).
3. Foundation Models: suggested tags and Ask for a mix.
4. Apple Music (below; the biggest change).

Build notes: keep the deployment target at iOS 15 and guard the new code with
`#if canImport(...)` and `if #available(iOS 27, *)`. The CI runner
(`macos-latest`) needs an Xcode with the iOS 27 SDK; check that before the
first build.

## The problem: most people don't have their own music

v1 plays only local files (see `SPEC.md` → Source of Songs). That suits people who
already keep a music folder, but a new user with no files opens an empty library.
The ideas below are ways to get audio into the app without changing what it is:
**tag your songs, then build playlists from tag filters.**

### 1. Self-hosted music servers (Subsonic / Navidrome / Jellyfin)

The best fit, and the biggest feature on this list. People who sync music with
Syncthing often run one of these servers too, and iOS has few good clients for
them. Tag-filter playlists over a whole server library would set the app apart.

- Connect to a server, browse it, and stream or cache songs
- Store tags in the app, keyed by the server's song ID

### 2. Importing from cloud storage

Make it easy to bring in files from iCloud Drive, Google Drive or Dropbox through
the iOS Files app. Many people have old MP3s sitting in cloud storage.

### 3. Free, legal music catalogs

Jamendo, Free Music Archive and Internet Archive offer APIs for Creative Commons
music. A new user would have something to play and tag on day one, which also
fixes the empty-library problem during onboarding. This is the quickest win.

### 4. Audiobooks and lectures

These are local files too, so the app already plays them. To make it good for them:

- Remember the playback position for long files
- Mention this use in the App Store description

### 5. Apple Music via MusicKit (best streaming option)

Apple's MusicKit plays Apple Music songs inside the app, using the user's own
subscription. The app controls the queue, so tag-filter playlists work the same
way they do with local files. It also supports background and lock-screen playback.

- Tags stay local, keyed by the Apple Music song ID
- No user limits or approval process: included with the Apple Developer membership
- What it takes (checked 2026-12-08):
  - turn on MusicKit for the App ID in the developer portal, make a new
    provisioning profile and update the `IOS_PROFILE_BASE64` secret
  - an `NSAppleMusicUsageDescription` string and the permission prompt
  - a local tag store keyed by Apple Music ID and ISRC, the app's first
    database, since streamed songs have no file to write tags into
  - a second playback backend (`ApplicationMusicPlayer`) next to just_audio
    in `QueuePlayer`
- Downsides:
  - users need an Apple Music subscription
  - iOS-first (MusicKit for Android is more limited)
  - Flutter needs a plugin or some native Swift code

**Design tip for any streaming source:** save each song's **ISRC** (a standard
recording ID carried by Spotify, Apple Music and most music files) next to its
tags. Tags can then follow the same song across local files and services, so users
keep them if they switch.

## Later: Spotify (once the app has a large user base)

**How it would work:**

- The Spotify iOS SDK tells the installed Spotify app which song to play.
- Audio plays inside Spotify under the user's own account. The app acts as a
  remote control and keeps its tags locally, keyed by Spotify song ID.
- The Web API handles search, the user's saved songs, and playlists.
- A tag-filter playlist either queues the matching songs one by one or becomes a
  Spotify playlist that the app then plays.
- Flutter plugin: `spotify_sdk`.

**Why not now:**

- **Access cap.** A new Spotify app is limited to about 25 hand-added users. Since
  2025, Spotify only grants wider access to registered organisations with large
  user bases (around 250k monthly users). Re-check the current rules before
  starting.
- **Premium only.** On-demand playback needs Spotify Premium.
- **Metadata limits.** Spotify's terms limit how much catalog metadata can be
  stored. Song IDs next to the app's own tags are fine.

**Revisit when the app is near 250k monthly users** and has a registered business
behind it.

### Growth idea: let users unlock Spotify support together

Turn the Spotify goal into a reason to share the app. An in-app "Coming features"
screen would:

- explain that streaming-service support needs a bigger user base
- show progress toward that goal
- offer a "Share Instant Playlist" button (iOS share sheet with the App Store link)

Things to watch:

- **Approval isn't guaranteed.** Spotify can still say no, even at 250k users. Word
  it as "we'll apply," not "it unlocks at 250k."
- **Trademark.** Avoid putting Spotify's name or logo in marketing for a feature
  that doesn't exist yet. Use something like "more streaming services" in App
  Store text.
- **App Store rules.** Asking users to share is fine. Don't reward shares or
  reviews with features or perks.
- **Overpromising.** 250k is a long way off for an indie app. A goal people can
  see moving (feature votes, smaller milestones like Apple Music) keeps sharing
  going better than one distant number.

## Considered: podcasts / RSS feeds

**Verdict: not as a full podcast app.** Apple Podcasts, Overcast and Pocket Casts
are free and mature. Podcast users expect a lot:

- played state and resume position
- variable speed
- chapters
- background refresh and auto-download
- OPML import
- show discovery

Building all of that is months of work that doesn't use the tag features.

**Possible later, kept small:** treat an RSS feed as another source of audio files.
Downloaded episodes go into the library and get tagged like songs, so a user could
build a playlist like "history + under 30 min + unplayed" across several shows.
Scope: add a feed URL, download episodes, remember playback position. Build it
only if current users ask for it.

## Ruled out

- **Extracting or downloading audio from YouTube or Spotify:** Apple would reject
  the app, and it's a legal risk.
- **YouTube as a playback source:** YouTube's API terms forbid audio-only or
  background playback, separating audio from video, caching, and hiding the
  player. YouTube Music has no public API. The only allowed version is opening
  one video at a time in a visible player. That means no auto-advance and no real
  playlists, so it doesn't fit this app.
