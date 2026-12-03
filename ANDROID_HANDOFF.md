# Hashevaynu for Android: handoff spec

This is the spec for building the Android version of the Hashevaynu app. The iPhone app
in this repo (`FeedPlayer/`, SwiftUI) is the source of truth. When this doc and the Swift
code disagree, the Swift code wins. Each section names the Swift file to check.

**Goal:** the same app on Android, with the same screens, the same data and the same rules.
It should look at home on Android (Material 3, Jetpack Compose), but the layout, wording,
colours and behaviour should match the iPhone app.

---

## 1. Tech stack

| Concern | Use |
|---|---|
| Language / UI | Kotlin, Jetpack Compose, Material 3 |
| Min SDK | 26 (Android 8). Target the latest SDK. |
| Navigation | Navigation Compose, with a bottom navigation bar of 5 tabs. Each tab keeps its own back stack. |
| Networking | OkHttp (or Ktor) + kotlinx.serialization for JSON. Parse the RSS with `XmlPullParser`. |
| Images | Coil |
| Audio | **Media3**: ExoPlayer + `MediaSessionService`, for background play, the notification, lock-screen and Bluetooth controls |
| Downloads, auto-download, new-shiur check | **WorkManager** |
| Local storage | DataStore (settings, small lists) and files in `filesDir` (downloads, cached JSON). Room isn't needed. |
| State | One ViewModel per store (see §3), exposing `StateFlow`s |

No backend and no accounts. Everything is public data plus on-device state.

---

## 2. Data sources (shared with iOS, don't move them)

The app reads three public URLs. GitHub Actions in **this** repo keep the two JSON files fresh,
so the Android app should live in its own repo and just read these URLs.

| Data | URL | Refreshed by |
|---|---|---|
| SoundCloud RSS feed | `https://feeds.soundcloud.com/users/soundcloud:users:749441560/sounds.rss` | SoundCloud |
| Playlists + every shiur | `https://raw.githubusercontent.com/designbydaniel1/hashevaynu-ios/main/data/playlists.json` | `sync-playlists.yml`, every 6 hours |
| Announcement | `https://raw.githubusercontent.com/designbydaniel1/hashevaynu-ios/main/data/announcement.json` | `sync-announcement.yml`, every 30 minutes |

**Offline first:** cache the last good response of each to a file. Load the cache right away
at launch, then refresh from the network. Never replace the cache with an empty or failed
response. For playlists, ignore a response that has no playlists.

### 2.1 RSS feed (`FeedParser.swift`)
Standard podcast RSS. For each `<item>` that has an `<enclosure url>`:
- `guid` → `<guid>`
- `title` → `<title>` (or "Untitled")
- `summary` → `<itunes:summary>`, falling back to `<description>`
- `pubDate` → `<pubDate>`, format `EEE, dd MMM yyyy HH:mm:ss Z`, locale `en_US_POSIX`
- `duration` → `<itunes:duration>`: "HH:MM:SS", "MM:SS" or plain seconds
- `audioURL` → enclosure url
- `imageURL` → item `<itunes:image href>`, else the channel image
- `link` → `<link>` (the SoundCloud page; this is what Share sends)

The feed is newest first.

### 2.2 `playlists.json` (`PlaylistStore.swift`)
```json
{
  "categories": [{ "id": "machshava", "title": "Machshava & Mussar", "color": "#4C3A8C" }, ...],
  "playlists": [{
    "id": "2321233140", "title": "moonLight of Emuna - R' Dov Elias 5787",
    "category": "machshava", "order": 0, "short": "...", "badge": "ME", "color": "#4C3A8C",
    "link": "https://soundcloud.com/...", "artwork": "https://i1.sndcdn.com/...-t500x500.jpg",
    "trackCount": 11, "created": "2026-10-28", "lastModified": "2026-12-03",
    "tracks": [{
      "id": "2449054818", "title": "...", "link": "https://soundcloud.com/...",
      "date": "2026-12-03", "uploaded": "2026-12-03T01:10:43Z", "duration": 963,
      "audio": "https://feeds.soundcloud.com/stream/....mp3", "artwork": "https://..."
    }]
  }]
}
```
Mapping rules:
- Skip tracks with no `audio`. Skip playlists left with no tracks.
- **Episode id = `"tag:soundcloud,2010:tracks/" + track.id`.** This matches the RSS `guid`,
  so saved shiurim, positions and downloads line up across both sources. Don't change it.
