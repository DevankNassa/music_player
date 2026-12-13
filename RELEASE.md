# Store release checklist

Tracks getting the app onto the Apple App Store and Google Play. Tick items
off (`[x]`) as they're done.

IDs (permanent once published, never shown to users):
- Android application ID: `com.devanknassa.insta_playlist`
- iOS bundle ID: `com.devanknassa.instantPlaylist`

---

## 1. Accounts (start now, verification takes days)

- [x] **Apple Developer Program**: enroll as an individual at
      https://developer.apple.com/programs/ ($99/year, Apple ID with 2FA).
      Approval usually takes 1–2 days.
- [ ] **Google Play Console**: create a *personal* account at
      https://play.google.com/console ($25 once) and complete ID verification.
- [ ] **Find 12+ Android testers.** New personal Play accounts must run a
      closed test with at least 12 opted-in testers for 14 days in a row
      before they can publish to production. Collect their Gmail addresses.

## 2. Code changes for store compliance

Done:
- [x] Android: drop "All files access" (`MANAGE_EXTERNAL_STORAGE`). Play
      only allows it for file managers, backup apps and similar. Music
      folders are now picked with the system folder picker and kept with a
      persisted grant, and tags are written back through that grant
      (`MusicFolderAccess` in `MainActivity.kt`).
- [x] Android: folders picked earlier are restored on launch, like iOS.
- [x] Android: "+ Add" is folder-only, like iOS. Individually picked
      songs are cache copies on Android, so tags never reached the originals.
- [x] Android: rebuild `libaudiotags.so` with 16 KB page alignment, which
      Play requires for apps targeting Android 15+
      (`third_party/audiotags/build-android.sh`).
- [x] iOS: `ITSAppUsesNonExemptEncryption = false` (skips the export
      compliance question on every upload).
- [x] iOS: iPhone-only (`TARGETED_DEVICE_FAMILY = 1`), so no iPad
      screenshots or iPad review.
- [x] iOS: privacy manifest `ios/Runner/PrivacyInfo.xcprivacy` (no
      tracking, no data collected, UserDefaults reason `CA92.1`).
- [x] iOS: signed build + TestFlight upload workflow
      (`.github/workflows/ios-release.yml`).
- [x] Privacy policy page: `docs/privacy-policy.md`.

- [x] **App name: Instant Playlist.** Replaces "Insta Playlist", since
      "Insta" is a Meta trademark and Apple rejects names that imitate
      another brand (guideline 5.2). Internal IDs above keep the old spelling,
      which is fine since users never see them.
- [x] **App icon.** The "disc + tag" mock (`assets/icon/app_icon.svg`),
      rendered for every platform by `scripts/generate_icons.py`. The
      1024×1024 iOS icon has no transparency, as Apple requires.

## 3. Privacy policy hosting

- [x] Hosted on the portfolio site (repo `DevankNassa/portfolio`, file
      `instant-playlist/privacy.html`, HTTPS enforced):
      https://www.devank.dev/instant-playlist/privacy.html
      (this URL goes in both store listings). `docs/privacy-policy.md` here
      is the source text; keep the two in sync.

## 4. Android: Google Play

Build:
- [ ] Back up `android/app/insta-playlist-release.keystore` **and**
      `android/key.properties` somewhere off this machine (password manager /
      encrypted drive). With Play App Signing this is the *upload* key, which
      can be reset if lost, but that takes a support request.
- [ ] Bump `version:` in `pubspec.yaml` for every upload (the `+N` build
      number must always increase).
- [ ] `flutter build appbundle --release` →
      `build/app/outputs/bundle/release/app-release.aab`

Play Console → Create app (name, default language, App, Free):
- [ ] **App content** section:
  - [ ] Privacy policy URL (step 3)
  - [ ] App access: all functionality available without special access
  - [ ] Ads: no ads
  - [ ] Content rating questionnaire (category: Utility/Productivity or
        Entertainment; answer no to everything)
  - [ ] Target audience: 13+ (choosing under-13 brings in the Families policy)
  - [ ] Data safety: no data collected, no data shared
  - [ ] Foreground service permissions: declare `mediaPlayback`. It's
        used to keep music playing in the background with a media
        notification. Google asks for a short screen recording of this.
  - [ ] Government / financial / health / news: no
- [ ] **Store listing**: name (≤30 chars), short description (≤80), full
      description (≤4000), icon 512×512, feature graphic 1024×500, at least 2
      phone screenshots, category *Music & Audio*, contact email.
- [ ] **Closed testing** → create track → upload the `.aab` → add the 12+
      testers' emails → share the opt-in link with them.
