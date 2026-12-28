# Prompt for Gemini: bring the late December iOS changes to Android

Use this after `android-port-prompt.md`, `-2.md` and `-3.md`.
Paste everything below the line into Gemini with your Android project. Send one part at a time and build after each.
If the app uses XML Views instead of Jetpack Compose, add "the app uses XML Views, not Compose" at the end.

---

The iOS version of my app (Hashevaynu, a shiurim / Daf Yomi audio player) has new features. Add the same
to this Android app. Keep the current look and every current behaviour unless a part says it replaces one.
Work one part at a time, show me the changed files, and tell me any Gradle or manifest change I need.

## Part 1. New data

- **Descriptions.** A track in `playlists.json` may now have `"description"`. The SoundCloud RSS feed has
  one too. Show a description only when it says more than the title: remove a trailing "by Rabbi …" /
  "by R' …", keep letters and digits only, lower case, and hide it if the title contains what's left.
  When showing it, split it into lines, and put each numbered point ("1) …, 2) …") on its own line.
- **Videos.** Which shiurim have a video on YouTube, from three places, merged:
  1. `videos.json` shipped in `assets/` (I'll copy it from the iOS repo's `data/` folder).
  2. `https://raw.githubusercontent.com/designbydaniel1/hashevaynu-data/main/videos.json`
     (`{"videos":[{"id":"…","title":"…"}]}`). Don't fail if it isn't there yet.
  3. The channel's own feed, newest 15 uploads:
     `https://www.youtube.com/feeds/videos.xml?channel_id=UCocF32xpno2RHvuo6Utl0WA`
- Only titles ending in ": Video" or "(Video)" count (the channel also has audio-only copies). Strip that
  ending to get the shiur's title. Match a shiur by its title's letters and digits, lower case; for Daf Yomi
  also by masechta and daf numbers, so a different spelling still matches. Accept only ids of 11
  characters `[A-Za-z0-9_-]`. Refresh with everything else.

## Part 2. Shiur rows: swipe (replaces the swipe in the earlier prompt)

- **Only swipe right** does anything. The row follows the finger and lifts into a rounded card, uncovering
  two buttons, **Save** then **Download**: round-ended, white icon, name underneath. Each grows and fades in
  as it is uncovered.
- Letting go more than half way across the buttons (or flicking that way) leaves them **open**; less closes
  the row. Tapping a button runs it and closes the row. Tapping the row, scrolling, or opening another row
  also closes it. A swipe must never start playback.
- Swiping past **60% of the row's width** stretches Save across, with one haptic tap; letting go there runs it.
- Move with a soft spring. Keep vertical scrolling: a drag is horizontal only if it moves more than 1.5×
  further sideways than up or down.
- Save: blue bookmark; if saved, **Unsave**, red. Download: green; while downloading **Stop**, red; if
  downloaded **Remove**, red, trash.

## Part 3. Continue listening, and coming back

- Tapping anywhere on a Continue listening card plays it. It never pauses; the round button does that.
- Order the cards by when each was last listened to, latest first (remember the last 100 ids).
- When the app is opened again after being closed: the last shiur is back in the mini player, **paused** at
  its place, with its "next shiur" source remembered; the tab and open pages are restored; the full player
  reopens if it was open, except when the last choice was video (it must not start playing by itself).
- Save the place whenever the app leaves the screen.

## Part 4. The player: Listen, Daf, Video

- A small three-way switch at the top left of the player: **headphones** (Listen), **book** (Daf; for a
  shiur with no daf but with a description it's a text icon showing the description) and **video**. Show a
  choice only when the shiur has it. Remember the last choice (`player.mode`); a shiur without it plays as
  audio and the choice is kept for the next one.
- **Daf** gets the room, over a slim playback bar (play, scrubber, back 15). In landscape, controls go
  beside the text. When the daf shows, a second switch on the right picks **Text** (an alef, א) or
  **Printed page** (a page icon), then a full screen button.
- Keep the screen on while the daf is showing.
- **Video:** YouTube's official IFrame player (a `WebView`, or the android-youtube-player library), from the
  place the audio had reached. Audio and video never play together: opening video pauses the audio, and
  leaving it carries the audio on from where the video got to. The daf or description sits under the video
  (beside it in landscape). If YouTube refuses it (error 100, 101, 150), go back to audio and say "This
  video isn't available. Audio only." If audio is started from the lock screen or headphones during a video,
  stay with audio. Never play video in the background.

## Part 5. Daf text and printed page

The masechta and daf come from the title ("Eirachin 12a-12b (Daf Yomi)" → Arakhin 12; "Chullin 141-142"
→ both). Map our spellings to Sefaria's names (Brachos → Berakhot, Shabbos → Shabbat, Succah → Sukkah,
Kesubos → Ketubot, Bava Basra → Bava_Batra, Eirachin → Arakhin, and so on). Shekalim has neither.