- Track `artwork` falls back to the playlist `artwork`. The track also inherits the playlist's `badge` and `color` (its "tint").
- `uploaded` (ISO 8601) is the exact upload time. `date` is `yyyy-MM-dd`.
- Playlist subtitle: `"{trackCount} shiurim"` (or the track count if `trackCount` is missing).
- `category` defaults to `"more"`, and `short` defaults to `title`.
- Categories, in order: `machshava`, `halacha`, `yomtov`, `gemara`, `daf`, `more`. If there are none, use one section `("more", "Playlists")`.
- Daf playlists have `category: "daf"`, `badge` = their number (e.g. "33") and `short` = the masechta name.

### 2.3 `announcement.json` (`AnnouncementStore.swift`)
```json
{ "announcements": [{
    "id": "...", "title": "...", "body": "...",
    "image": "https://images.squarespace-cdn.com/...", "imageAspect": 0.75,
    "cta": { "label": "Donate", "url": "https://...", "action": "donate" | "url" },
    "showUntil": "2026-12-10"
}], "source": "...", "updated": "..." }
```
- **Live** = `showUntil` is missing, or `showUntil >= today`. Work out "today" as `yyyy-MM-dd` in
  **America/New_York** time.
- **Home** shows the live announcements the listener hasn't hidden with the X.
- **X** hides that id for good. Store the hidden ids, and keep only ids that still exist in the file.
- Thumbnail = the image URL with its query replaced by `?format=300w`.
- CTA: `action == "donate"` opens the in-app Donate page (switch to More, push Donate,
  close the player/search/announcement). Anything else opens `cta.url` in the browser.
- An empty list means no announcement.

---

## 3. The model

### Episode (`Models/Episode.swift`)
`guid, title, summary, pubDate?, duration?, audioURL, imageURL?, link?, badge?, tint?, uploaded?`
- `id` = `guid` if not empty, else `audioURL`.
- **`when(ep)`** = `uploaded ?? pubDate ?? distant past`. Use this for **all** "newest" sorting.

### Combining the feed and playlists (`Shiurim.swift`)
- **All shiurim:** put the feed episodes in a map by id, then overlay every playlist episode.
  The playlist copy wins, because it has the cover and exact upload time, but it keeps the feed's
  `duration` and `summary` when its own are empty. Sort by `when` descending.
- **Recent:** all shiurim from the last 30 days.
- **Speaker of a shiur:** "R’ Dov Elias" if the title matches `dov elias|moonlight` (case-insensitive), otherwise "Rabbi Avi Zakutinsky".
- **Meta line:** `"Nov 27 · 28 min"`, from the date (`uploaded ?? pubDate`) plus `max(1, round(duration/60))` minutes.

### Library: on-device listener state (`Library.swift`)
- **Saved:** full Episode objects, most recently saved first, so they survive after the shiur leaves the feed.
- **Positions:** a map from episode id to seconds listened.
- **Finished:** a set of episode ids.
- `progress(ep)`: 1 if finished. Otherwise position ÷ duration (capped at 1), or null if never started.
- Marking finished removes the saved position.

---

## 4. Audio player (`AudioPlayer.swift`)

- Use the speech audio profile (`AUDIO_CONTENT_TYPE_SPEECH`) and handle audio focus. Keep playing in the background.
- **play(ep):**
  - If it's already the current shiur, just resume.
  - Otherwise, save the old shiur's position first.
  - If the new shiur was finished, un-finish it.
  - Resume from its saved position: if the saved position is more than 5 s, start **3 s before** it.
  - **Play the downloaded file if there is one**, otherwise stream.
