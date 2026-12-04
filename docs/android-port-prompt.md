# Prompt for Gemini: port the iOS tablet, landscape and accessibility pass to Android

Paste everything below the line into Gemini, together with your Android project.
If you build the screens in XML Views instead of Jetpack Compose, add "the app uses XML Views, not Compose" to the end.

---

The iOS version of my app (Hashevaynu, a shiurim / Daf Yomi audio player) just had a tablet, landscape and WCAG 2.1 AA pass. Make the same changes to this Android app. Keep the current look and every current behaviour. Only change what is listed here. Work one section at a time and show me the changed files for each section.

## 1. Colours (WCAG 1.4.3 contrast)

Add these to the theme and use them everywhere described:

| Token | Light | Dark | Use |
|---|---|---|---|
| background | `#F8F6F1` | `#0E1116` | page background |
| surface | `#FFFDF9` | `#1A1E25` | cards, grouped rows |
| brandBlue | `#0062E4` | `#5FA3FF` | links, selected tab, progress (4.5:1+ on background) |
| brandBlueFill | `#0062E4` | `#0062E4` | filled cards and Play buttons (white text is 5.4:1) |
| **secondaryText** | **`#5E5E63`** | `#EBEBF5` at 60% alpha (the dark-mode system grey) | dates, lengths, counts, subtitles, captions, notes |

- Replace every grey or low-opacity secondary text colour (for example `onSurfaceVariant`, `Color.Gray`, or `alpha = 0.6`) with **secondaryText**. The old grey was only 3.3:1 on the light background. The new one is 5.3:1 or better.
- On the blue **Latest shiur**, **Today's daf** and **Support** cards, make all text solid white. Remove any 85% or 90% alpha, which only gave 4.35:1.

## 2. Touch targets (WCAG 2.5.5, Android's 48 dp rule)

Every tappable icon must have a hit area of at least **48 × 48 dp**, even if the icon draws smaller. In Compose, use `Modifier.minimumInteractiveComponentSize()` or `sizeIn(minWidth = 48.dp, minHeight = 48.dp)` on the clickable. This covers:
- the play / pause button inside each episode row
- the mini player's play / pause and skip-30 buttons
- the player's minimize (chevron) button and the spacer that balances it
- the announcement banner's hide / close button
- the close button on the masechta map's daf panel

## 3. TalkBack (WCAG 1.1.1, 4.1.2)

**Episode rows.** Each row must be read as one item:
- Use `Modifier.semantics(mergeDescendants = true)` / `clearAndSetSemantics`.
- The content description is the shiur title. The state description lists the details: speaker / date / length, then "Downloaded" if downloaded, then "Played" or "N percent played".
- The role is Button. Tapping plays the shiur.
- Hide the inner play button from TalkBack.
- Add two custom actions (`CustomAccessibilityAction`):
  - "Play" or "Pause", depending on whether this row is playing now.
  - "Mark as Played" or "Mark as Unplayed".

**Mini player.**
- The cover and title together form one clickable that opens the full player.
- Its content description is "Now playing: {title}". Its click label is "Opens the player".

**Player.**
- The position slider has the content description "Playback position". Its state description is spoken time, for example "12 minutes, 5 seconds of 45 minutes". Add a helper that formats seconds as words (hours / minutes / seconds).
- Hide the separate elapsed and remaining time labels from TalkBack, because the slider already says them.
- The disabled Share button must still be a real, disabled button. Its content description is "Share" and its state description is "Not available for this shiur". Keep it dimmed to 40%.

**Toasts / snackbars.** Every confirmation message (Saved, Downloaded, Marked as played, and so on) must be announced. Use a Snackbar, a live region (`liveRegion = LiveRegionMode.Polite`) or `View.announceForAccessibility`.

## 4. Large text (WCAG 1.4.4)

- Use `sp` for all text, and never set a fixed height on a box that holds text.
- When the user's font scale is 1.5 or higher (`LocalDensity.current.fontScale >= 1.5f`):
  - **Continue listening** cards widen from 270 dp to as much as 360 dp, scaling with the font. Titles may use 4 lines instead of 2.
  - **Playlist tiles** on Home widen from 132 dp to 180 dp, and their titles may wrap freely.
  - The floating mini player title may use 2 lines instead of 1.
- The player's transport icons (back 15, play / pause, forward 30) scale with the font, with caps: skip icons 30 → at most 44 dp, Play button 80 → at most 110 dp.

## 5. Landscape and tablets (WCAG 1.3.4 orientation)

- Remove any portrait lock (`android:screenOrientation`, or `requestedOrientation` in code), so phones also rotate.
- Make sure playback and screen state survive rotation (use ViewModels / `rememberSaveable`).
- Add one app-wide "wide" flag: **true when the window is at least 600 dp wide**, using `currentWindowAdaptiveInfo().windowSizeClass` or `calculateWindowSizeClass` (Medium or Expanded). This is the Android equivalent of iOS's 700 pt. It is true for tablets in either orientation and phones in landscape, and false for phones in portrait and narrow split-screen. Provide it through a `CompositionLocal` so every screen can read it.

When **wide** is true:

| Screen | Narrow (now) | Wide |
|---|---|---|
| Shiurim / Home | stacked | **Latest shiur** card and **Continue listening** side by side in one row. The Latest list is in **2 columns**. |
| Daf | stacked | **Today's daf** card beside the current masechta's progress. The masechtos list is in **3 columns**. |
| Masechta map | 7 dafim across, panel below | **11 across**. The masechta progress and the tapped daf's details sit in a **side panel** on the right. |
| Playlist page | header above list | cover art and Play button on the **left**, shiurim in **2 columns** on the right |
| Saved / Downloaded | 1 column | **2 columns**. Since swipe-to-delete doesn't suit a grid, put **Unsave** / **Remove download** in each row's overflow (⋮) menu as a destructive item. |
| More | 1 column of sections | sections in **2 columns** |
| Search results grid | 2 columns | **3 columns** |
| Topics grid | 2 columns | **4 columns** |
| Player | artwork above controls | in landscape, **artwork on the left, controls on the right**. On tablets, open the player as a large centered sheet or full screen instead of a narrow bottom sheet. |

Limit content width on very wide screens, so rows don't stretch edge to edge.

## Done means

- Accessibility Scanner (Google) reports no contrast or touch-target warnings on Home, Daf, Masechta map, Playlist, Saved, Search, More, Player.
- TalkBack can reach and operate every item above, and reads each episode row as one stop.
- At the largest font size, nothing is clipped or overlapping.
- The app rotates on a phone, and the wide layouts appear on a tablet emulator (for example Pixel Tablet) and on a phone in landscape.
