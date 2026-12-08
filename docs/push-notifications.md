# Push notifications (OneSignal)

The app sends pushes you write yourself from the OneSignal dashboard. They are separate from the
once-a-day "new shiur" alert, which the app makes on the phone and which doesn't count against them.

## One-time setup (owner)

1. **Apple push key.** At developer.apple.com > Certificates, Identifiers & Profiles > **Keys**, press +,
   name it "OneSignal", tick **Apple Push Notifications service (APNs)**, press **Configure** and choose
   Environment **Sandbox & Production** (not Sandbox: TestFlight and the App Store use Production, and
   OneSignal rejects a Sandbox-only key) and Key Restriction **Team Scoped (All Topics)**, Save,
   Continue, Register, and
   **Download** the `AuthKey_XXXXXXXXXX.p8` file (you can only download it once). Note the **Key ID**.
   This is a different key from the App Store Connect API key the TestFlight job uses.
2. **Turn on Push for the app's ID.** Same site > **Identifiers** > `org.hashevaynu.app` > tick
   **Push Notifications** > Save. (Leave its certificate settings alone; the .p8 key covers it.)
3. **OneSignal account and app.** At onesignal.com, sign up free, then New App > name "Hashevaynu" >
   **Apple iOS (APNs)**. Choose **.p8 Auth Key**, upload the file, and enter the Key ID, your
   **Team ID** (the same as the `APPLE_TEAM_ID` secret) and the bundle ID `org.hashevaynu.app`.
   Skip the SDK setup screens (it's already in the app).
4. **App ID.** OneSignal > Settings > **Keys & IDs** > copy the **OneSignal App ID** (looks like
   `1a2b3c4d-5e6f-…`). Put it in `project.yml` on the `OneSignalAppID:` line (or send it to Claude).
   It isn't secret: it ships inside the app. Don't copy the REST API key anywhere.
5. Run **Upload to TestFlight** and install the new build. Allow notifications when asked, and the
   phone appears under OneSignal > Audience > Subscriptions.

Until the App ID is set, OneSignal stays off and the app works exactly as before.

## Sending a push

OneSignal > Messages > **New Message** > Push:
- **Title** and **Message**
- **Launch URL** (optional), where a tap takes the listener:

| Put in Launch URL | Tapping opens |
|---|---|
| nothing | the app |
| `hashevaynu://donate` | the Donate page |
| a SoundCloud shiur link, e.g. `https://soundcloud.com/user-964674366-190790323/vayeishev-chanukah-5787` | plays that shiur |
| a SoundCloud playlist link, e.g. `https://soundcloud.com/user-964674366-190790323/sets/moonlight2` | that playlist (masechtos open on the Daf tab) |
| `hashevaynu://daf` | plays today's daf |
| any other `https://` link | that web page |

If a SoundCloud link isn't in the app yet (just uploaded), the app fetches the newest playlists and
tries again, and opens the SoundCloud page if it still can't find it. Links that aren't `https` (and
aren't `hashevaynu://`) are ignored.

Instead of Launch URL you can add **Additional Data** with the key `link` and the same kinds of values
(also plain `donate`).

Then **Send now** or **Schedule**. Send to "Subscribed Users" for everyone; to test first, add your phone
as a Test Subscription (Audience > Subscriptions > your device > Add to test subscriptions) and use
"Send to test subscriptions".

## App Store

In App Store Connect > App Privacy, declare **Identifiers > Device ID** (used for App Functionality, not
linked to the user, not for tracking). OneSignal collects a push token and device ID to deliver messages.

## Not yet

- Pictures in pushes (needs a Notification Service Extension).
- Topics, days and times the listener chooses (Day 2 notification center).