- Save the position every 5 s of playback, and on pause.
- **Within the last 30 s counts as finished.** Reaching the end also marks it finished.
- Skip back **15 s** and forward **30 s**.
- Speeds: **0.75×, 1×, 1.25×, 1.5×, 2×**. Labels look like `1×`, `1.25×`.
- While the user drags the scrubber, don't let position updates move the thumb.
- Media session / notification: title, duration, position, speed, artwork (the episode image),
  play/pause, skip −15/+30, and seeking.
- Show a small spinner while buffering.

---

## 5. Downloads and auto-download (`DownloadStore.swift`)

- Store files in app-private storage (e.g. `filesDir/downloads/`). The file name is the episode id
  with every non-alphanumeric character replaced by `_`, plus `.mp3`.
- Keep the list of downloaded Episodes, newest download first. At launch, drop any whose file is missing.
- Each episode's status is one of: none, downloading(progress 0–1), downloaded or failed.
  Tapping the button starts, cancels, or removes the download (with a confirm dialog).
  Toasts: "Downloaded · plays offline", "Download didn’t finish. Tap to try again.", "Download removed".
- A failed or cancelled download leaves no partial file.

### Auto-download (on by default)
Switch: More → Downloads → **"Auto-download newest shiur"**. Footer:
> The newest shiur is saved to your phone so it plays offline. It’s removed automatically once two
> newer shiurim come out. Shiurim you download yourself are never removed.

Rules:
1. Run a sync after each refresh (launch, return to the foreground, pull-to-refresh) and when
   the newest shiur's id changes. On Android, **also run it in a periodic WorkManager job**, so
   it works when the app is closed. iOS can't do that.
2. Newest = the first item of "All shiurim" (§3).
3. Keep a set **autoDownloaded** of ids that the *app* downloaded. Only these are ever deleted automatically.
4. **Cleanup:** for each id in autoDownloaded, count the shiurim whose `when` is later than its own.
   If there are **2 or more**, and it is **not the shiur in the player**, cancel any download in progress, delete the file and forget the id.
5. **Download:** if the switch is on, the newest isn't downloaded or downloading, and the listener
   hasn't dismissed it, add it to autoDownloaded and start the download. Retry failed ones on the next sync.
6. If the listener **removes or cancels** an auto-download, add its id to **dismissed** so it isn't fetched again.
   Trim dismissed to ids still among the 3 newest.
7. Downloads the listener starts themselves are never cleaned up.

Good Android extras (optional): a "Wi-Fi only" option using a WorkManager `NetworkType.UNMETERED`
constraint, and a "requires storage not low" constraint.

---

## 6. New-shiur notification (`NewShiurNotifier.swift`)

At most **one standard notification a day**, and only when there are new shiurim.
- A periodic WorkManager job about every 3 hours, with a network connection required. Fetch the RSS feed.
- Remember **lastSeen**, the id of the newest feed item. Update it whenever the app's own feed refresh succeeds,
  so nobody is notified about a shiur they already saw. On the very first run, just set lastSeen.
- New = the feed items before lastSeen (at most 30).
- Don't notify if a notification was already sent today (local date), or **during Shabbos**: Friday
  16:00 to Saturday 21:00 local time (a rough window). Anything new waits for the next allowed check.
- Text: 1 new → title "New shiur", body = its title. Otherwise title "{n} new shiurim", body =
  the first 3 titles joined with " · ".
- After notifying, record today and update lastSeen.
- On by default once permission is given. Ask for `POST_NOTIFICATIONS` (Android 13+) once, about 3 s after the first launch.
- Tapping the notification opens the app.

---

## 7. Look and feel (`Views/Theme.swift`, `PLAN.md`)

| Token | Light | Dark |
|---|---|---|
| Background | `#F8F6F1` (warm off-white) | `#0E1116` |
| Surface (cards, rows) | `#FFFDF9` | `#1A1E25` |
| Brand blue (text, links, selected tab, progress) | `#0062E4` | `#5FA3FF` |
| Blue fill (cards, Play buttons; white text on it) | `#0062E4` | `#0062E4` |
| Saved bookmark | orange | orange |

