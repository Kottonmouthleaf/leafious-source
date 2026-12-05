# Leafious 0.10.0 — by 4Leaf Software & Development

TikTok LIVE alerts, actions, overlays and moderation, inspired by Tikfinity and Streamer.bot.
One codebase builds the **Windows app, Android app and iPhone app**.

## Build it (one click)

| You want | Do this | You get |
|---|---|---|
| **Windows app** | Double-click `BUILD-EXE.bat` | `dist\Leafious_0_4_0_x64-setup.exe` (+ portable zip) |
| **Android app** | Double-click `BUILD-ANDROID.bat` | `dist\Leafious_0_4_0.apk` - copy to your phone, tap to install (allow "install unknown apps") |
| **iPhone app** | Double-click `BUILD-IPHONE.bat` (GitHub's Mac builds it - no Mac needed) | `dist\Leafious_x_y_z_iPhone-unsigned.ipa` |
| iPhone app on your own Mac | `bash tool/setup.sh`, then open `ios/Runner.xcworkspace` in Xcode | Xcode project ready to run / upload |

First runs install the tools they need (one time). If a build fails, send `build-log.txt`.

## Connecting to TikTok (no keys, no websites)

**Built-in connection (default):** type your username (or tap **Sign in with TikTok**) and press
**Connect to my LIVE**. Leafious opens your LIVE page in a hidden in-app browser; TikTok's own page
does the secure handshake and Leafious reads the chat, gifts, likes, follows and shares it receives.
Nothing to sign up for.

**Sign in with TikTok** uses TikTok's real sign-in page inside the app - the password goes only to
TikTok. It fills in your username and photo, and later unlocks replying in chat / moderation.

**Backup relay (optional):** Settings → Connection → Backup relay. A "Get my free key" button opens the
sign-up page inside Leafious with a paste box, so no one has to figure it out alone.

## Multistream chat (ChatLeaf built in)

Connect **TikTok, Twitch, YouTube, Kick and Velora** at the same time from Settings → Accounts & connections.
Twitch, YouTube, Kick and Velora need no login: just type the channel. Everything lands in one Live chat
(color ring + badge per platform), and every platform drives the same actions, alerts, points and overlays:
Twitch bits/subs/gifted subs/raids, YouTube Super Chats/Stickers/memberships, Kick Kicks/subs/hosts/follows.
Live chat has ChatLeaf's views (Questions, New faces, Mods & subs, Gifts & support), search, and 📌
**Show on stream** (double-tap a message) for the Spotlight overlay. Home → Audience shows combined viewers
and the **Stream recap** for Discord.

## What's inside

* **Home** - big Connect button, live status, 8 colour stat tiles, goals, top gifters, recent actions
* **Live chat** - colour-coded feed with avatars, filters (chat / gifts / flagged), test events 🧪
* **Actions** - "when X happens → do Y": gifts (any / specific / N+ coins), follows, shares, joins,
  subs, every N likes, viewer milestones, chat commands & keywords, timers →
  TTS voice, sound, overlay alert, pop-up, points, counters, webhooks. 8 one-tap Quick add templates
* **Sounds & TTS** - read chat out loud (followers only / skip commands), voice speed/pitch,
  7 built-in alert sounds; 11 natural on-device voices (one-time ~305 MB download, then offline)
* **Overlays** - transparent browser sources for OBS / TikTok LIVE Studio: alerts, chat box,
  goal bars, top gifters. Copy-link buttons for this PC or another device on your Wi-Fi
* **Goals** - likes, follows, coins, shares, gifts, joins with live progress bars
* **Viewers & points** - every viewer earns 🍀 points (chat, likes, coins, follows, shares),
  saved between streams, leaderboard, `{points}` in actions (`!points` command included)
* **Giveaway** - keyword entry (`!join`), followers-only option, random draw with sound + overlay
* **Moderation** - blocked words with leetspeak detection; flagged chat is never read aloud or shown on overlays
* Phone layout = bottom tabs; Windows/tablet = side menu with the 4Leaf logo

## Project layout

```
lib/core/            platform-agnostic events + connector interface (add YouTube/Twitch/Kick here)
lib/platforms/tiktok/ TikTok: built-in web connection, backup relay, protobuf decoder
lib/automation/      actions engine (triggers → steps)
lib/features/        TTS, sounds, overlay server, goals/points/giveaway
lib/ui/              screens + 4Leaf neon theme
tool/                one-click build scripts
```

## Updates

Leafious checks for a new version on start and every 6 hours. When one is out, people see an
"Update available" pop-up with what's new and one **Update now** button:
* **Windows:** downloads the new installer, installs it quietly, and reopens Leafious.
* **Android:** opens the download; tap the file and choose Install.
* Settings → Updates has "Check now" and an on/off switch. "Skip this version" is in the pop-up.

Releases are published to github.com/Kottonmouthleaf/leafious-updates/releases (installers only,
no source code). To ship an update: bump `lib/core/version.dart` and `version:` in pubspec.yaml,
build, then publish a release tagged `vX.Y.Z` with the `-setup.exe` and `.apk` attached and the
"what's new" text as the description. 

## Coming next
Reply in chat / mute / ban from Leafious (uses the TikTok sign-in), custom sound uploads,
Minecraft & keystroke actions (Windows), more overlays (wheel, timer, like-jar), YouTube/Twitch/Kick.

## Use Leafious in any streaming app
ChatLeaf → **Use in OBS & more** (or Overlays → **Set up my streaming app**) has steps for OBS Studio, Streamlabs Desktop,
TikTok LIVE Studio, Meld Studio, XSplit, vMix, PRISM and anything that can show a web page, plus Wi-Fi links for a
second PC or phone.

For bots and tools (Streamer.bot, SAMMI, Touch Portal, scripts) while Leafious is running:
- `GET  http://127.0.0.1:21213/events` – live Server-Sent Events (`pchat`, `pevent`, `pviewers`, `pstatus`, `pdelete`)
- `ws://127.0.0.1:21213/ws` – overlay events (alerts, chat, goals)
- `GET  http://127.0.0.1:21213/api/state` – every platform's status
- `POST http://127.0.0.1:21213/api/send` `{"platform":"velora","text":"hi"}` – send chat (this PC only, signed-in platforms)

## Velora sign-in (one-time, for whoever builds Leafious)
Reading Velora chat needs nothing. "Sign in with Velora" (Volts/subs/follows/raids alerts + sending chat) needs the
Leafious app registered once at developer.velora.tv with the redirect URL `http://127.0.0.1:21213/auth/velora`.
Put the Client ID (and secret if Velora gives one) in `lib/core/app_keys.dart`, or in a `keys.json` next to
Leafious.exe / in `%LOCALAPPDATA%\Leafious`: `{ "veloraClientId": "…", "veloraClientSecret": "…" }`.

## New in 0.9
- **Actions with many steps**: wait, video/GIF/picture on stream (My Media + My Actions overlay screens 1-8),
  OBS scene / source show-hide-toggle, send chat, spin a wheel, variables ({var:name}, {counter:name}, {random:1-100}),
  add to a goal, add subathon time, run another action, VTube Studio hotkey, Twitch poll, stream title.
- **Triggers**: hotkeys (work in-game), MIDI pads, Stream Deck / Touch Portal (`/api/run?action=NAME`), tips.
- **Studio page**: Wheel of Actions, subathon timer, Coin Match and Penalty shootout games, My Media, quotes, credits.
- **Overlays**: My Actions, wheel, top gift, top streak, gift counter, last follower/gifter/sub/chatter, subathon,
  points animation, games, credits - all with colors/font/size (Overlays → Customize).
- **Goals**: viewers, subs, Superfans and custom goals.
- **Settings**: OBS (WebSocket), VTube Studio, StreamElements / Streamlabs tips, MIDI, backup & restore,
  Twitch / Kick / YouTube sign-in for sending chat and mod buttons (needs 4Leaf's app keys in keys.json).
