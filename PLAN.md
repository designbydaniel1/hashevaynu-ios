# Hashevaynu iOS app: build plan

The design lives in the claude.ai design canvas, and the working preview is the
`-hashevaynu-prototype` site. The app should match the preview.

## 1. Get it building (no Mac needed)
- GitHub Actions job on a macOS runner with Xcode 26: XcodeGen, then build for the Simulator.
- Fix build errors until it builds cleanly.
- Run in the iPhone Simulator and screenshot each screen to compare with the preview.

## 2. Match the preview
- Tabs: Shiurim, Daf, Series, Saved, More. Liquid Glass tab bar, label only on the selected tab.
- Shiurim (home): announcement tile (dismissible), Latest shiur card (newest upload, any playlist),
  Continue listening, Playlists, Latest shiurim. Real SoundCloud covers everywhere.
- Daf: Today's Daf, Daf map list, masechta map.
- Series: Featured, sections, By speaker, speaker pages with bios and sefarim.
- Player: cover art, scrubber, 15/30 skip, Save / Share / Speed / Download in one row.
  Mini player shows the shiur title only.
- Search: All / Shiurim / Playlists.
- More: announcement tile (no X), Support Hashevaynu tile opening the Donate page,
  WhatsApp groups, Contact, Follow (plain rows, no icons). Settings hidden until Day 2.
  Contact has Directions (144-49 72nd Drive, Flushing): a menu to open Apple Maps or Google Maps
  (Google only if installed).
- Donate page: Zelle (copy email), PayPal, Send a check (payable to Hashevaynu, copy address),
  Sponsor a shiur (Call Rabbi Zak / Email us), tax-deductible note in the footer.
- Look: off-white `#F8F6F1` background, brand blue `#0062E4` (dark mode `#5FA3FF`).

## 3. Data the app reads (already running)
- `data/playlists.json`: SoundCloud playlists and shiurim, synced every 2 hours
  (`sync-playlists.yml`). Each shiur has an exact `uploaded` time.
- `data/announcement.json`: the announcement from hashevaynu.org/push, synced every 2 hours
  (`sync-announcement.yml`).
  - Hidden the day after its date (`showUntil`), or on an `Exp:` date.
  - `cta.action` is `donate` (open the in-app Donate page) or `url` (open the link).
  - X hides that announcement on the phone for good, and the next new one shows again.
  - Tapping the tile opens the full flyer with the call to action pinned at the bottom.

## 4. Apple Developer account and TestFlight
- Owner: enroll in the Apple Developer Program, ideally as an organization (needs a D-U-N-S number).
- App Store Connect API key saved as a GitHub secret, so every build uploads to TestFlight.

## 5. Push notifications with OneSignal
- Owner: free OneSignal account, and an Apple push key (.p8) uploaded to OneSignal.
- App: OneSignal SDK, the existing one-time notification permission prompt, and deep links when a
  notification is tapped:
  - no link: open the app
  - `donate`: Donate page
  - a shiur or playlist: open it
  - a website: open the page
- Sending: OneSignal dashboard, New Push, title and message, optional link, send now or schedule.
- Manual pushes are separate from the once-a-day new-shiur alert and do not count against it.
- App Store privacy form: declare the push service.

## 6. App Store submission
- Screenshots from the Simulator, app description, privacy policy page on hashevaynu.org,
  and a note for App Review that Hashevaynu owns the SoundCloud content.

## Later (Day 2)
- Full notification center (days, times, topics), Daf streak with daily reminder and auto-download,
  smart speed, sleep timer, exact Shabbos times.
- iCloud sync of bookmarks, learned dafim and listening places across a listener's devices
  (newest change wins; downloads stay per device). Needs iCloud turned on for the App ID.
- Transcripts of the shiur audio, to compare with the daf text: scroll the daf along with the
  shiur and search what was said. Try one shiur first (mixed English, Hebrew and Aramaic).
