# Prompt for Gemini: bring the Dec 7–14 iOS changes (version 1.1) to Android

Use this after `android-port-prompt.md` and `android-port-prompt-2.md`. It needs the deep links,
widgets and Media3 player from prompt 2.
Paste everything below the line into Gemini with your Android project. Send one part at a time and build after each.
If the app uses XML Views instead of Jetpack Compose, add "the app uses XML Views, not Compose" at the end.

---

The iOS version of my app (Hashevaynu, a shiurim / Daf Yomi audio player) has new features. Add the same
to this Android app. Keep the current look and every current behaviour. Work one part at a time, show me
the changed files for each part, and tell me any Gradle or manifest change I need to make.

## Part 1. Where the data comes from (do this first)

The app's JSON files moved to a public repository. Change every URL that reads from
`designbydaniel1/hashevaynu-ios` to these:
- `https://raw.githubusercontent.com/designbydaniel1/hashevaynu-data/main/playlists.json`
- `https://raw.githubusercontent.com/designbydaniel1/hashevaynu-data/main/announcement.json`
- `https://raw.githubusercontent.com/designbydaniel1/hashevaynu-data/main/watch.json` (widgets, Wear OS)

Fallbacks, so the app is never empty:
- Ship a copy of `playlists.json` and `watch.json` in `assets/` (I'll copy them from the iOS repo's `data/`
  folder). Load the asset when there is no downloaded copy yet and the download fails.
- Widgets and Wear OS: if `watch.json` can't be downloaded, build today's daf and the newest shiurim from
  the public SoundCloud RSS feed the app already reads. Today's daf is the newest item whose title
  contains "(Daf Yomi)".
- Keep downloaded cover images on disk (Coil disk cache), so widgets show real covers on first load.

New fields in `playlists.json`. Read them, but don't fail if they're missing:
- On a playlist: `"pinned": true|false`, `"link"` (its SoundCloud page), `"topics": [..]`, `"notTopics": [..]`.
- On a track: `"link"` (its SoundCloud page), `"topics": [..]`, `"notTopics": [..]`.

## Part 2. One refresh for the whole app

- Pull to refresh on **any** tab reloads everything together: the SoundCloud feed, playlists.json and
  announcement.json. If a refresh is already running (another tab, or app start), wait for it instead of
  starting a second one.
- Skip any HTTP cache for this (OkHttp `CacheControl.FORCE_NETWORK` or a `Cache-Control: no-cache`
  header), so a pull always gets the newest feed.
- Instead of the plain spinner, show the Hashevaynu logo turning, with "Updated 5:42 AM" above it
  ("Updated Dec 10, 5:42 AM" if not today). Close the indicator after about a second and let the download
  finish in the background.
