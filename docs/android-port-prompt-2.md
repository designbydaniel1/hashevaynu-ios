# Prompt for Gemini: bring the Dec 4–7 iOS changes to Android

Use this after `android-port-prompt.md` (colours, touch targets, TalkBack, large text, wide layouts).
Paste everything below the line into Gemini with your Android project. Send one part at a time and build after each.
If the app uses XML Views instead of Jetpack Compose, add "the app uses XML Views, not Compose" at the end.

---

The iOS version of my app (Hashevaynu, a shiurim / Daf Yomi audio player that reads `data/playlists.json`
and `data/announcement.json` from GitHub) has new features. Add the same to this Android app. Keep the
current look and every current behaviour. Work one part at a time, show me the changed files for each
part, and tell me any Gradle or manifest change I need to make.

## Part 1. Secure links only (do this first)

Links that arrive in downloaded data must not be able to open anything except a normal web page.
- Add one helper, `fun Uri.isSecureWebLink(): Boolean` = scheme is `https` (case-insensitive) and the host is not empty.
- **Announcement button:** if `cta.action` is `donate`, open the in-app Donate page, as now. If it is `url`,
  open the link only when `isSecureWebLink()` is true. Otherwise do nothing (or hide the button).
- **Shiur share links from playlists.json:** keep a share link only if it passes `isSecureWebLink()`.
  If not, treat the shiur as having no share link (the Share button shows disabled, as already built).
- Never pass a downloaded link straight to `Intent.ACTION_VIEW` without this check (no `tel:`, `sms:`,
  `intent:`, `market:` or other app schemes).

## Part 2. Foldables (the iOS "iPhone Duo" change)

On iOS the wide layouts switch on at 700 pt, but a foldable opened and held upright is just under that and
got a stretched phone layout. Do the same fix on Android:
- Keep the existing `wide` flag (window at least 600 dp wide). Also make it true when the window's
  **height size class is Medium or Expanded at the same time as the width class is Medium or Expanded**
  (an unfolded Pixel Fold / Galaxy Z Fold inner screen).
- Add a second flag in the same `CompositionLocal`, `tightWide`: true when wide **and** the window is
  under **840 dp** wide (an unfolded foldable held upright, a small tablet in portrait).
- When `tightWide` is true, use fewer columns on the screens that need room:
  - Masechta map: **7 across** (not 11), with a **260 dp** side panel.
  - Playlist page: cover **200 dp**, shiurim in **1 column** beside it.
  - Topics grid: **3 columns** (not 4).
- Every other phone and tablet keeps exactly the layouts it has now.
- Optional: use Jetpack WindowManager `FoldingFeature` to keep content off the hinge in tabletop/book posture.

## Part 3. Deep links

Add an intent filter for the custom scheme `hashevaynu://` on the main activity (and handle it in
`onNewIntent` too):
- `hashevaynu://daf` → play the newest shiur in the playlist whose `category` is `daf` (today's daf), open the full player.
- `hashevaynu://play/<SoundCloud track id>` → find the shiur whose id is `tag:soundcloud,2010:tracks/<id>`,
  play it, open the full player.
- Anything else, or a shiur that isn't found: just open the app.

The widgets in Part 4 and push notifications later both use these links.

## Part 4. Home screen widgets (Jetpack Glance)

Use `androidx.glance:glance-appwidget`. All widgets read the last cached playlists (refresh with WorkManager
every few hours, and when the app syncs). Use the theme colours, the real SoundCloud cover art, and rounded corners.

1. **Hashevaynu (player)** — 2×2 and 4×2. The newest shiur's cover, title, and a round **Play** button.
   Tapping Play starts playback **without opening the app** (send an action to the app's
   `MediaSessionService` / `MediaController`; if that shiur is already playing, toggle pause).
   Tapping anywhere else opens `hashevaynu://play/<id>`. The 4×2 size also has a "Today's Daf" link to `hashevaynu://daf`.
2. **Today's Daf** — 2×2 and 4×1. Masechta and daf (for example "Eirachin 19a"), date and length.
   Tapping opens `hashevaynu://daf`.
3. **Latest shiurim** — 4×4. The five newest shiurim. Each row opens `hashevaynu://play/<id>`.

Give every widget a preview image and description for the widget picker, and a content description for TalkBack.

## Part 5. Android Auto (the iOS CarPlay change)

Use Media3 (`MediaLibraryService` with a `MediaLibrarySession`); add the `automotive_app_desc.xml` and the
`com.google.android.gms.car.application` meta-data. Share the phone's player and library — don't build a second player.
- Browse tree with four tabs (root children with the browsable flag): **Shiurim** (newest first),
  **Daf Yomi** (today's daf, then the current masechta), **Playlists** (each playlist → its shiurim), **Saved**.
- Every item has title, subtitle (playlist · date · length) and cover art (`artworkUri`).
- Now Playing: play/pause, **back 15 s** and **forward 30 s** as custom commands (not previous/next track),
  a **Speed** custom command that cycles 1×, 1.25×, 1.5×, 1.75×, 2×, 0.75×, and a **Save** custom command.
- Test in the Desktop Head Unit (DHU).

## Part 6. Wear OS (the iOS Apple Watch change) — separate module

A new `wear` module, Compose for Wear OS. It reads the small file
`https://raw.githubusercontent.com/designbydaniel1/hashevaynu-ios/main/data/watch.json`
(already made after each playlist sync) and caches the last copy for offline use. Shape:

```json
{ "updated": "...",
  "today":    { "id", "title", "playlist", "uploaded", "duration", "audio", "artwork" },
  "masechta": { "title", "artwork", "shiurim": [ ...same shiur shape... ] },
  "latest":   [ ...same shiur shape... ] }
```

- Screens: **Today's Daf** card at the top, **Latest shiurim**, the **current masechta** list, and a player.
  Short titles drop " (Daf Yomi)". Rows show "Today · 38 min" or "Dec 4 · 23 min".
- Playback on the watch through Bluetooth headphones (Media3 on Wear; prompt to connect headphones if none).
- Download a shiur to the watch for offline listening.
- A **Today's Daf tile** and **complication** (short text: the daf, for example "19a"; long text: "Eirachin 19a").
  Tapping opens today's daf.

## Part 7. Google TV / Android TV — optional, separate module or same APK with leanback

Compose for TV (`androidx.tv:tv-material`). Add `android.software.leanback` (required=false) and
`android.hardware.touchscreen` (required=false) and a TV banner.
- Home as shelves: **Today's Daf**, **Latest shiurim**, then **one shelf per playlist**, with cover art cards.
- Full-screen player for the remote: large cover, title, progress, play/pause, back 15 / forward 30 on D-pad left/right.

## Part 8. Large screens / ChromeOS

Make sure the app runs well in a resizable window on ChromeOS and in desktop windowing on tablets:
`android:resizeableActivity="true"`, keyboard: Space plays/pauses, left/right arrows skip 15/30 in the player.

## Done means

- A downloaded announcement or share link that isn't https does nothing.
- On a Pixel Fold emulator, unfolded upright: the wide layouts with 7-across map, 1-column playlist, 3-column topics.
- `adb shell am start -a android.intent.action.VIEW -d "hashevaynu://daf"` plays today's daf.
- The player widget's Play button starts audio without opening the app.
- Android Auto (DHU) shows the four tabs and the 15/30, Speed and Save buttons.
- The Wear OS app plays today's daf over Bluetooth headphones, and the tile shows today's daf.