Category colours: machshava `#4C3A8C`, halacha `#0F6B5C`, yomtov `#8A4B12` (`#B4531A` on the search tiles),
gemara `#1F5F8B`, daf `#1D4E89`, more `#475569`.

- **Theme:** follows the system by default. The "Dark mode" switch in More forces light or dark.
- **Artwork:** rounded corners (12% of the size). While loading, or when there's no image, a shiur shows a designed tile:
  the `tint` colour with the `badge` text in heavy white at 32% of the size. Otherwise it shows a grey music-note placeholder.
- **Playlist tile:** the artwork, or a designed tile with the playlist colour and its badge in the bottom-left
  (34 pt for daf, 22 pt otherwise). Daf tiles also show the masechta name. Corners are 16.
- **Toasts:** short messages that rise from the bottom and hide after 2 s.
- Each tab's top bar has a **search** button on the right.
- **Mini player:** shows while something is loaded. It sits just above the bottom bar, with artwork, the title (one line),
  play/pause and +30, plus a thin blue progress line along the bottom. Tapping it opens the full player.
- Animations on iOS come from transitions.dev (`Motion.swift`): icons cross-fade, the "Played" check pops in, and the player artwork shrinks to 90% when paused.
  Close Compose equivalents are fine.

---

## 8. Screens

Bottom navigation, in this order:
1. **Shiurim**, icon: waveform
2. **Daf**, icon: book
3. **Series**, icon: stack
4. **Saved**, icon: bookmark
5. **More**, icon: ellipsis

### 8.1 Shiurim / home (`HomeView.swift`)
Title **"Hashevaynu"**. From top to bottom:
1. **Subtitle:** "{n} playlists · {total} shiurim" (or "Shiurim from Hashevaynu" before the playlists load).
2. **Announcement tiles:** the home list from §2.3, each with an X.
3. **Latest shiur card:** a blue-fill card for the newest of the recent shiurim.
   - It shows "LATEST SHIUR", the meta line, artwork (64), the title (up to 3 lines), the speaker, and a white Play/Pause pill.
4. **Continue listening:** a horizontal row of up to 6 started-but-unfinished shiurim, newest first.
   - Each card is 270 wide, with artwork, title, a progress bar and a round blue play button.
5. **Playlists**, with "See all {n}" (switches to the Series tab). A horizontal row of the 10 newest playlists by `created`.
   - Each one is a 132 tile, the short name, and "N shiurim".
6. **Latest shiurim**, noted "Last 30 days": a list of episode rows.

Pull to refresh reloads the feed, playlists and announcement.