- When the app finds a new shiur, update the widgets right away (`GlanceAppWidget.updateAll`).
- Widgets: check the SoundCloud feed every 30 minutes (WorkManager periodic work; 15 minutes is
  Android's minimum, 30 is fine). If the widget's Play button gets a shiur the app doesn't have yet,
  load the feed first, then play.

## Part 3. Topics from SoundCloud tags

The playlist sync now writes SoundCloud tags into playlists.json as `topics` and `notTopics` (on tracks
and on playlists). Merge them with the built-in topics, which match shiurim by words in their title:
- A shiur is in a topic if its title matches the topic, **or** the topic's name is in the shiur's
  `topics` or its playlist's `topics`.
- It is **not** in a topic if that topic's name is in the shiur's or its playlist's `notTopics`.
- A name that isn't a built-in topic makes a **new topic**. Show it once at least one shiur has it.
- Match a tag name to a topic in this order:
  1. The same name or id, compared loosely: lower case, `&` read as "and", the word "and" and any
     punctuation dropped. So "mussar and middos" joins "Mussar & Middos".
  2. Else, the built-in topic whose title pattern matches the tag name. "Rosh Hashanah" joins
     "Rosh Hashanah & Yom Kippur".
  3. Else, a new topic with that name (capitalized if it was typed all lower case).

**Pinned playlists:** playlists with `"pinned": true` come first in Featured and in Home's Playlists row.

## Part 4. Autoplay and keeping playback going

**Autoplay.** When a shiur ends, play the next one. Remember where each shiur was started from:
- From a **playlist page**: the next shiur **in that playlist**, oldest to newest (the one published after
  this one).
- From **today's daf or the daf map**: the next shiur in the playlist that holds it, the same way.
- From **anywhere else** (Shiurim tab, Home, Search, Saved, topics, widgets): the next shiur **down the
  feed** (newest first, so the one below it).
- Always skip shiurim already finished. At the end of a series, play the newest shiur not yet played.
  Stop only when nothing is left.
- Android Auto follows the same rules (same player).
- About 60 seconds before the end, start loading the next shiur, so it starts with no wait.

**Faster starts.** While the player shows, pre-load the likeliest next shiur. Set a Media3
`DefaultLoadControl` with a short start buffer. If a stream drops, reload it and seek back to where it
stopped. Show a small spinner in the play button while it buffers.

**Interruptions.** Use Media3's `setAudioAttributes(attrs, handleAudioFocus = true)`, so a phone call,
an alarm, navigation or another app pauses the shiur and it **carries on by itself** when they're done.
- If the listener paused it themselves, never start it again by itself.
- Unplugging headphones or Bluetooth / the car disconnecting pauses (`setHandleAudioBecomingNoisy(true)`)
  and **stays paused**.
- If focus was lost for good and the app is opened again, resume (only if it stopped because of the interruption).

## Part 5. Auto-download (More > Downloads)

Settings, saved in DataStore:
- **Auto-download new shiurim**: off by default.
- **Wi-Fi only**: on by default.
- **Keep on this device**: "Latest shiur", "Latest 3" (the default), "Latest 5", "Latest 10".

How it works:
- Keep the newest N shiurim from the feed downloaded. Skip ones already finished, and ones the listener
  removed themselves (remember the last 50 removed ids).
- Run it when the feed refreshes, in the app and in the background (the WorkManager job from Part 6). Use
  WorkManager with `NetworkType.UNMETERED` when Wi-Fi only is on, else `CONNECTED`.
- Delete an auto-download once it is finished, or once it falls out of the newest N without having been
  started. Never delete the shiur playing now. **Never delete a shiur the listener downloaded themselves.**
- Footer text: "The newest shiurim download on their own, so they play with no connection. Once you finish
  one, it's removed to save space. Shiurim you download yourself always stay."
- Changing Wi-Fi only restarts the waiting downloads with the new setting.

Wear OS (if built): a switch at the bottom of the watch app saves today's daf and the newest 1, 3 or 5
shiurim on the watch. Wi-Fi or the phone's connection only, never the watch's own mobile data. Finished
ones are removed.

## Part 6. Notifications

### 6a. New-shiur alerts (made on the phone, no server)

A periodic WorkManager job (every hour, network required) downloads the SoundCloud feed and:
1. Updates the widgets if the newest shiur changed.
2. Runs auto-download (Part 5).
3. If alerts are on and allowed: counts the shiurim newer than the last one the listener saw. Save the
   newest id whenever the feed shows in the app. On the very first run just save it, no alert. Keep only
   the kinds the listener chose. Then post one notification:
   - One shiur: title "New shiur", text the shiur's title.
   - Several: "3 new shiurim", text the first three titles joined by " · ".
   - Tapping it opens the app.
- **Never on Shabbos.** For now: Friday 4 PM to Saturday 9 PM local time. Anything new waits for the next
  run after that.
- **Once a day** by default (at most one alert per calendar day); "Each new upload" sends one per run
  that finds something.
- Android 13+: ask for `POST_NOTIFICATIONS` once, about 3 seconds after the first launch. Make a
  notification channel "New shiurim".

**More > Notifications** page:
- Switch **New shiurim** (on by default once allowed).
- **Notify me about**: "All new shiurim" / "Daf Yomi only" / "All except Daf Yomi". A shiur is Daf Yomi if
  its title contains "(Daf Yomi)".
- **How often**: "Once a day" / "Each new upload".
- Footer: "Your phone checks for new shiurim in the background a few times a day, so an alert can come a
  little after the upload. No alerts on Shabbos."
- If notifications are blocked in Android Settings: grey out the switch and show an **Open Settings** button
  (`Settings.ACTION_APP_NOTIFICATION_SETTINGS`). Read the state again when the app comes back.
- The More row for it shows a summary under the title: "Once a day · All new shiurim", or "New shiurim off".

### 6b. Push notifications (OneSignal)

Add the OneSignal Android SDK (`com.onesignal:OneSignal:[5.0.0, 5.99.99]`). The App ID goes in
`BuildConfig.ONESIGNAL_APP_ID`. **If it's empty or not a UUID, don't start OneSignal at all** and ask for
notification permission yourself, as in 6a. When it is set, ask through
`OneSignal.Notifications.requestPermission(...)`, so the phone is subscribed. I send pushes from the
OneSignal dashboard. Add Firebase (`google-services.json`) as OneSignal's Android setup asks.

Tapping a push: take its **Launch URL**, or else Additional Data `link`. Turn off OneSignal's own URL opening
(`com.onesignal.suppressLaunchURLs` = true in the manifest) and handle the link in a click listener with
**one shared function** that the widgets and `hashevaynu://` intents also use:

| Link | Opens |
|---|---|
| nothing | the app |
| `donate` or `hashevaynu://donate` | the Donate page |
| `hashevaynu://daf` | plays today's daf (see below) |
| `hashevaynu://daf/<track id>` | plays that exact daf |
| `hashevaynu://play/<track id>` | plays that shiur |
| `hashevaynu://playlist/<playlist id or title>` | that playlist (masechtos open on the Daf tab) |
| a `soundcloud.com` shiur link | plays the shiur whose `link` matches |
| a `soundcloud.com/.../sets/...` playlist link | opens the playlist whose `link` matches |
| any other `https://` link | that web page (Custom Tab) |
| anything else (`http:`, `tel:`, `intent:`, other schemes) | ignored |

- Compare SoundCloud links after removing `www.` / `m.`, a trailing slash, and the `?si=...` query. Ignore case.
- If a shiur or playlist isn't found, refresh the data once and try again. If it's still missing, open the
  SoundCloud page in a Custom Tab.
- Keep using `isSecureWebLink()` from prompt 2 for every https link.

**Today's daf, exactly.** The widgets, the Wear complication and the player's Daf button now send
`hashevaynu://daf/<track id>` with the daf they're **showing**. The app plays that exact shiur, refreshing
first if it doesn't have it yet. A plain `hashevaynu://daf` takes the newest "(Daf Yomi)" shiur in **both**
the playlists and the live SoundCloud feed. If the feed has a newer one than the playlists, use it, because
the playlists can be a few hours behind. The Daf tab's Today card uses the same newest daf. A daf opened from a
widget autoplays through its masechta (Part 4). Update the widgets from prompt 2 to send the track id.

## Part 7. Shiur rows: swipe and long press

Every shiur row, on **every** screen (Home, Shiurim, Search, Saved, playlists, topics, speakers), not
just Lists:

**Swipe**, built once as a reusable modifier (a horizontal `draggable` / `pointerInput` drag, not
`SwipeToDismissBox`, because the row must spring back):
- Decide at the start of each drag: horizontal only if the sideways movement is more than 1.5× the
  vertical one. Otherwise leave it to the list's scrolling.
- **Only swipe right** does anything. The row follows the finger and lifts into a rounded card, uncovering
  two buttons, **Save** then **Download**: round-ended, white icon, name underneath. Each grows and fades in
  as it is uncovered.
- Letting go more than half way to the buttons' width (or flicking that way) leaves them **open**; less
  closes the row. Tapping a button runs it and closes the row. Tapping the row, scrolling, or opening another
  row also closes it.
- Swiping past **60% of the row's width** stretches Save across, with one haptic tap; letting go there runs it.
- Move with a soft spring, as Material's swipe-to-reveal does.
- **Save**: blue bookmark. If already saved: **Unsave**, red, bookmark-slash.
- **Download**: green download icon. While downloading: **Stop**, red. If downloaded: **Remove**, red, trash.
- Show a short toast/snackbar: "Saved for later" / "Removed from Saved".
- This replaces the old Share swipe and the Saved tab's own swipe.

**Long press** menu (`combinedClickable` + `DropdownMenu`): **Play**, **Save** (or **Unsave**), and
**Download** (or **Cancel Download** while downloading, or **Remove Download**, in red). This replaces Share
and Mark as Played. TalkBack still gets Play/Pause, Mark as Played/Unplayed, Save/Unsave and Download as
custom accessibility actions (`semantics { customActions = ... }`).

**Progress ring:** show how far in a shiur is as a ring around its round play button (3 dp, light grey
track, brand blue arc filling clockwise from the top), not a bar. The playing shiur's ring moves with the
player. Finished shiurim keep the blue Played check on the date line. Continue-listening tiles get the ring
too, and show the time left. A downloaded shiur shows a small bookmark-style download icon instead of the
word "Downloaded".

## Part 8. Look and smaller changes

**Colours**
- One brand blue: **#0062E4** in light **and** dark mode, for links, the selected tab, icons, progress
  rings and the Played check. Use it as the Material `primary`.
- The player follows the app's own Dark mode switch, not only the system setting.
- Add a monochrome layer to the adaptive icon, so Android 13 themed icons work.

**Home and lists**
- Home's Latest shiurim rows have the same 20 dp sides and height as the rows on the list tabs.
- Continue listening shows up to 10.
- On Speaker pages and the Series topics list, drop "See all" and show everything.
- "Play latest" becomes "Pause" while that shiur plays, like "Play today's daf".

**Pages**
- Every page opens scrolled to the top, including See all pages and pages opened again.
- A playlist page opens at its cover.
- Playlist grids line covers up at the top. Topic tiles in a row are all as tall as the tallest one.
- Back always goes exactly one page up. Put every page of a tab on one navigation back stack.

**Search**
- Opens with the keyboard up.
- Tapping a browse tile, topic or speaker in Search filters the results **in place**, shown as a chip with
  an ✕. Typing then searches within that filter.
- Results jump to the top when the text, scope or filter changes.
- Scrolling hides the keyboard. Tapping the search field brings it back.
- Opening Search fades it in over the app instead of sliding.
- The Search button works on pages opened from Search too.

**Daf map**
- Tapping a daf opens a small popup anchored to it (`Popup` / `DropdownMenu`), not a panel over the player.
  Tap outside to close.
- Its Play button turns into Pause while that daf plays, and resumes in place.
- Leave room around the grid and the progress ring so neither is cut off. Use a smaller ring on a short
  landscape screen.
- Masechta rows: a progress bar half as long, on the "x of y dafim" line.

**Player**
- The Saved bookmark is brand blue when saved.
- Back 15 and forward 30 (and the mini player's 30): the button shrinks slightly while pressed and springs
  back on release, like Apple Podcasts. No spin.

**Images**
- Covers in lazy lists must not stay on the placeholder. Use Coil with memory and disk cache, and retry a
  failed load while the image is still on screen.

**More tab**
- **Send us feedback**: opens email to `hashevaynutech@gmail.com` with the subject "Hashevaynu app
  feedback" (`Intent.ACTION_SENDTO`, `mailto:`).
- **Share the app**: Android share sheet, text "Shiurim and Daf Yomi from Hashevaynu" plus the Play Store
  link (`https://play.google.com/store/apps/details?id=<applicationId>`).
- The Announcement and Support tiles are list sections like the others, with the same corners. Support has
  a chevron.
- Footer: "Hashevaynu for Android · Version x.y", and under it **App design by Daniel**, in brand blue, bold,
  one size up, at least 44 dp tall, linking to `https://designbydaniel.com`.
- Remove the Light of Emuna link from R' Dov Elias's speaker page.
- Donate page: two columns on wide windows.

## Done means

- With the network off on first install, the Series tab still shows playlists (from `assets/`).
- Pulling down on any tab shows the turning logo and "Updated …", and the widgets update.
- A track tagged `topic: Shalom Bayis` on SoundCloud shows a new Shalom Bayis topic after the next sync.
- A shiur started from a playlist page plays on to the next one in that playlist. One started from the
  Shiurim tab plays on to the one below it.
- A phone call pauses the shiur and it carries on after hanging up. Unplugging headphones pauses and stays paused.
- With auto-download on, the newest 3 shiurim download on Wi-Fi. Finishing one deletes it. One I
  downloaded myself is never deleted.
- `adb shell am start -a android.intent.action.VIEW -d "hashevaynu://daf/<id>"` plays that exact daf.
- A OneSignal test push with a SoundCloud shiur link as Launch URL plays that shiur. One with `tel:` does nothing.
- Swiping a row right part way leaves Save and Download open. Swiping all the way saves it (with a haptic
  tap), and doing it again unsaves it.
- Long-pressing a row shows Play, Save and Download.
