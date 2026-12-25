# Next build — feedback

Feedback collected for the next build, and what's been built for it.

Mockups: the "Polish" and "Screen sizes" pages of the design canvas
(https://claude.ai/artifact/Ek6GcVFauRZQW9qynEGHd2#page-polish and
#page-sizes).

## 1. Landscape mode has layout issues — built, needs a device check

- Reported 2026-12-14: the app has problems in landscape.
- Built 2026-12-15: the layout is now picked by the space the app gets
  (`lib/layout/screen_layout.dart`):
  - **narrow** (under 600 pt wide): today's layout, tabs along the bottom.
  - **short** (under 500 pt tall, iPhone landscape): tabs in a rail on the
    left. Player: disc on the left, controls beside it. Tag: the pad gets
    the full height, song and transport in a right-hand column. Mix: faders
    beside the sentence. Library: the list, with the song playing in a side
    column.
  - **medium** (600–1000 pt wide): tab rail plus Settings, one wider column,
    the dock at the bottom.
  - **wide** (over 1000 pt): sidebar, then Library or Mix with the Player
    in a pane beside it; Tag gets the full width with up to 4 columns.
- Widget tests render every tab at iPhone portrait, iPhone landscape, iPad
  portrait and iPad landscape sizes and fail on any overflow.
- Still to check on the iPhone: rotate on each tab.

## 2. Layouts for other screen sizes (iPad, dual-screen/foldable)

- The medium and wide layouts above cover iPad, Split View, Slide Over and
  dual-screen devices (and Android tablets already).
- Not done: the iOS build is still iPhone-only (`TARGETED_DEVICE_FAMILY =
  1`). Shipping on iPad means switching to iPhone + iPad, adding iPad
  orientations to Info.plist, and iPad screenshots for the listing. Decide
  before flipping it.

## 3. Polish plan — built 2026-12-15

1. Smoothness: position ticks no longer rebuild screens. `QueuePlayer`
   exposes `positionListenable` / `progressListenable`; only the seek bar,
   progress rings and time labels listen.
2. Motion: the dock slides up into the Player (Close or pull down to send it
   back; back button closes it too). Titles slide on song change, play/pause
   turn into each other. Swipe the dock title left/right to skip.
3. Feedback: haptics on transport, seeking, adding and removing tags. Undo
   after removing a tag on the Player. Placeholder rows and "Reading your
   music folder… N of M" while a folder loads.
4. Player details: titles stop at 2 lines (tap for the whole name), long
   artist lines drift back and forth. Shuffle and repeat on the Player. The
   disc takes the cover art's colours (Settings → Disc colour from album
   art, on by default).
5. Landscape and iPad: see 1 and 2.
6. Finishing touches: tab bar, rail, tag tiles and the dock grow with large
   text (tested at 2×). iOS launch screen is now the disc and name on cream
   (dark variant too), matching the first frame, where the disc turns once
   and fades into the app. Android's launch background is cream / dark too.
   Dark theme contrast was already passing.
- Regenerate the launch image after changing `LaunchMark`:
  `flutter test test/render_launch_image_test.dart --dart-define=RENDER_LAUNCH=true`

## 4. Accessibility — built 2026-12-16, needs a device check

- Asked 2026-12-15: build in accessibility, with a test spec to mark later,
  including what the Mix faders need.
- Spec and test sheet: [ACCESSIBILITY.md](ACCESSIBILITY.md). Every item has
  an ID and a box to tick; open questions are D1–D3 at the end.
- Built: VoiceOver names, values and actions on every screen; faders are
  adjustable (swipe up/down, double-tap steps, Actions rotor, announcements);
  a stronger palette with Increase Contrast or Settings → Stronger contrast;
  Reduce Motion; keyboard focus rings and shortcuts; layouts that hold at
  200% and the largest text size.
- Automated: `flutter test test/accessibility_test.dart`.

## 5. Left over from the December 2026 reviews

From the slop audit, the bug review and the speed hunt of 24 and 25 December
2026. Everything else they found is in 1.2.0. These were left out because they
need a device, a decision, or more change than 1.2.0 should carry.

Bugs:
- [ ] Android: if writing a tagged song back fails twice (SD card pulled out),
      the song can still be cut short. 1.2.0 keeps a good copy in the app's
      `recovered` folder and says where. Putting it back is still by hand, and
      this path has only been compiled, not tried on a phone.
- [ ] Linux and Android: changes inside subfolders aren't noticed until the
      app is opened again, because the system only watches the top folder.
- [ ] If Apple Music can't find one of the queued songs, the wrong title shows
      (`AppleMusicBridge.swift`, `play`). Needs an iPhone to check.
- [ ] Songs looked up before Apple Music was connected never get their year or
      lyrics details (`tag_suggestions.dart`, `match`).
- [ ] Song analysis and the list to review are stored by full path, so an iOS
      update that moves the app folder probably loses them.
- [ ] Pinned tags that no song has any more still use up pin slots.
- [ ] A half-typed new tag is dropped when you tap elsewhere. May be intended.
- [ ] Android tablets: Back can seem dead after rotating with the Player open.
- [ ] Linux: the test build crashed when playing a song on the dev PC (library
      clash). Not looked into.

Clean-up (no change for users):
- [ ] Repeated code in the screens and widgets, about 150 lines.
- [ ] Wrappers and options nobody needs, about 65 lines.
- [ ] Old Xcode checks in `Intelligence.swift`. Needs a Mac build to confirm.
- [ ] `store/appstore/src/capture_test.dart` copies `test/fake_audio.dart`.
- [ ] Outdated text in `ROADMAP.md`, `SPEC.md`, `ACCESSIBILITY.md`,
      `README.md`, the old 1.0.1 steps in `store/appstore/listing.md`, and
      sections 1 to 4 here.
- [ ] Nothing runs the tests automatically on GitHub.

Decisions:
- [ ] Keep or delete the `web`, `windows` and `macos` folders? Never built or
      shipped, about 2,600 lines.
- [ ] Shorten the 1.25 s launch animation?
