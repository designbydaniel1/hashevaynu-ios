# Topics: add or change them from SoundCloud

The app's topics (Shabbos, Tefillah, Pesach…) find shiurim by the words in their titles.
You can add to them, take shiurim out, or make new topics with SoundCloud tags.
No app update is needed: the playlist sync picks tags up within about 2 hours.

On soundcloud.com, open a track or a playlist, choose **Edit**, and add a tag under **Tags**.
Type the whole tag, then press Enter, so it stays one tag.

| Tag | What it does |
| --- | --- |
| `topic: Shabbos` | Puts the shiur in the Shabbos topic. |
| `topic: Shalom Bayis` | No such topic yet: makes a new topic called Shalom Bayis. |
| `notopic: Kashrus` | Keeps the shiur out of Kashrus, if its title matched by mistake. |

- On a **playlist**, the tag counts for every shiur in it.
- A shiur can have several topic tags.
- Names match loosely: `topic: mussar and middos` joins "Mussar & Middos",
  and `topic: Rosh Hashanah` joins "Rosh Hashanah & Yom Kippur".
- A new topic shows up once at least one shiur has its tag. Remove the tags and it goes away.
- `topic:Shabbos` (no space) works too.

Renaming or removing one of the built-in topics still needs an app update
(`FeedPlayer/Services/Topics.swift`).