- [ ] Testers keep it installed for **14 days**.
- [ ] Dashboard → *Apply for production* (answers a short questionnaire
      about the test).
- [ ] Production release → upload `.aab` → roll out. First review usually
      takes a few days.

## 5. iOS: App Store (no Mac needed)

Developer portal (https://developer.apple.com/account):
- [x] Identifiers → **+** → App IDs → App → Bundle ID (explicit)
      `com.devanknassa.instantPlaylist`. Capabilities added later: see section 7.
- [x] Create a distribution certificate from Linux:
      ```sh
      mkdir -p ~/ios-signing && cd ~/ios-signing   # keep this folder private
      openssl genrsa -out dist.key 2048
      openssl req -new -key dist.key -out dist.csr \
        -subj "/emailAddress=YOUR_APPLE_ID_EMAIL/CN=Your Name/C=IN"
      ```
      Certificates → **+** → *Apple Distribution* → upload `dist.csr` →
      download `distribution.cer`, then:
      ```sh
      openssl x509 -inform DER -in distribution.cer -out dist.pem
      # -legacy: macOS keychains can't import OpenSSL 3's default .p12 format
      openssl pkcs12 -export -legacy -inkey dist.key -in dist.pem -out dist.p12
      ```
      (Pick a strong export password; it becomes a secret below.)
- [x] Profiles → **+** → Distribution *App Store Connect* → the app ID →
      the certificate → name it e.g. `Instant Playlist App Store` → download.

App Store Connect (https://appstoreconnect.apple.com):
- [x] Users and Access → Integrations → App Store Connect API → Team Keys →
      generate a key with role *App Manager*. Note the **Key ID** and
      **Issuer ID**, and download `AuthKey_<id>.p8` (downloadable only once).
- [x] Apps → **+** New App → iOS, name, language, bundle ID, SKU (any
      string, e.g. `instantplaylist`).
- [x] Add GitHub secrets (from `~/ios-signing`):
      ```sh
      base64 -w0 dist.p12 | gh secret set IOS_DIST_CERT_P12_BASE64
      gh secret set IOS_DIST_CERT_PASSWORD          # paste the .p12 password
      base64 -w0 *.mobileprovision | gh secret set IOS_PROFILE_BASE64
      gh secret set APPSTORE_KEY_ID                 # paste Key ID
      gh secret set APPSTORE_ISSUER_ID              # paste Issuer ID
      gh secret set APPSTORE_PRIVATE_KEY < AuthKey_*.p8
      ```
- [x] `gh workflow run ios-release.yml`. The build then appears in
      App Store Connect → TestFlight after processing (~15–30 min).
- [x] Install it via TestFlight on the iPhone and smoke-test (pick the
      Syncthing folder, play, tag a song, check the tag synced).

Listing and submission:
- [x] App Privacy → *Data Not Collected*.
- [x] Age rating questionnaire (all "none" → 4+).
- [x] Pricing and availability: Free, countries.
- [x] EU Digital Services Act trader status (declare *not a trader* if you
      don't earn money from it; traders must publish an address and phone).
- [x] Pricing: China mainland left out (it needs a Chinese ICP filing number).
- [x] Version page: screenshots in the *iPhone with Dynamic Island (medium
      display)* slot, 1179×2556 (enlarged from iPhone 12 mini shots with
      Lanczos, no AI). Promotional text, description, keywords (≤100 chars),
      category *Music*. Support URL https://www.devank.dev/instant-playlist/,
      privacy URL https://www.devank.dev/instant-playlist/privacy.html.
      Don't mention Android or other apps' names anywhere in the listing.
- [x] Content rights: does not use third-party content.
- [x] Review notes: step-by-step test using the demo songs at
      https://www.devank.dev/instant-playlist/demo-music.zip (12 made-up,
      pre-tagged tones; keep that link working while the app is listed).
- [x] Select the TestFlight build → *Add for Review* → submit. Review
      usually takes 1–3 days. Submitted 1.0 (build 1) on 28 October 2026.

## 6. After launch

- [x] Product page header / search results art (iOS 27+). Header
      is 3840×1646, no transparency. Uploaded and approved in Asset Library
      (11 December 2026), published on the 1.0.1 page on 13 December 2026
      (`store/appstore/header-3840x1646.png`, `search-3840x2560.png`). Only
      iPhones on iOS 27+ show them; older ones still show the screenshots.
- [ ] Every update: bump `version:` in `pubspec.yaml`, build the `.aab`
      for Play, run `ios-release.yml` for iOS (the build number is set
      automatically there).
- [ ] Keep `~/ios-signing` and the Android keystore backed up. The Apple
      distribution certificate expires after 1 year; renew it and update the
      two `IOS_DIST_CERT_*` secrets and the profile.

## 7. Next build: Apple features

For Apple Music (MusicKit), tags in iCloud (CloudKit), Siri and Shortcuts
(App Intents), Ask for a mix (Foundation Models) and suggested tags (Music
Understanding). Plan: `ROADMAP.md`. Set up on 13 December 2026.

Developer portal (https://developer.apple.com/account):
- [x] iCloud container `iCloud.com.devanknassa.instantPlaylist` registered
      (Identifiers → iCloud Containers). Container ids can never be deleted.
- [x] App ID `com.devanknassa.instantPlaylist`: **iCloud** on with
      *Include CloudKit support*, the container above assigned.
- [x] App ID: **MusicKit** on (App Services tab). MusicKit needs no
      entitlement in the app; the developer token comes from the App ID.
- [x] **Siri left off.** That capability is only for SiriKit intents
      (`INIntent`), which the app doesn't use. App Intents and App Shortcuts
      (Siri phrases, Shortcuts app, Action button, the new Siri) work
      without it and without `NSSiriUsageDescription`. Turn it on only if
      SiriKit code is ever added.
- [x] New App Store profile `Instant Playlist App Store MusicKit iCloud`
      (expires 2027/10/28, includes the iCloud container), saved as
      `~/ios-signing/Instant_Playlist_App_Store_MusicKit_iCloud.mobileprovision`.
      Changing the App ID turned the old `Instant Playlist App Store`
      profile *Invalid*; it can be deleted from the portal once the new one
      works.
- [x] **Update the `IOS_PROFILE_BASE64` secret** (done 13 December 2026) (until then
      `ios-release.yml` fails to sign, because the build now asks for iCloud):
      ```sh
      cd ~/ios-signing
      # name the file: *.mobileprovision now matches three profiles
      base64 -w0 Instant_Playlist_App_Store_MusicKit_iCloud.mobileprovision \
        | gh secret set IOS_PROFILE_BASE64
      ```

In the app (`ios/Runner`):
- [x] `NSAppleMusicUsageDescription` in `Info.plist` (shown when the user
      first connects Apple Music).
- [x] `Runner.entitlements` with iCloud → CloudKit and the container,
      set as `CODE_SIGN_ENTITLEMENTS` for Debug, Release and Profile.
      App Store exports always use the *Production* CloudKit environment.
- [x] Checked, nothing to add: background audio (`UIBackgroundModes`
      `audio`) is already on; Foundation Models, the file picker, App
      Intents and a typed Ask for a mix need no permission or entitlement.
- [ ] Push Notifications are not enabled. Only needed if the CloudKit code
      uses subscriptions to hear about changes from other devices right away
      (then turn on Push Notifications on the App ID, add `aps-environment`
      and `remote-notification` background mode, and make a new profile).
      Fetching changes on launch and on pull-to-refresh needs none of that.
- [x] `PrivacyInfo.xcprivacy` checked against the new Swift code (13
      December 2026): the only required-reason API it adds is UserDefaults
      (Siri's tag and mix names), already declared. CloudKit, MusicKit,
      Foundation Models and Music Understanding aren't on the list.
- [x] Minimum iOS stays 15.0 (decided 13 December 2026). Each feature
      checks for itself: MusicKit playback (`ApplicationMusicPlayer`) iOS
      15+, queue editing better from iOS 16; App Intents iOS 16+; Foundation
      Models iOS 26+ on Apple Intelligence iPhones; Music Understanding
      iOS 27+. Swift guards with `#if canImport(...)` and `if #available`.
- [x] Where a feature isn't available it shows greyed out with a short
      label: Ask for a mix ("Requires Apple Intelligence…"), Settings ›
      Suggested tags ("needs iOS 27"), Apple Music ("Needs iOS 16").
- [x] Both iOS workflows switch to the newest Xcode on the runner and
      print its SDKs. First build (1.1.0 build 6, 13 December 2026, run
      49134786900): `macos-latest` had only **Xcode 26.6 / iOS 26.5 SDK**,
      so Ask for a mix is in, but Music Understanding builds as
      unavailable (Settings › Suggested tags says it needs iOS 27; the Tag
      tab still suggests from Apple Intelligence).
- [x] ITMS-90725 (Apple's email about build 6: iOS 27 SDK required for
      uploads from April 2027): both iOS workflows now run on GitHub's
      `xcode-27` runner (Xcode 27.x, iOS 27 SDK; `macos-latest` only has
      Xcode 26). This also turns Music Understanding on.

Built in version 1.1.0 (13 December 2026, from the design canvas):
- Swift: `AppleMusicBridge.swift` (MusicKit library, playlists,
  `ApplicationMusicPlayer`), `CloudTags.swift` (CloudKit), `Intelligence.swift`
  (Foundation Models, Music Understanding), `AppIntents.swift` (Siri, App
  Shortcuts, `SiriBridge` to Dart). None of it could be compiled locally;
  the GitHub Actions build is the first compile.
- Dart: first-run setup (5 steps), Settings › Apple Music / Suggested tags /
  Saved mixes / Siri & Shortcuts, Library split into On this phone and Apple
  Music, Apple Music mark on the Player and dock, Ask for a mix and Save on
  the Mix tab, suggested tags on the Tag tab.
- Siri's play intents open the app (`openAppWhenRun`), because playback
  runs in Flutter. "Tag this song" doesn't, as the app is already running
  while music plays. If that proves unreliable, open the app there too.

Test on a device (TestFlight build):
- [ ] Apple Music permission prompt shows the new text; the app still works
      fully if the user says no or has no subscription.
- [ ] Tags sync between two devices on the same Apple ID through CloudKit,
      and come back after deleting and reinstalling.
- [ ] Sideloaded builds (Plume Impactor, free Apple ID) can't get iCloud;
      check the app still opens and falls back to local-only tags.
- [ ] Music Understanding: whether it asks for any permission (Apple's docs
      mention none), how fast it is on the iPhone 17, and whether it
      can analyse Apple Music songs at all. They're DRM-protected and can't
      be opened as an `AVAsset`, so probably only local files.
- [ ] Ask for a mix and Foundation Models tag suggestions on the
      iPhone 17 (Apple Intelligence on), and the "Requires Apple
      Intelligence" label when Apple Intelligence is turned off in Settings.
- [ ] App Shortcuts appear in the Shortcuts app and respond to Siri phrases
      with Siri still off on the App ID: "Play road trip in Instant
      Playlist" (saved mix), "Play chill songs in Instant Playlist" (tag),
      "Tag this song in Instant Playlist", "Shuffle Instant Playlist".
- [ ] A queue mixing files and Apple Music songs: playback passes from one
      to the other, and the lock screen and Control Center controls follow
      it (`audio_service` and `ApplicationMusicPlayer` both claim them).
- [ ] First-run setup shows once on a fresh install, then never again.

Before submitting:
- [ ] CloudKit Console (https://icloud.developer.apple.com): **deploy the
      schema from Development to Production** before testing iCloud sync in
      TestFlight. TestFlight and App Store builds use *Production*, and
      Production can't create record types itself. With no Mac for debug
      builds, create them by hand in the Development schema, then *Deploy
      Schema Changes*. What `CloudTags.swift` uses (private database,
      custom zone `Tags`, which the app creates itself):
      - Record type **`SongTags`**, fields: `key` String, `tags` String
        (List), `modified` Date/Time.
      - Indexes: `recordName` Queryable (lets the Console browse records).
        The app reads with zone changes, so it needs no other index.
      Until this is deployed, tags on Apple Music songs still save on the
      phone, and the Apple Music page shows the iCloud error.
- [x] App Store Connect → App Privacy: confirm *Data Not Collected* still
      holds (checked 13 December 2026, no change needed). Tags in the user's *private* CloudKit database and Apple Music
      access through MusicKit stay with Apple and the user, not the
      developer, so they shouldn't count as collected. Re-read Apple's
      definitions before answering.
- [x] Privacy policy: Apple Music, iCloud and on-device sections added to
      `docs/privacy-policy.md` (13 December 2026).
- [ ] Copy them to the hosted page (`DevankNassa/portfolio`,
      `instant-playlist/privacy.html`) when the version with these
      features is released, not before.
- [ ] Re-run the age rating questionnaire (App Information → Age Ratings;
      only editable once the new version is in *Prepare for Submission*).
      Two new questions are still unanswered: *Shared Location* → No, and
      the Dating one → No. Required by 15 January 2027 anyway. Apple Music can play explicit
      songs, but the user's own subscription and Screen Time limits apply.
- [ ] App Review notes: Apple Music is optional and needs the reviewer's
      own subscription; the app works fully with local files (demo songs
      link above); Ask for a mix only shows on Apple Intelligence iPhones
      (iPhone 15 Pro and later) with Apple Intelligence on.
- [ ] Apple Music identity guidelines: use the official "Apple Music" badge
      or wording where the Library and Player show Apple Music songs, and
      don't change the mark.
- [x] Export compliance: no change. `ITSAppUsesNonExemptEncryption = false`
      still holds; CloudKit and MusicKit use Apple's own encryption.