- **Text:** for each side a and b:
  `https://www.sefaria.org/api/v3/texts/{Masechta}.{daf}{a|b}?version=hebrew|William Davidson Edition - Vocalized Aramaic&return_format=text_only`
  (URL-encoded; lines are `versions[0].text`; 400 or 404 means no such side). Right to left, four text
  sizes, pinch to change size and re-wrap.
- **Printed page:** `https://www.shas.org/daf-pdf/api/?masechta={name}&daf={n}&amud={a|b}` returns a PDF of
  one side. Shas.org's names are lower case: berachos, shabbos, eruvin, rosh-hashanah, taanis, moed-katan,
  yevamos, kesubos, sotah, bava-kamma, bava-metzia, bava-basra, makkos, shevuos, avodah-zarah, horayos,
  menachos, bechoros, arachin, kereisos, and the obvious ones. Join both sides into one scroll, with pinch
  zoom (`PdfRenderer`).
- Keep both on the phone once fetched, and fetch them when a daf shiur is played or downloaded.
- Show "Pinch to zoom" for 3 seconds or until the first touch.

## Part 6. Daf map: tapping a daf opens a bottom sheet (replaces the small popup)

A `ModalBottomSheet` only as tall as its content (on tablets, a popup by the daf). Title "Chullin 12a–12b",
under it "Not started yet · 46 min" / "40% listened" / "Played · Downloaded" / "Coming soon", and a close
button. Rows in two rounded groups, **name on the left, icon on the right**:

1. **Play** (Pause / Resume / Play Again) with **headphones**; **View Daf** with a **book** (opens the
   printed page full screen); **Play Video** with the **video** icon (opens the player on Video). Leave
   out a row that has nothing to show, especially Play Video when the daf has no video.
2. **Download** / Cancel Download / Remove Download (red); **Bookmark** / **Remove Bookmark** (filled blue
   bookmark); **Mark as Played** / Unplayed.

Choosing a row closes the sheet, with a short snackbar for the second group. A daf not uploaded yet has
only View Daf.

## Part 7. Full screen daf

- The page fills the whole screen with no frame or margin round it. Turn a phone to landscape.
- It opens at a width that stays clear of the camera cutout; pinching can then take it right to every edge,
  including under the cutout (out to half size, in to 6×).
- Only two buttons float on top: at the left, a blue round **headphones** button (pause icon while playing;
  from the daf map it plays that daf), and at the right, ✕. In landscape put them in the side strips beside
  the cutout so they cover no text; otherwise start the page below them.
- Closing goes back **exactly** to where you were: the same rotation (don't force portrait if the phone was
  sideways before), the same page, scroll position and open sheet, and the video if you came from it.

## Part 8. Search and Disclosures

- Search: every typed word must be present, in any order; ignore accents, capitals and the kind of
  apostrophe. With 3 or more letters, add a section **In descriptions** for shiurim not found by title where
  one line of the description has all the words, showing that line under the row.
- More > **Disclosures** ("Sources, licenses and thanks"). These credits are required by the licenses:
  - Text: Sefaria (https://www.sefaria.org/texts/Talmud). William Davidson Edition, Koren Publishers and
    Rabbi Adin Even-Israel Steinsaltz, vowels by Dicta, CC BY-NC 4.0
    (https://creativecommons.org/licenses/by-nc/4.0/).
  - Printed page: HebrewBooks.org (https://www.hebrewbooks.org/shas), Shas.org
    (https://shas.org/dafviewer), Moznaim (הוצאת ח. וגשל). Scanned Shas, redistributed free for
    non-commercial, educational use
    (https://web.archive.org/web/20101028043253/http://hebrewbooks.org/media/terms.html).
  - "The text and pages are free here, for learning only. They may not be sold or used commercially."

## Part 9. Today's daf while you're part way through it

After today's daf starts playing and until it is finished, show on the lock screen: "Today's Daf", the
title, a progress bar, time left, and Pause / Resume. The media notification already does this while
playing, so only add what's missing: keep an ongoing, dismissible notification when playback is paused
part way (on Android 16+, a progress-style Live Update). Remove it when finished or when a new day's daf
arrives.

## Done means

- A half swipe leaves Save and Download open; a full swipe saves; scrolling still works; no swipe plays.
- Closing the app halfway through a shiur and reopening shows it paused at the same place.
- A daf with a video shows Play Video; one without doesn't.
- View Daf opens the printed page edge to edge, pinch zooms, and ✕ returns to the sheet in the same rotation.
- Audio and video are never heard at once.
- With no connection, a daf already opened still shows its text and page.