### 8.2 Episode row (`EpisodeRow.swift`), used everywhere
- Artwork (56), then the title (2 lines, blue when it's the current shiur).
- Below the title: the meta line, plus " · Downloaded" when downloaded.
- Under that: a progress bar (max 120 wide), or "✓ Played" when finished.
- A round play/pause button on the right.
- Tapping the row plays it.
- Long-press menu: Play, Share (the SoundCloud `link`), "Mark as Played"/"Mark as Unplayed".

### 8.3 Full player (`PlayerView.swift`)
A bottom sheet that is swiped down to minimise, with a chevron-down button.
- **Header label:** "DAF YOMI", "MISHNAH BERURAH" or "MOONLIGHT OF EMUNA" if the title contains that phrase. Otherwise "NOW PLAYING".
- **Middle:** big artwork (300), the title, then "{speaker} · {date}".
- **Scrubber:** elapsed time on the left, "−remaining" on the right, and a buffering spinner in between.
- **Controls:** −15 · a big blue circular play/pause (80) · +30.
- **Four equal action tiles:** **Share** · **Download** (shows its status as a progress ring, a check or a retry icon) · **Save**
  (orange bookmark; toasts "Saved for later" / "Removed from Saved") · **Speed** (a menu with the rates).

### 8.4 Daf (`DafView.swift`, `MasechtaMapView.swift`)
- Title **"Daf Yomi"**, subtitle "Rabbi Avi Zakutinsky". Daf playlists are those with `category == "daf"`.
- **Today’s Daf card:** the newest shiur in the first daf playlist, with " (Daf Yomi)" removed from the title. It has a "Play today’s daf" pill.
- **"Daf map", noted "{n} masechtos":** a row for each masechta.
  - Each row shows its tile, its name, and either "{learned} of {total} dafim" with a progress bar or "{total} dafim".
  - total = last daf − 1. Look the last daf up in the `DafYomi` table in `MasechtaMapView.swift`, falling back to the episode count.
- **Masechta map:** a 7-column grid of round cells for daf 2 through the last daf. Each cell's state:
  - **Learned:** filled blue, white number
  - **Started:** a progress ring
  - **Not yet:** grey
  - **Coming:** dashed outline, meaning not uploaded yet
- The newest uploaded daf gets a blue outline. The selected daf gets a dark outline.
- A daf's number is parsed from the shiur title (the first 1–3 digits, optionally followed by a/b).
- The header shows the % learned, "{learned} of {total} dafim learned", and "{n} started · resume daf {x}". There's also a legend.
- **Tapping a daf** opens a card with "{Masechta} {d}a–{d}b" and its status (or "Coming soon").
  It has two buttons: "Play" (or "Listen again") and "Mark learned"/"Mark not learned".

### 8.5 Series (`SeriesViews.swift`, `TopicViews.swift`, `Topics.swift`, `SpeakerViews.swift`)
Title **"Series"**. From top to bottom:
1. **Featured:** large cards for the 5 newest non-daf playlists by `created`.
2. A row for each category section except daf, with a count and "See all", which opens a 2-column grid.
3. **Topics:** the biggest 6 topics in a 2-column grid, plus "See all".
4. **By speaker:** a list with photo, name and a line about each speaker.

More details:
- **Playlist page:**
  - Header: a tile (120), the name, "N shiurim", and a "Play latest" pill ("Play from the start" when sorted oldest first).
  - A sort menu: Newest first / Oldest first.
  - Below the header: the episode rows.
- **Topics:**
  - Copy the regex list from `Topics.swift` exactly (Parsha, Shabbos, Tefillah, Pesach, …).
  - A shiur belongs to a topic if its title, or its playlist name, matches. Matching is case-insensitive, and "moonlight of emuna" is removed first. Daf playlists are left out, and each shiur counts once.
  - Topics are ranked by count.
  - Topic page: "{n} shiurim · {m} playlists", filter chips (All, Halacha, Machshava, Yomim Tovim, Gemara, but only those present, and only when there are more than 2), a horizontal row of playlists, then the shiurim, newest first.
- **Speakers:** copy the names, photos, bios, links and sefarim from `SpeakerViews.swift`.
  - A playlist belongs to R’ Dov Elias if its name matches `dov elias|moonlight|nesivos|chovas`. It belongs to Rabbi Yehuda if it matches `rabbi zakutinsky`. Everything else belongs to Rabbi Avi.
  - The speaker page shows a round photo, the name, "{n} playlists · {m} shiurim", the bio, links, a Playlists row, a Daf Yomi row, and Sefarim cards.

### 8.6 Saved (`SavedView.swift`)
- A segmented control: **Saved** / **Downloaded**. Each shows episode rows, and swiping removes (Unsave / Remove download).
- Empty states:
  - "Nothing saved yet": "Tap the bookmark in the player to save a shiur for later."
  - "No downloads yet": "Tap the download button in the player to listen without a connection."

### 8.7 Search (`SearchView.swift`)
- Full screen, with a text field placeholder "Shiurim, dafim, playlists" and scope tabs **All / Shiurim / Playlists**.
- **Empty query:** 6 browse tiles (Daf Yomi, Halacha, Machshava & Mussar, Yomim Tovim, Gemara, Speakers).
  Daf goes to the Daf tab and the others to Series. Then the Topics grid.
- **Results:** substring matches, case-insensitive.
  - TOPICS, then PLAYLISTS (max 12), then SHIURIM (max 40, from All shiurim).
  - The Shiurim scope hides topics and playlists. The Playlists scope hides shiurim.
  - If nothing matches, show an empty "no results" state.

### 8.8 More (`MoreView.swift`)
From top to bottom:
1. **Tiles:** the live announcement tiles (no X, labelled "ANNOUNCEMENT"), then a blue **"Support Hashevaynu"** tile ("Partner with us in spreading Torah", heart icon) that opens **Donate**.
2. **WhatsApp groups:**
   - Announcements & Schedule ("Hashevaynu news and times")
   - Daf Yomi
   - Mishnah Berurah Yomi
3. **Contact:**
   - Call 646-591-7025
   - Email hashevaynu4u@gmail.com
   - Ask Rabbi Avi (avizakutinsky@gmail.com)
   - Simcha Hall Rentals 917-415-3536
   - Directions (144-49 72nd Drive, Flushing, NY 11367). On Android, open a `geo:` intent or Google Maps; there's no Apple Maps choice.
4. **Downloads:** the auto-download switch (§5).
5. **Appearance:** the Dark mode switch.
6. **Follow:** SoundCloud, Spotify, Apple Podcasts, Instagram, YouTube.
7. **"Send us feedback"** ("Ideas, bugs or requests"): emails designbydaniel@gmail.com with the subject "Hashevaynu Android app".
8. **Footer:** "Hashevaynu for Android · Version x", and "App design by Daniel" linking to https://designbydaniel.com.

Rows are plain text with a chevron, not blue links. Copy every URL from `Services/Links.swift`.

### 8.9 Donate (`DonateView.swift`)
1. **Intro:** "Your donation makes you a partner in the important work we do."
2. **Donate with Zelle**, "Free and immediate". It shows the email hashevaynu4u@gmail.com and a copy button.
3. **Credit card via PayPal**: a PayPal fee note and a "Donate with PayPal" button. Get the URL from `Links.paypal`.
4. **Mail us a check**: payable to **Hashevaynu**, to Hashevaynu, 144-49 72nd Drive, Flushing, NY 11367, with a "Copy address" button.
5. **Sponsor a shiur**: the dedication text, plus "Call Rabbi Zak" and "Email us" (subject "Sponsor a shiur").
6. **Footer:** "Hashevaynu is a 501(c)(3) non-profit, and all contributions are 100% tax-deductible (Tax ID 11-3295965)."

Copy the exact wording from the Swift file.

### 8.10 Announcement detail (`AnnouncementViews.swift`)
Tapping a tile opens a sheet. It shows the full flyer image (rounded), the title and the body, with the CTA button pinned at the bottom and a close (X) button.

---

## 9. Android specifics

- **Package:** `org.hashevaynu.app`, the same as the iOS bundle id.
- **Permissions:**
  - `INTERNET`
  - `POST_NOTIFICATIONS`
  - `FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_MEDIA_PLAYBACK`
  - `FOREGROUND_SERVICE_DATA_SYNC` (if downloads use a foreground worker)
- **Edge-to-edge** with proper insets. Support the predictive back gesture.
- **App icon and covers:** use the artwork in `artwork/` (daf and series covers) and the iOS app icon in `FeedPlayer/Assets.xcassets`.
- **Release:** Google Play Console account, an upload key kept out of the repo, and a GitHub Actions job that builds an AAB and uploads it to the internal testing track.

---

## 10. Build order

1. Models, the three data loaders with file caches, and "All shiurim". Unit test the RSS parse, the JSON mapping and the id format.
2. Media3 player service and mini/full player, with resume positions and finished state.
3. The Shiurim, Saved and More tabs.
4. Downloads, then auto-download (§5) as a WorkManager job.
5. Daf tab and masechta map.
6. Series, Topics, Speakers, Search, Donate, announcements.
7. New-shiur notification (§6).
8. Dark mode, accessibility (TalkBack labels like the iOS `accessibilityLabel`s), polish, then the Play Store.

## 11. Don't
- Don't add a server, accounts or analytics.
- Don't change the episode id format or the data URLs.
- Don't commit signing keys or API secrets.
