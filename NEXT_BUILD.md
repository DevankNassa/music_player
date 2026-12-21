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
