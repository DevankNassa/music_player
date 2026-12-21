# Accessibility: build spec and test sheet

What the app does for people who use VoiceOver, larger text, Increase
Contrast, Reduce Motion, a keyboard, Voice Control or Switch Control, and how
to check each part by hand. Written before the build (2026-12-15) as the plan,
then updated with what was built. Merged into the 1.1.0 TestFlight build on
2026-12-16 (Apple Music, iCloud tags, Siri, Ask for a mix, suggested tags);
the screens 1.1.0 added are in section 15.

## How to use this sheet

- Each check has an ID (F3, P6…), what to do, and what should happen.
- Mark a pass by ticking the box: `- [x]`.
- On a fail, leave the box empty and add a line under it starting with
  `✗`, saying what happened instead. Leave `?` if you couldn't tell.
- The tag after each heading says where the item stands:
  - **built**: added or changed in this build, needs a device check.
  - **auto**: also covered by `test/accessibility_test.dart`.
  - **as-is**: already worked before this build; just confirm it.
  - **decide**: needs your call (see [Decisions](#decisions-for-you)).
  - **limit**: Flutter can't do it; noted so you don't test for it.

Spoken text below is what VoiceOver should say. VoiceOver adds the type
("button", "adjustable", "heading", "switch button") and hints on its own,
and its exact wording can differ a little between iOS versions. A check
passes if the meaning is the same.

## Setting up the iPhone

| Feature | Where | Fast way |
|---|---|---|
| VoiceOver | Settings → Accessibility → VoiceOver | Settings → Accessibility → Accessibility Shortcut → VoiceOver, then triple-click the side button |
| Text size | Settings → Accessibility → Display & Text Size → Larger Text (turn on Larger Accessibility Sizes) | Add "Text Size" to Control Center |
| Bold Text, Increase Contrast, Smart Invert, Color Filters, Differentiate Without Color | Settings → Accessibility → Display & Text Size | |
| Reduce Motion | Settings → Accessibility → Motion | |
| Voice Control | Settings → Accessibility → Voice Control | Say "Show names" / "Show numbers" |
| Switch Control | Settings → Accessibility → Switch Control → Switches → Add New Switch → Screen → Full Screen | Tap anywhere to select |
| Hardware keyboard | Pair a Bluetooth keyboard, or run the Linux build (`flutter run -d linux`) | |

VoiceOver gestures used below:

| Gesture | Does |
|---|---|
| Swipe right / left | Next / previous item |
| Double-tap | Activate |
| Swipe up / down (on an adjustable item) | Change its value |
| Rotor (twist two fingers) → Actions, then swipe up / down | Pick an extra action, double-tap to run it |
| Rotor → Headings, then swipe up / down | Jump between headings |
| Double-tap and hold | Long-press |
| Two-finger scrub (a quick Z) | Back / close |
| Two-finger swipe down | Read everything from here |

Test library: at least 7 tags, one song with a very long title and artist,
one song with no tags, and a folder big enough that scanning takes a moment.

## Rules the app follows

1. Every control is one item to VoiceOver, with a name that starts with its
   visible text (so Voice Control's "Tap …" works) and a hint only where the
   action isn't obvious.
2. Custom controls act like the nearest native one: faders and seek bars are
   adjustable, tag tiles are switches, tabs are tabs.
3. Tap targets are at least 44 × 44 pt for main controls and never under
   24 × 24 pt (WCAG 2.2 AA, 2.5.8).
4. Contrast meets WCAG AA (4.5:1 text, 3:1 large text and control edges) in the
   dark theme and in both themes with Increase Contrast. The default light
   theme is decision D1.
5. Text works at 200% (Apple's Larger Text bar) with nothing overlapping, and
   still works at the largest size.
6. Reduce Motion swaps slides, spins and drifts for fades or cuts.
7. Colour is never the only way to tell states apart.
8. Everything works from a keyboard, with a visible focus ring.

---

## 1. Faders (Mix tab)

The Mix tab has six vertical faders. Each one holds one tag and has three
positions: **ONLY** (top: songs must have the tag), **ANY** (middle: songs
need at least one of the ANY tags) and **NO** (bottom: songs with the tag are
left out). An empty fader is dimmed. Tags are put on faders from the "+ tag"
list under them; long-press a fader to free it.

Before this build VoiceOver read "Fader for chill: any" and couldn't change
it: a double-tap always set ONLY, there was no swipe to adjust and no way to
free a fader except a long-press.

### F1. Each fader is one adjustable item · built · auto
- [ ] Turn on VoiceOver, open Mix with a few tags on faders, swipe to the first
  fader. It says: "chill, Any. 12 songs match, adjustable", then the hint
  "Double-tap to step through only, any and never."
- [ ] The tag name is read in full even when it's cut off on screen.
- [ ] The knob letters (ONLY/ANY/NO) and the tag text under the fader are not
  read as separate items.

### F2. Swipe up / down moves the knob · built · auto
- [ ] On an ANY fader, swipe up: the knob moves to ONLY and VoiceOver says
  "Only. 8 songs match" (with the new count).
- [ ] Swipe up again at ONLY: nothing changes (it doesn't wrap round).
- [ ] Swipe down twice: "Any. …", then "Never. …". Swipe down at NO: nothing
  changes.
- [ ] The count VoiceOver says matches the number on the results card.

### F3. Double-tap steps through the positions · built · auto
- [ ] Double-tap a fader on ANY: it goes to ONLY. Again: NEVER. Again: ANY
  (the same order as tapping the tag in the sentence).
- [ ] Each double-tap says the new position and count.

### F4. Actions rotor · built · auto
- [ ] On a fader, turn the rotor to Actions. Swipe down lists: "Set to only",
  "Set to any", "Set to never", "Remove from the mix". Each one works when
  double-tapped.
- [ ] The action for the position it's already on still works (does nothing
  harmful).

### F5. Freeing a fader · built · auto
- [ ] "Remove from the mix" (F4) frees the fader. VoiceOver says "chill
  removed from the mix." The fader now reads "Empty fader 2" and "+ chill" is
  back in the list below.
- [ ] Double-tap and hold on a fader also frees it.
- [ ] Without VoiceOver, long-press still frees it (unchanged).

### F6. Empty faders · built · auto
- [ ] An empty fader says "Empty fader 4" with the hint "Add a tag from the list
  below." It is not adjustable and double-tap does nothing.
- [ ] With every fader empty, all six read "Empty fader 1" … "Empty fader 6".

### F7. Putting a tag on a fader · built · auto
- [ ] In the list under the faders, an item says "chill, button" with the hint
  "Puts this tag on a free fader." (On screen it's "+ chill".)
- [ ] Double-tap it: VoiceOver says "chill is on fader 3, set to any."
- [ ] With all six faders full, double-tap another tag: the message "All 6
  faders are in use. Long-press one to free it." is read out.
- [ ] Pinned tags (Settings → Pinned tags) show as big buttons above the
  chips. They read the same: "drive, button", hint "Puts this tag on a free
  fader". At 135% text and above they're two to a row and grow taller.

### F8. Reading order · built
- [ ] In portrait, swiping right from the Mix heading goes: Reset, fader 1 …
  fader 6, the sentence, the results, the hint line, then the "+ tag" list.
- [ ] In landscape: Mix heading, Reset, faders, hint, "+ tag" list, then the
  sentence and results on the right.

### F9. Touch · built
- [ ] Tapping anywhere in a fader's column (not just on the narrow track) in
  the top, middle or bottom third sets ONLY / ANY / NO.
- [ ] Dragging the knob still works, and a light tick is felt each time it
  lands on a new position.

### F10. Keyboard · built · auto
- [ ] Tab reaches each patched fader in turn; a clay ring shows which one has
  focus.
- [ ] ↑ moves toward ONLY, ↓ toward NO; Enter or Space steps through like a
  tap; Delete or Backspace frees the fader.
- [ ] Empty faders are skipped by Tab.

### F11. Larger text · built · auto
- [ ] At 135% text and above, the faders wrap into two rows of three, and tag
  names get up to two lines under each fader.
- [ ] At 200%, the knob letters still fit inside the knob (they stop growing
  past 120%), and nothing overlaps.
- [ ] At the largest size, the Mix tab scrolls and nothing is cut off except
  long tag names, which end in "…" (VoiceOver still reads them in full).

### F12. Contrast · built · decide
- [ ] With Increase Contrast on (light and dark), knob letters are easy to
  read, the ANY knob stands out from its track, and each track has an outline.
- [ ] Default light theme: see D1 (knob letters are 2.6:1 to 3.8:1 today).

### F13. Not colour alone · as-is
- [ ] With Settings → Accessibility → Display & Text Size → Color Filters →
  Grayscale, you can still tell ONLY / ANY / NO apart (knob position and the
  word on the knob).

### F14. Reduce Motion · built · auto
- [ ] With Reduce Motion on, the knob jumps to its new spot instead of sliding.

### F15. Voice Control and Switch Control · built
- [ ] Voice Control, "Show names": each fader shows its tag name. Saying "Tap
  chill" steps it through like a tap.
- [ ] Switch Control: the scan reaches each fader; its menu offers Increment
  and Decrement (or Adjust), which move the knob.

---

## 2. Mix sentence and results

### M1. The sentence is read as one line · built · auto
- [ ] VoiceOver reads the sentence in one go, e.g. "Play songs tagged chill
  and any of rain or pop but never drive." It is not broken into pieces, and
  the tag chips inside it are not separate stops (the faders do the same job).
- [ ] With nothing on the faders it says "Play every song." With only NO
  faders: "Play every song except ones tagged drive or gym."

### M2. Results card · built · auto
- [ ] The count reads "12 songs match, button" with the hint "Shows the
  songs." Double-tap opens the list; after that the hint is "Hides the songs".
- [ ] One song reads "1 song matches" (on screen too).
- [ ] "Play all" is a button; with 0 matches it's read as dimmed.
- [ ] Once a fader has a tag, "Save" is a button between the count and Play
  all. In landscape, or at large text, Save and Play all sit under the count
  instead of squeezing it.
- [ ] Each song in the open list is one item: "Midnight City. Tags: drive,
  gym" with the hint "Plays the mix from this song". The playing one starts
  with "Now playing:".

### M3. Header · built · auto
- [ ] "Mix" is a heading (rotor → Headings finds it).
- [ ] "Reset" is a button with the hint "Frees all six faders". It's dimmed
  when no fader has a tag.

---

## 3. Player

### P1. Opening the Player from the dock · built
- [ ] Double-tap the dock: the Player opens and VoiceOver moves into it (it
  doesn't stay on the dock or read the Library behind it).
- [ ] While the Player is open, swiping through never reaches Library songs or
  the dock behind it. The tab bar is still reachable.

### P2. Header · built · auto
- [ ] Reads "Now playing, 3 of 18" (plus ", shuffled" when on), as a heading.
  It isn't spelled out letter by letter.

### P3. Closing · built
- [ ] The close button reads "Close player".
- [ ] A two-finger scrub (Z) also closes the Player when it was opened from the
  dock.

### P4. Title and artist · built
- [ ] The title is read in full even when it's cut off at two lines, as a
  button with the hint "Shows the whole title". The sheet that opens reads
  the full title and artist.
- [ ] The artist is read in full even while it's drifting.

### P5. Seek bar · built · auto
- [ ] Reads "Playback position, 1:23 of 3:45, adjustable".
- [ ] Swipe up skips ahead 10 seconds, swipe down goes back 10 seconds;
  VoiceOver says the new time.
- [ ] The two time labels under it aren't separate stops.

### P6. Transport · built · auto
- [ ] "Previous, button", "Play, button" / "Pause, button", "Next, button".
- [ ] On the first song Previous is read as dimmed; on the last song Next is.
- [ ] After double-tapping Play, the same item now says "Pause".

### P7. Shuffle and repeat · built · auto
- [ ] Shuffle reads "Shuffle, switch button, off"; double-tap turns it on and
  VoiceOver says "on".
- [ ] Repeat reads "Repeat, Off, button"; each double-tap reads the next value:
  "All songs", "This song", "Off".
- [ ] With Apple Music songs in the queue, Shuffle and Repeat are dimmed and
  read "Not available while Apple Music songs are in the queue". (A queue
  with Apple Music songs plays in list order.)
- [ ] The status line under the transport ("Shuffle on · Repeating the queue")
  is read when you reach it.

### P8. Tags card · built · auto
- [ ] "Tags" is a heading; "2 on this song" is read.
- [ ] Each tag reads its name, then a button "Remove chill".
- [ ] After removing, the "Removed "chill"" message with Undo is read, and
  Undo can be reached and works.
- [ ] "Add tag, button" opens the sheet.

### P9. Add-a-tag sheet · built
- [ ] VoiceOver moves into the sheet. Its first item is "Add a tag".
- [ ] "New tag, button" opens a text field read as "New tag, e.g.
  family-road-trip, text field". Typing and Return adds the tag.
- [ ] Each existing tag in the list is a button.
- [ ] A two-finger scrub closes the sheet without adding anything.

### P10. Disc · built
- [ ] The spinning disc is never a VoiceOver stop.

---

## 4. Tag tab

### T1. Header · built · auto
- [ ] Reads "Tagging, 3 of 18" as a heading, then the title, the artist and
  "2 on this song".

### T2. Tag tiles · built · auto
- [ ] Each tile is one item: "chill, 12 songs, switch button, off" (or "on"
  when the playing song has it).
- [ ] Double-tap toggles it; VoiceOver says the new state; a tick is felt.
- [ ] Tiles stay at least 72 pt tall and half the screen wide (well over 44 pt).

### T3. New tag · built · auto
- [ ] "New tag, button". Double-tap turns it into a field read as "New tag…,
  text field"; Return adds the tag to the playing song.

### T4. Divider and transport · built
- [ ] "All other tags · most used" (or "A–Z") is read between pinned and other
  tags.
- [ ] The dark transport card's seek bar and buttons behave as P5 and P6.

---

## 5. Library

### L1. Header · built · auto
- [ ] "Library" is a heading. Then "Search, button", "Settings, button" and
  "Add, button" with the hint "Adds a music folder".
- [ ] "8 songs · 5 tags" is read, then "Shuffle, button" with the hint "Plays
  the whole library in random order".
- [ ] With Apple Music connected and files on the phone: "On this phone · 12"
  and "Apple Music · 30" read as two buttons with "selected" on the current
  one, then the line about where tags are kept. At large text the labels
  wrap instead of overflowing.

### L2. Song rows · built · auto
- [ ] Each song is one item: "Holocene, Bon Iver. Tags: chill, rain", button,
  hint "Plays this song". An Apple Music song adds "Apple Music" after the
  artist.
- [ ] The playing song starts with "Now playing:" and its hint is "Pauses";
  when paused it starts with "Paused:" and the hint is "Resumes".
- [ ] A song with no tags or no artist reads naturally (no "Tags:" with nothing
  after it).

### L3. Search · built · auto
- [ ] The search field reads "Songs, artists or tags, text field" (its
  placeholder; Flutter gives a field with only a placeholder that as its name).
- [ ] After you stop typing, VoiceOver says how many songs were found: "3
  songs found" / "No songs found".
- [ ] "Cancel" closes search.

### L4. Loading and empty states · built
- [ ] While a folder loads, the placeholder rows read "Loading songs" once
  (not seven blank rows). "Reading your music folder… 12 of 400" is read when
  reached.
- [ ] The empty library reads its heading and text; the disc picture is
  skipped.

---

## 6. Tabs, dock and layouts

### N1. Tab bar · built · auto
- [ ] Each tab reads its name, "selected" on the current one, and is a tab or
  button. Double-tap switches.

### N2. Dock (mini player) · built · auto
- [ ] The song part of the dock is one item: "Now playing: Holocene, Bon
  Iver", button, hint "Opens the player". The ticking time isn't read.
- [ ] Rotor → Actions on it offers "Next song" and "Previous song" (the swipe
  gesture sighted users have).
- [ ] The dock's play button reads "Play" / "Pause"; Previous and Next are
  separate buttons, dimmed at the ends of the queue.
- [ ] Dock Previous and Next are at least 44 pt.

### N3. Landscape and iPad layouts · built
- [ ] iPhone landscape: the tab rail reads like the tab bar. On Library, the
  side panel reads "Open player" with the song, then its seek bar and
  transport.
- [ ] iPad-sized layouts (Linux window wider than 1000): the sidebar items read
  "Library", "Tag", "Mix", "Settings" with "selected" on the current one; "Tap
  to open the Player" card is one button.
- [ ] Rotating with VoiceOver on doesn't strand the focus on something that's
  gone.

---

## 7. Settings and Pinned tags

### S1. Settings page · built · auto
- [ ] "Back, button" then "Settings" heading; section headings "Appearance",
  "Music folders", "Apple Music" and "Tagging and mixes" are headings.
- [ ] Each link row (Apple Music, Pinned tags, Suggested tags, Saved mixes,
  Siri & Shortcuts) is one button: its name, then "New" if it has the badge,
  then its summary, e.g. "Pinned tags, 2 pinned · chill, rain, button".
- [ ] Theme choices read "System theme", "Light theme", "Dark theme", buttons,
  with "selected" on the current one. (as-is)
- [ ] "Disc colour from album art" is one item: its name, "switch button", on
  or off, and the line under it as the hint. Double-tap anywhere on the row
  flips it. (Before this build the switch was read with no name.)
- [ ] New: "Stronger contrast" switch, same kind of row (see C1).
- [ ] At large text the theme names wrap under their previews instead of
  being cut off.
- [ ] Each folder reads "Music, 240 songs" (or "Scanning…"); its remove button
  reads "Remove folder Music".
- [ ] "Add folders, button".

### S2. Pinned tags page · built · auto
- [ ] Each pinned row reads "1, chill, 12 songs", then buttons "Move chill up",
  "Move chill down", "Unpin chill", "Delete chill from all songs". Move up is
  dimmed on the first, Move down on the last.
- [ ] Unpinned rows: "Pin chill", "Delete chill from all songs". Pin is dimmed
  when 12 are pinned.
- [ ] The sort toggle reads "A to Z" and "Most used", with "selected" on the
  current one.

### S3. Dialogs · built
- [ ] "Delete chill?" and "Remove this folder?" dialogs: VoiceOver lands on the
  title first, can't leave the dialog by swiping, and Cancel / the action are
  buttons. A two-finger scrub cancels.

---

## 8. Text size

### X1. 200% on every screen · auto
- [ ] Set Larger Text to about 200% (the fourth accessibility step). Visit
  Library, Player, Tag, Mix, Settings, Pinned tags, the Add-a-tag sheet and
  a dialog, in portrait and landscape. Nothing overlaps; text is cut only with
  "…", and the full text is reachable (tap the Player title, VoiceOver).
- [ ] The tab bar, rail, dock and tag tiles grow with the text. (as-is)

### X2. The largest size · built · auto
- [ ] At the largest size (AX5), every screen still scrolls to every control.
  Note anything that's cut off.
- [ ] Library at 150% and above: Search, Settings and Add move under the
  "Library" title instead of squeezing it. The top part (title, counts,
  Shuffle) never takes more than half the screen; it scrolls on its own and
  the song list keeps the rest.
- [ ] With a song playing, the dock grows with the text (two-line title).
  Scroll Library and Mix to the very bottom: the last song and the last "+ tag"
  chip come out fully above the dock. (Before this build the space under the
  lists stayed 98 pt, so at 200% the last rows stayed hidden under the dock.)
- [ ] Tag tiles: the song count stays on one line and ends in "…" if needed;
  VoiceOver reads it in full.
- [ ] "+ Add tag", "Shuffle", "Add folders" and the Add-a-tag sheet rows grow
  taller instead of cutting their text.

### X3. Bold Text · built
- [ ] With Bold Text on, body text gets bolder. (The heading font has one
  weight, so headings look the same; that's expected.)

---

## 9. Contrast, colour and motion

### C1. Increase Contrast · built · auto
- [ ] Turn on Settings → Accessibility → Display & Text Size → Increase
  Contrast. In light and dark the app switches to a stronger palette: darker
  clay and sage fills behind light text, darker grey text, stronger dividers,
  outlines on tag tiles, fader tracks and seek bars.
- [ ] Settings → Appearance → "Stronger contrast" turns the same palette on
  without the system setting. It reads "Stronger contrast, switch button".
  The note under it says it's also on whenever Increase Contrast is on.
- [ ] Every screen is still readable and nothing looks broken (check the dark
  dock card, the Tag tab transport, applied tag tiles, Play all, the theme
  previews).

### C2. Dark interface · as-is
- [ ] With the theme on System, switching iOS to Dark switches the app.

### C3. Not colour alone · built
- [ ] Grayscale filter on: applied tag tiles have a tick; the playing song in
  Library shows a pause icon and is read as "Now playing"; the selected theme
  has a tick; shuffle/repeat on have a filled circle; the selected sort is
  filled.
- [ ] The playing-but-paused song in Library: the row is tinted and its button
  is filled. (In greyscale the fill still shows as darker.)

### C4. Reduce Motion · built · auto
With Reduce Motion on:
- [ ] Switching tabs fades without sliding.
- [ ] The Player opens and closes from the dock without sliding up (a quick
  fade or a cut).
- [ ] Song titles on the Player and dock change without sliding sideways.
- [ ] Play/pause icons swap without spinning.
- [ ] The disc doesn't spin (as-is), the artist line doesn't drift and ends
  in "…" instead (built), the loading rows don't pulse (as-is), the launch disc
  doesn't turn (as-is).
- [ ] Fader knobs jump (F14).

### C5. Smart Invert · limit
- [ ] Note what happens with Smart Invert. Flutter draws the whole app as one
  picture, so iOS inverts all of it, including the dark theme. People who
  want dark should use the Dark theme (C2).

---

## 10. Keyboard

Test on the Linux build (`flutter run -d linux`) or with a Bluetooth keyboard
on the iPhone (first with Full Keyboard Access off, then on).

### K1. Reach and see everything · built
- [ ] Tab moves through every control on each screen in reading order;
  Shift-Tab goes back. Every focused control shows a clear clay ring or tint.
- [ ] Custom controls are reachable: faders, seek bars, tag tiles, the dock's
  song, the results count, theme choices, the Player title.

### K2. Shortcuts · built · auto
- [ ] Space plays / pauses when nothing has keyboard focus. When a button,
  tile or fader has focus, Space works that control instead (so Space on a
  focused button doesn't also pause the music), and in a text field it types a
  space.
- [ ] Escape closes the Player when it was opened from the dock, and closes
  sheets and dialogs.
- [ ] On a focused seek bar, → and ← skip 10 seconds.
- [ ] Faders: see F10.
- [ ] Enter or Space activates buttons, tiles, rows and tabs.

---

## 11. Voice Control and Switch Control

### V1. Voice Control · built
- [ ] Say "Show names": every control has a name, and it matches what's on
  screen (icon buttons show "Search", "Settings", "Previous", "Next", "Play",
  "Close player"…).
- [ ] These work: "Tap Add", "Tap Shuffle", "Tap Play all", "Tap Next", "Tap
  Mix", "Tap chill" (on the Tag tab it toggles the tile).
- [ ] "Show numbers" then "Tap 7" works on the faders.

### V2. Switch Control · built
- [ ] Auto-scanning reaches every control on each tab, including faders and
  the seek bar, and their menus offer Increment / Decrement.

---

## 12. Outside the app

### O1. Lock screen and Control Center · as-is
- [ ] With VoiceOver on, the lock screen player reads the song title and
  artist, and Play / Pause / Next / Previous work.
- [ ] Bluetooth headphone buttons still play / pause and skip.

---

## 13. Android TalkBack (when there's an Android device)

TalkBack uses the same labels. Gestures: swipe right / left to move, double-tap
to activate, swipe up then down (or volume keys) to adjust a slider, three-
finger tap or swipe up-then-right for the actions menu.
- [ ] A1. Faders: F1 to F7 with TalkBack. Adjust with the volume keys.
- [ ] A2. Seek bar adjusts by 10 seconds.
- [ ] A3. The dock's actions menu has Next song / Previous song.
- [ ] A4. Tag tiles read as switches with on / off.
- [ ] A5. Snackbars (Undo, faders full) are read out.
- [ ] A6. Font size and display size at the largest: nothing overlaps.
- [ ] A7. Settings → Accessibility → High contrast text: no worse than normal.
- [ ] A8. Remove animations: same as C4.

---

## 14. Automated checks

`flutter test test/accessibility_test.dart` covers the items tagged **auto**:
- Every tappable item on every tab has a label (Flutter's
  `labeledTapTargetGuideline`), at phone, landscape and iPad sizes.
- No tap target under 24 × 24 pt anywhere; faders, transport, tabs, tag tiles
  and dock buttons at least 44 × 44 pt.
- Text contrast meets 4.5:1 in dark and in both Increase Contrast palettes
  (Flutter's `textContrastGuideline`), and a table check of the palette pairs.
- Fader semantics: label, value with the count, swipe up / down, double-tap
  order, the four actions, empty faders, announcements.
- Seek bar ±10 s, dock label and actions, tab selection, song rows, tag tiles
  as switches, repeat / shuffle values, the sentence as one line.
- Keyboard: fader arrows, Space for play / pause, seek arrows.
- Reduce Motion: the Player opens without sliding; fader knobs jump.
- Larger text, at 200% and 310% (about AX5): Player, Tag, Mix (with two
  faders patched) and Library build with no overflow; Settings, Pinned tags
  and the Add-a-tag sheet too; Library and Mix leave enough space under their
  lists to scroll the last row clear of the dock. Mix wraps the faders at 200%
  (plus the existing every-tab layout tests at 200%).
- Settings: both switch rows are named switches with a tap action; toggling
  Stronger contrast switches the palette; Pinned tags buttons are named and
  dimmed at the ends.
- Contrast: the Increase Contrast setting and the in-app switch both pick the
  stronger palette; the default-light fixes in D1 hold.

- 1.1.0 additions at 100%, 200% and 310%: the On this phone / Apple Music
  switch, pinned-tag buttons on Mix (label, hint, announcement) and Save,
  with no overflow and every tap target labelled.

Last run (2026-12-16, merged into 1.1.0): all 83 tests pass (1 skipped,
pre-existing).

---

## 15. Screens added in 1.1.0 · as-is

These came with 1.1.0 and didn't get their own pass in this build. They use
standard Flutter controls, which VoiceOver reads by their text. Check them
and note anything unnamed, out of order or cut off at 200% text; failures
here become the next round.
- [ ] Q1. First-run setup (5 steps; replay from Library's empty state, "How
  does tagging work?"). Each step's title is read first; Next / Skip are
  buttons.
- [ ] Q2. Ask for a mix (Mix tab): the field and its button have names; the
  "Requires Apple Intelligence…" note is read when it's greyed out; after a
  mix is applied, Undo can be reached.
- [ ] Q3. Suggested tags card on the Tag tab: "Finding tags…" steps are read;
  each suggestion says whether it's ticked; Accept works.
- [ ] Q4. Settings → Suggested tags: each song's chips say ticked or not;
  "Accept all" is a button.
- [ ] Q5. Settings → Apple Music: Connect / status read; the playlists list
  reads each name.
- [ ] Q6. Settings → Saved mixes: each mix reads its name and faders; play
  and delete are named buttons. The Save mix sheet's field has a name.
- [ ] Q7. Settings → Siri & Shortcuts: each phrase is read; buttons named.
- [ ] Q8. Apple Music songs: the "Apple Music" mark on the Player is read
  with the artist; the Tags heading reads "Tags · Kept in iCloud".

---

## Decisions for you

### D1. Default light theme contrast
Cream text on the clay, sage and grey fills is below 4.5:1 in the default
light theme. Dark theme passes everything, and Increase Contrast fixes light
(Apple accepts that for the Sufficient Contrast label).

| Where | Now | Needs |
|---|---|---|
| Buttons ("Play all", "+ Add"), cream on clay | 3.0:1 | 4.5:1 |
| Applied tag tiles and tag pills, cream on sage | 3.8:1 | 4.5:1 |
| Fader knob ANY, cream on grey | 2.6:1 | 4.5:1 |
| Fader knob NO, cream on clay | 3.3:1 | 4.5:1 |
| "every song" in the Mix sentence | 2.4:1 | 4.5:1 |
| "+ tag" chips, clay on cream | 3.0:1 | 4.5:1 |

Fixed by default in this build, because they barely change the look: tab
labels and text-field hints (3.6 → 5.5), "every song" (2.4 → 5.5) and the
"+ tag" chips (3.0 → 5.7), using the next darker shade.

Options for the rest:
- **A (built, recommended for now):** keep the brand fills by default; the
  stronger palette comes on with Increase Contrast or the in-app switch.
- **B:** dark ink text on clay buttons (4.6:1). Passes for clay, not for sage
  (3.9:1).
- **C:** one shade deeper fills by default (clay 700, sage 700, grey 700).
  Passes everywhere; the app looks darker and browner.

### D2. Small inline targets
Main controls are 44 pt or more. These stay smaller so the design keeps its
size, and all meet the 24 pt minimum: the × on tag pills (hit area grown from
26 to 34 × 34 pt), the "+ tag" chips on Mix (28 → at least 34 pt tall), the
A–Z / Most used toggle (32 → at least 36 pt), "+ Add tag" and "Shuffle" pills
(at least 34 pt; they now grow with the text instead of a fixed height). Say
if you want them all at 44 pt.

### D3. Match count in the fader's value
Each fader says the match count after its position ("Only. 8 songs match"),
so you hear the result of each move without leaving the fader. It also means
every fader repeats the count when you swipe across them. Say if you'd rather
hear only the position.

---

## App Store Accessibility Nutrition Labels

Declared per device in App Store Connect → the app → Accessibility. Claim a
label only when all common tasks (add music, play, tag, mix) pass with it.
Criteria: [Overview](https://developer.apple.com/help/app-store-connect/manage-app-accessibility/overview-of-accessibility-nutrition-labels/),
[Sufficient Contrast](https://developer.apple.com/help/app-store-connect/manage-app-accessibility/sufficient-contrast-evaluation-criteria/),
[Larger Text](https://developer.apple.com/help/app-store-connect/manage-app-accessibility/larger-text-evaluation-criteria/).

| Label | Claim it when | Sections |
|---|---|---|
| VoiceOver | Every check in 1–7 passes with VoiceOver | 1–7 |
| Voice Control | V1 passes on every tab | 11 |
| Larger Text | X1 passes (200%, no overlap) | 8 |
| Dark Interface | C2 passes | 9 |
| Differentiate Without Color Alone | F13 and C3 pass | 1, 9 |
| Sufficient Contrast | C1 passes (Increase Contrast counts) | 9 |
| Reduced Motion | C4 passes | 9 |
| Captions, Audio Descriptions | Not applicable: the app has no video | |

The folder picker and the lock screen are Apple's own screens, so they don't
count against the app.

## What Flutter can't do (limits)

- **Large Content Viewer** (long-press a tab at huge text sizes to see it
  bigger): not available in Flutter. The tab bar grows with the text instead.
- **Button Shapes** and **Differentiate Without Color** settings: Flutter can't
  read them. The app doesn't rely on colour alone anyway (C3).
- **Smart Invert**: inverts the whole app (C5).
- **Voice Control alternative names**: each control has one name.
- **Full Keyboard Access**: iOS runs its own focus system over Flutter's items;
  plain keyboard input (FKA off) uses the app's own focus ring. Test both (K1).
- **Announcements on iOS** can be cut short if VoiceOver is already speaking;
  F5, F7 and L3 check that they're heard.
