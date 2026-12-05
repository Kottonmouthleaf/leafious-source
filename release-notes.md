## What's new in Leafious 0.11.0 — Mobile mode (Android & iPhone)

The Windows version is unchanged. On phones, Leafious is now built for streaming straight from the TikTok / Twitch / YouTube / Kick / Velora app:

- **Four simple tabs:** Live, Actions, After stream, Settings. Overlays, docks, ChatLeaf and OBS parts are hidden on phones.
- **One platform at a time:** pick it, tap Go live.
- **Keeps running in the background** while you're in the live app. On Android your notification / lock screen shows viewers, likes, coins, subathon time and your next goal, with Pause voice, Skip and End buttons.
- **Smart voice line:** big gifts jump the queue, repeated spam is skipped, emoji are not read out.
- **Earbuds-only mode** so viewers never hear Leafious.
- **Spoken subathon and goal callouts:** time added, 60 / 30 / 10 / 5 / 1 minute left, halfway, almost there, goal reached.
- **Check-ins, welcome callouts, coach mode, vibration for big moments and a battery saver.**
- **After stream:** stats, top gifters, recap and a thank-you list you can copy and paste anywhere.
- **Connect by itself** when Leafious opens (optional).

## What's new in Leafious 0.10.1

- **ChatLeaf no longer drops messages.** Any chat message or name with emoji or non-English letters used to cut ChatLeaf (and the OBS chat dock) off for a moment, so messages went missing. Fixed.
- **Quick controls dock** shows your sound and action buttons again.
- **The wheel spins inside Leafious too.** Press Spin (or let an action spin it) and you see the wheel and the result right in the app, as well as in the OBS "Wheel" overlay. The overlay's pointer and result are easier to see.
- **Alerts never vanish:** when no OBS / LIVE Studio overlay is open, alerts and media pop up inside Leafious instead.
- **Report a problem** (Settings): describe what went wrong, then copy the report or save it to your Desktop and send it to 4Leaf.

## Leafious 0.10.0 — the Action Builder

### Fixes from the first live stream
- **TikTok chat no longer drops in and out.** Leafious keeps TikTok's live connection running at full speed in the background, catches every kind of update, and reconnects by itself if the data goes quiet.
- **Chat names:** when TikTok sends a message without a name, Leafious fills it in from people it has already seen (and no longer reads "says …" with no name).
- **Viewer count** now updates every 20 seconds straight from TikTok.
- **Gifts and live stats:** gift combos are always counted and thanked, even when TikTok's "combo finished" signal gets lost.
- The app stays smooth on busy streams (screens redraw 5× a second instead of on every single like).


**Build anything Streamer.bot can do, without the confusing menus.**

- **New 3-column builder:** ① *When this happens* → ② *Do these steps* → ③ *Settings & test*. On a phone it's three tabs.
- **Drag and drop steps** in plain English ("Play sound Coin", "Wait 2 seconds", "Show OBS source Lion").
- **Several triggers per action:** e.g. `!lionking` **or** a Lion gift. Chat commands can have extra names (`lionking, lk`).
- **If / Otherwise:** check the gift's coins, whether the viewer is a mod or sub, a counter, a random chance and more.
- **New steps:** pick one at random, repeat, stop, turn another action on/off, OBS text / filters / mute / record / stream / replay, timeout / ban / delete, press keys, open a website or program, write to a text file.
- **Who can use it:** everyone, followers, subs or mods only.
- **Two cooldowns:** one for everyone and one for the same viewer.
- **Counters and variables are saved between streams.** You can reset them in Studio.
- **▶ Test now fakes the right trigger** (a real `!lionking` chat, the right gift…) and shows what happened.
- **Upload your own:** sounds, pictures, GIFs and videos straight from any step, the Sounds page, My Media, and the overlay styler (use your own logo in alerts).
- Alerts can show your own picture, GIF or video with your own sound.
- Ready-made example: **Lion King (!lionking)** in Quick add.

Everything you already set up keeps working.

**Install:** download `Leafious_0_10_0_x64-setup.exe` below and double-click it.
