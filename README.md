# Instant Playlist

A music player for your own music files. You tag songs with any labels you
like (mood, language, artist, explicit, road-trip, ...) and build playlists on
the fly by filtering on those tags.

## How tags work

Tags are written into each song file's own metadata, in the genre field,
separated by semicolons (for example `chill;hindi;road-trip`). There is no
separate database, so the tags travel with the file when you copy it with
`cp`, `rsync` or Syncthing, and any other tag editor can see them. Each tag
filter has three positions: **Only** (song must have the tag), **Any** (song
must have at least one of the tags set to Any) and **No** (song must not have
the tag). See [SPEC.md](SPEC.md), `lib/services/tag_service.dart` and
`lib/state/filtering.dart`.

Supported formats: mp3, flac, wav, m4a, aac, ogg, opus.

## Get it

- **iPhone:** [App Store](https://apps.apple.com/app/id6827791262) (live since
  November 2026).
- **Linux:** build and install from source with `./scripts/install-linux.sh`
  (see below).
- **Android:** not on Google Play yet. Download the APK from
  [Releases](https://github.com/DevankNassa/music_player/releases/latest)
  (your phone will ask you to allow installing from that app), or build it
  from source (see below).

## Install on Linux

You need:

- **To build:** the [Flutter SDK](https://docs.flutter.dev/get-started/install/linux)
  with its Linux desktop requirements (clang, cmake, ninja, pkg-config and the
  GTK 3 development headers), and internet access on the first build (Flutter
  packages, plus a source download made by `media_kit_libs_linux`). No Rust
  toolchain is needed: the audiotags library ships prebuilt in
  `third_party/audiotags/linux/`.
- **To run:** libmpv, which plays the audio (loaded at runtime by media_kit),
  and an XDG desktop portal with a file chooser backend (for example
  `xdg-desktop-portal-gtk` or `-kde`), which opens the folder picker. Most
  desktops already have the portal.

On Arch: `sudo pacman -S --needed clang cmake ninja pkgconf gtk3 mpv xdg-desktop-portal-gtk`,
plus Flutter (the SDK, or `flutter-bin` from the AUR). On Debian/Ubuntu the
libmpv package is `libmpv2` (`libmpv1` on older releases).

Then:

```
./scripts/install-linux.sh
```

This builds a release, installs it to `~/.local/share/insta-playlist`, and adds
an "Instant Playlist" app launcher entry and an `insta-playlist` command.
Re-run it to update. To run from the source tree instead: `flutter run -d linux`.

## Build for Android

Release APK (signed, for installing on a device):

```
flutter build apk --release
```

Output: `build/app/outputs/flutter-apk/app-release.apk`

Requires `android/key.properties` and the release keystore it points to (both
git-ignored, see `android/app/build.gradle.kts`). Without them, release
APKs fall back to the debug signing key, and `flutter build appbundle`
stops with an error, because Google Play rejects a debug-signed `.aab`.

## Known gaps

- No MPRIS on Linux yet, so media keys and desktop media widgets don't control
  the app. `audio_service` has no Linux backend. Help welcome.
- Android isn't on Google Play yet; the APK on the Releases page is the only
  ready-made build.

## More

- [SPEC.md](SPEC.md): how tagging and filters are meant to work.
- [ROADMAP.md](ROADMAP.md): ideas for later versions.
- [RELEASE.md](RELEASE.md): App Store and Google Play release checklist,
  including the iOS build workflow.

## License

Instant Playlist is licensed under the GNU General Public License v3.0, see
[LICENSE](LICENSE).

Third-party parts keep their own licences:

- `third_party/audiotags/`: a patched copy of
  [audiotags](https://github.com/erikas-taroza/audiotags) by Erikas Taroza,
  MIT licence (`third_party/audiotags/LICENSE`).
- `assets/fonts/`: Caprasimo and Figtree, SIL Open Font License 1.1
  (`assets/fonts/OFL-*.txt`, also shown in the app's licence page).
