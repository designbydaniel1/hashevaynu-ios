# Prompt for Gemini: bring the Dec 7–8 iOS changes to Android

Use this after `android-port-prompt.md` and `android-port-prompt-2.md`.
Paste everything below the line into Gemini with your Android project. Send one part at a time and build after each.
If the app uses XML Views instead of Jetpack Compose, add "the app uses XML Views, not Compose" at the end.

What you need ready before Part 1 (push):
- The **OneSignal App ID** (the same one iOS uses): `130a1d45-2e66-41c1-9919-0d47b06bbf99`. One OneSignal app serves both iPhone and Android.
- A **Firebase project** for the Android app. In Firebase: Project settings › Service accounts › Generate new private key.
  Upload that JSON file in OneSignal: Settings › Push & In-App › **Google Android (FCM)**. Never commit it or paste it into chat.
- Put `google-services.json` from Firebase in the `app/` folder (it's fine to commit; it holds no secret key).

---

The iOS version of my app (Hashevaynu, a shiurim / Daf Yomi audio player that reads `data/playlists.json`
and `data/announcement.json` from GitHub) has new features and fixes. Add the same to this Android app.
Keep the current look and every current behaviour unless a part below says otherwise. Work one part at a
time, show me the changed files for each part, and tell me any Gradle or manifest change I need to make.

Data: read playlists from `https://raw.githubusercontent.com/designbydaniel1/hashevaynu-data/main/playlists.json`
and the announcement from `.../hashevaynu-data/main/announcement.json` (the iOS app moved to this repo;
the old copies in `hashevaynu-ios/data/` are still updated, so switching is safe).

## Part 1. Push notifications with OneSignal

- Add the OneSignal Android SDK v5 (`com.onesignal:OneSignal:[5.1.6, 5.99.99]`) and Firebase Messaging
  (through the `google-services` Gradle plugin).
- In `Application.onCreate`:
  `OneSignal.initWithContext(this, "130a1d45-2e66-41c1-9919-0d47b06bbf99")`. Keep the App ID in
  `BuildConfig` or `strings.xml`, not scattered in code.
- Android 13+: ask for `POST_NOTIFICATIONS` with `OneSignal.Notifications.requestPermission(false)` at the same
  moment the app asks today (the existing "new shiurim" prompt). Don't ask on first launch before the app shows anything.
- **Don't let OneSignal open links itself.** Add to the manifest:
  `<meta-data android:name="com.onesignal.suppressLaunchURLs" android:value="true" />`
- Add a click listener (`OneSignal.Notifications.addClickListener`). Read the link from the notification's
  **Launch URL**, or if that's empty from **additional data** key `link`. Hand it to the deep link handler in Part 2.
  If the app is starting from the tap, keep the link until the playlists have loaded, then open it.
- Notification icon: a white, transparent-background version of the logo mark as `ic_stat_onesignal_default`
  (OneSignal picks it up by that name), accent colour = the app blue.

## Part 2. Deep links: one handler for widgets, notifications and links

Extend the existing `hashevaynu://` handling (from prompt 2) into one function used by the intent filter,
`onNewIntent`, widgets and notification taps. What it accepts:

| Link | What happens |
|---|---|
| empty, `hashevaynu://`, `hashevaynu://home`, `hashevaynu://open` | just open the app |
| `donate` (bare word) or `hashevaynu://donate` | open the in-app Donate page |
| `hashevaynu://daf` | play the newest shiur in the playlist whose `category` is `daf`, open the full player |
| `hashevaynu://play/<SoundCloud track id>` | play the shiur whose id is `tag:soundcloud,2010:tracks/<id>`, open the full player |
| `hashevaynu://playlist/<playlist id or title>` | open that playlist page (match `id`, or `title` ignoring case). A `daf` category playlist opens in the **Daf** tab, anything else in **Home** |
| an `https://soundcloud.com/...` page (also `m.` / `www.`) | if it matches a playlist's `link` or a shiur's `link`, open that playlist / play that shiur in the app; otherwise open the web page |
| any other `https://` link | open the web page (Custom Tab) |
| anything else (`http:`, `tel:`, `sms:`, `intent:`, other schemes) | ignore |

To compare SoundCloud pages, normalise both sides: lowercase host, drop `www.` / `m.`, lowercase path,
drop trailing `/`, ignore the query string (`?si=...`). Example key: `soundcloud.com/user/sets/name`.

When a link plays a shiur from a playlist (`daf`), autoplay continues in that playlist's order (Part 4).

## Part 3. Pinned playlists (no app update needed to change them)

`playlists.json` now has `"pinned": true | false` on every playlist (set by tagging the playlist **pinned**
on SoundCloud). Treat a missing value as false.
- Add `pinned` to the playlist model.
- Sort helper `pinnedThenNewest()`: pinned first, then newest `created` first.
- Use it for the **Home › Playlists** row and the **Series › Featured** row. Other lists keep their order.

## Part 4. Never stop playing

- **Autoplay:** when a shiur ends, play the next one from the same place:
  - started from the main feed / search / saved / widget → the next older shiur in the feed that isn't finished
  - started from a playlist page → the next shiur in that series by date that isn't finished
  - started from today's daf or the daf map → the next shiur in that playlist
  - **if there's nothing next in that place, play the newest shiur overall that isn't finished.** Only stop
    when everything has been heard.
- **Interruptions (audio focus):** with Media3 set `setAudioAttributes(attrs, handleAudioFocus = true)` and
  `setHandleAudioBecomingNoisy(true)`. Then add:
  - When playback pauses because focus was lost (a call, a voice message, another app's video), remember
    `waitingToResume = true`. When focus comes back, resume after **0.8 s**, even if the system marks it
    "may duck" or doesn't suggest resuming.
  - Some apps never give focus back. If `waitingToResume` is still true when Hashevaynu comes to the
    foreground (`ON_START`) and no other app is playing, resume then.
  - Headphones unplugged / Bluetooth or Android Auto disconnected: pause and **don't** resume on its own.
  - Pressing Pause or Play clears `waitingToResume`.

## Part 5. Home, rows and playlist pages

- **Continue listening:** at most **10** cards.
- **Progress in rows:** the progress bar sits inline on the date line, after the date and length, **60 dp
  wide**, thin (about 3 dp), in the app blue. A finished shiur shows a small **filled check-circle icon in the
  app blue** (the same blue as the Play button) in place of the bar, with no "Played" text. Continue
  listening cards show the meta text and the same inline bar on one line.
- **Playlist page:** the **Play latest** button turns into **Pause** while the latest shiur is playing
  (and **Play from the start** when sorted oldest first). The page always opens scrolled to the cover,
  wherever it was opened from.

## Part 6. Search

- Opens with a **200 ms fade**, not a slide-up sheet. The search field sits at the bottom above the keyboard.
- **The keyboard comes up immediately** (request focus once the screen is shown, retrying after 150 ms and
  400 ms if it didn't take). No extra tap needed.
- Changing the scope (All / Shiurim / Playlists), tapping a browse tile or topic, or clearing the filter
  **starts the results at the top**. Typing also scrolls back to the top once the new results are laid out.
- Opening a playlist, speaker or topic from search hides the keyboard first, and the new page opens at its top.
- **Topics:** show **all** topics in the grid. No "See all".

## Part 7. Speaker pages

- Remove the **See all** links on speaker pages.
- Remove the `https://www.tloe.us` link (a speaker's links list can now be empty; hide the section then).

## Part 8. More tab

- The **announcement** card and the **Support Hashevaynu** card are each their own card with the same corner
  radius as every other card on the page. Support uses the app-blue fill, white text and a **chevron**.
- **Send us feedback** opens email to `hashevaynutech@gmail.com`, subject `Hashevaynu app feedback`
  (`Intent.ACTION_SENDTO` with `mailto:`).
- **Share the app**: system share sheet with `https://www.hashevaynu.org` (switch to the Play Store link once
  the app is live).
- Footer: version line, then **"App design by Daniel"** in footnote size, bold, app blue, at least 48 dp tall,
  opening `https://designbydaniel.com`; 32 dp space below it.
- A hidden setting the screenshots use: when the SharedPreferences key `hideAnnouncement` is true, hide the
  announcement everywhere.

## Part 9. Donate

On wide windows (≥ 600 dp): two columns, **Zelle + PayPal** on the left and **Check + Sponsor** on the right,
max content width 1000 dp, centred. Phones keep one column.

## Part 10. Daf map

- Tapping a daf opens a small **popup anchored to that daf** (a `Popup`/`DropdownMenu`-style card pointing at
  the cell), in portrait, landscape and on tablets. Remove the old bottom card and side-panel card.
- Landscape phone (short screen): the progress ring is **68 dp** (92 dp otherwise), side panel **280 dp**,
  6 dp padding around the grid, 5 dp inside the ring so it isn't clipped.

## Part 11. Navigation always lands at the top

Each tab has its own back stack (Home, Daf, Series, More). Tapping the current tab again pops to its root
and scrolls to the top. Opening any screen (from search, a link, a card) shows it from the top.

## Part 12. App icon and launch screen

- **App icon:** the new Hashevaynu icon (`store/icon/AppIcon-1024.png` in the iOS repo). Make an adaptive
  icon: foreground = the logo mark on transparent, inside the 66 dp safe zone; background = the same blue
  as the icon; also a monochrome layer for Android 13 themed icons.
- **Launch screen (Android 12+ SplashScreen API, `androidx.core:core-splashscreen`):**
  - `windowSplashScreenBackground`: `#F8F6F1` in light, `#0E1116` in dark (`values-night`).
  - `windowSplashScreenAnimatedIcon`: the logo mark (the circle of dots with the arrows) in the app blue
    `#1F7BFE`, transparent background, sized for the 240 dp icon area.
  - `windowSplashScreenBrandingImage`: the full "Hashevaynu / השיבנו" wordmark in the app blue on a
    **transparent** background (no white or grey box), about 200×80 dp.
  - Call `installSplashScreen()` before `super.onCreate` and keep it up only until the first data is shown.

## Done means

Everything builds; a test push from OneSignal with Launch URL `hashevaynu://daf` plays today's daf;
`donate` opens Donate; a SoundCloud playlist link opens that playlist in the app; a playlist tagged
**pinned** on SoundCloud shows first on Home and in Featured after the next sync; a shiur keeps going
after a phone call; search opens with the keyboard up and results at the top.
