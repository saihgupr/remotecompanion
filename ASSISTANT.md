# RemoteCompanion Assistant Reference

Control your iPhone in plain English from the terminal, interactive chat, or the HTTP API. RC Assistant parses natural phrasing (including spoken numbers, mild typos, multi-step `"and"` / `"then"` chains, and custom routines) into RemoteCompanion commands and add-on actions.

---

## Quick Start

```bash
rc ask "turn on flashlight"
rc ask --dry-run "lower youtube volume by 20%"
rc ask --json "what's playing on spotify"

rc chat                 # Interactive REPL (also works as `rc ask` with no phrase)
rc assistant            # Opens chat too (same as `rc chat`); `rc assistant status` unchanged
rc chat --dry-run       # Preview parsed commands without running them
```

Inside `rc chat`, type commands directly (`play jazz on spotify`) or use REPL built-ins:
- `dry-run` — toggle preview mode
- `json` — toggle raw JSON responses
- `status` — show RC Assistant settings (`allowUnlock`, `defaultMusicPlayer`, routines)
- `clear` — clear the screen
- `help` / `exit` — show help or quit

---

## Supported Voice & Text Commands

### Device Controls & Modes

| Category | Example phrases | Underlying command |
|---|---|---|
| **Flashlight** | `"turn on flashlight"`, `"torch off"`, `"toggle flash"`, `"flashlight max"`, `"set flashlight to 50%"`, `"dim flashlight"`, `"turn on dance party"` | `flashlight ...` / `dance party ...` |
| **Volume & Ringer** | `"set volume to 50"`, `"volume twenty five"`, `"louder"`, `"quieter"`, `"mute phone"`, `"silent mode"` | `volume ...`, `mute ...`, `ringer ...` |
| **Brightness** | `"set brightness to half"`, `"dim screen"`, `"set brightness to 70%"` | `brightness ...` |
| **Radios & Modes** | `"turn off wifi"`, `"enable bluetooth"`, `"disable mobile data"`, `"turn on gps"`, `"flight mode on"`, `"disable low power mode"`, `"enable quiet mode"`, `"turn on dark mode"`, `"turn on rotation lock"` | `wifi`, `bluetooth`, `cellular`, `location`, `airplane`, `low power mode`, `dnd`, `appearance`, `rotate` |
| **Headphones & Audio** | `"noise cancellation on"`, `"enable transparency mode"`, `"play on iphone"`, `"airplay to bedroom speaker"`, `"disconnect airplay"`, `"move headphones here"` *(AudioHandoff add-on)* | `anc ...`, `airplay ...`, `handoff connect` |
| **Timers** | `"set a timer for five minutes"`, `"timer 20 minutes called pasta"`, `"set a timer for 1 hour and 30 minutes"`, `"pause timer"`, `"stop timer"`, `"how much time left on timer"` | `timer ...` |
| **Auto-Lock** | `"set auto lock to 5 minutes"`, `"turn off auto lock"` | `autolock ...` |
| **Navigation & Screen** | `"open control center"`, `"go home"`, `"take a screenshot"`, `"close current app"`, `"open spotify"`, `"kill youtube"` | `open control center`, `home`, `screenshot`, `kill current`, `open ...`, `kill ...` |
| **Lock / Wake** | `"wake screen"`, `"lock iphone"`, `"unlock iphone"` *(requires Allow Unlock)* | `unlock`, `lock` |
| **Focus & Triggers** | `"turn on sleep focus"`, `"turn off focus"`, `"run bedtime routine"` | `focus ...`, `trigger ...` |
| **Shortcuts** | `"run shortcut morning briefing"` | `shortcut:"..."` |
| **Multi-step** | `"turn on dnd and set brightness to 20% then lock iphone"` | Runs matching steps in sequence |

### Status Queries

Ask about current state without changing anything:
- `"how much battery"`, `"is flashlight on"`, `"is lpm on"`, `"what is the volume"`, `"what is my brightness"`
- `"what focus is on"`, `"how much time left on timer"`, `"what's playing"`
- `"apple watch battery"`, `"is watch charging"`
- `"what is youtube's volume"`, `"check spotify volume"`, `"youtube volume status"`, `"what is web audio volume"`

### System Media Playback

- `"pause music"`, `"resume"`, `"play pause"`, `"next song"`, `"skip this song"`, `"previous song"`
- `"what's playing"`, `"like this song"`, `"love the track"`, `"queue the album"`, `"queue the artist"`
- `"transfer playback to ipad"`, `"pull playback from ipad"`

### Commands on another device (Remote RC Clients)

Name another device that is set up as a Remote RC Client and the command runs there instead of here. Set that device up first: turn its Web UI on, then add it under **Settings > Integrations > Remote RC Clients** (with its API token, if it has one). Give it a name you would actually say — `iPad`, `Desk`, `Bedroom`.

- `"lower the volume of ipad"`, `"set volume to 50 on the ipad"`, `"set ipad volume to 50"`, `"lock the ipad"`, `"wake ipad"`, `"turn on flashlight on ipad"`, `"pause music on ipad"`
- Anything Assistant understands locally can go to the other device the same way, including multi-step chains (`"lower the volume of ipad and lock this phone"` mixes both devices). `"transfer playback to ipad"` and `"pull playback from ipad"` hand playback off as usual, now naming the device.
- The plain words `ipad` / `iphone` work when a set-up device's name contains them, or when only one device is set up. `iphone` and `phone` said on an iPhone still mean this phone, as before.
- Safety rules stay the same on the other device: only allowlisted commands run this way (no respring, root, shell or backups through the assistant), and commands over the network need the Web UI API token.
- Unlocking another device works too (`"unlock iphone"` from the iPad): it uses that device's saved passcode, and the API token stored in its Remote RC Client entry is sent with it, so the other device needs a Web UI API token set for unlocks to go through. `"wake ipad"` only wakes the screen. Status questions about the other device (like `"what is the volume on ipad"`) run there but the reply only confirms it ran — `rc-run` does not bring the other device's answer back yet.
- If the named device is not set up, the reply says so and lists the devices that are.

### Spotify (`Zefy Reborn` add-on)

Requires the Zefy Reborn add-on. Play-by-name commands automatically bring Spotify to the foreground before starting playback.

| Action | Example phrases | Runs |
|---|---|---|
| **Play by name** | `"play jazz on spotify"`, `"play playlist discover weekly on spotify"`, `"discover weekly on spotify"`, `"play album blue on spotify"`, `"play artist miles davis on spotify"` | `open com.spotify.client`, `zefy name ...` |
| **Liked & Random** | `"play liked songs on spotify"`, `"play a random album on spotify"`, `"spotify random playlist"`, `"random on spotify"` | `open com.spotify.client`, `zefy liked songs` / `zefy random ...` |
| **Now Playing** | `"what's playing on spotify"`, `"spotify status"`, `"check spotify"` | `zefy status` |
| **Sleep Timer** | `"set spotify sleep timer to 30 minutes"`, `"set spotify sleep timer to 1 hour"`, `"set spotify sleep timer to 1 hour and 30 minutes"`, `"turn off spotify sleep timer"`, `"spotify sleep timer status"` *(supported durations: `15`, `30`, `45`, `60`, `90` min)* | `zefy sleep <min\|off\|status>` |
| **Shuffle & Repeat** | `"spotify shuffle"`, `"turn on spotify shuffle"`, `"turn off spotify shuffle"`, `"spotify repeat track"`, `"spotify repeat playlist"`, `"turn off spotify repeat"` | `zefy shuffle ...` / `zefy repeat ...` |
| **Like / Unlike** | `"like this song on spotify"`, `"unlike the track on spotify"` | `zefy like like\|unlike` |
| **Album & Artist** | `"open album on spotify"`, `"queue this artist on spotify"`, `"play album next on spotify"` | `zefy album\|artist open\|queue` |
| **Radio** | `"start spotify radio"`, `"spotify radio"`, `"play radio on spotify"` | `zefy radio` |

### Apple Music (`MusicRemote` add-on)

Requires the MusicRemote add-on. Play-by-name commands open Music first when needed.

| Action | Example phrases | Runs |
|---|---|---|
| **Play by name** | `"play miles davis on music"`, `"miles davis on music"`, `"play album kind of blue on apple music"`, `"play song so what on music"` | `open com.apple.Music`, `music name ...` |
| **Queue & Append** | `"queue album on music"`, `"play artist next on apple music"`, `"append artist to queue on apple music"` | `music queue <album\|artist>` / `music append <album\|artist>` |
| **Love** | `"love this song on music"`, `"like this track on apple music"` | `music love` |

### Default Music Player

When you omit the service (e.g. `"play jazz"` or `"play liked songs"`):
- `auto` *(default)*: automatically picks whichever music add-on (`Zefy Reborn` or `MusicRemote`) is installed, or asks you to choose if both are installed.
- `spotify` / `music`: routes bare `"play <name>"` straight to that player.
- Saying `"on spotify"` or `"on music"` always overrides the default for that command.

You can check or change it by voice too: `"what is the default music player"`, `"set default music player to spotify"`.

### Per-App Volume & Playback (`Mixer` add-on)

Requires Mixer with its RemoteCompanion add-on (`mixer`). Common short app aliases like `yt` (`YouTube`) and `web audio` work automatically.

| Action | Example phrases | Runs |
|---|---|---|
| **Query volume** | `"what is youtube's volume"`, `"what is the volume of youtube"`, `"check spotify volume"`, `"youtube volume status"`, `"what is web audio volume"` | `mixer volume -- <target>` |
| **Custom step delta** | `"lower youtube volume by 20%"`, `"lower the volume of youtube by 15"`, `"raise spotify volume by 25%"`, `"turn youtube down by 10%"` | `mixer volume -- <target> -20` / `+25` |
| **Step / Set / Mute** | `"lower volume of youtube"`, `"raise spotify volume"`, `"set spotify volume to 40%"`, `"youtube volume 75%"`, `"mute youtube"`, `"unmute spotify"` | `mixer volume <up\|down\|mute\|unmute\|pct> -- <target>` |
| **Per-app playback** | `"pause youtube"`, `"resume youtube"`, `"toggle youtube playback"`, `"play pause spotify"`, `"next track on spotify"`, `"previous track on youtube"`, `"pause web audio"` | `mixer playback <play\|pause\|toggle\|next\|previous> -- <target>` |

### Add-on phrases (any add-on)

An add-on can teach the assistant its own phrases by listing `assistantPhrases` on an action in its
JSON file — no RemoteCompanion change needed. The phrase must match exactly (after the usual
cleanup), and `{device}` in a phrase stands for the device being spoken to, so
`"move headphones to {device}"` works on the iPhone and the iPad but not cross-device. Built-in
commands are tried first. Only actions that declare phrases may run through the assistant or be
named in a routine.

AudioHandoff uses this: with its add-on installed, `"move headphones here"`,
`"connect headphones to iphone"` (said to the iPhone) or `"move headphones to ipad"` (said to the
iPad) runs `handoff connect`, bringing the managed headphones to that device. Naming a *different*
device — `"connect headphones to mac mini"` said to the iPhone — runs its `handoff summon` action
instead, which sends the mesh summon to that device so it connects the headphones itself (the other
device needs its AudioHandoff updated too, and the Mac app running). The automatic-switching
toggle lives in the add-on too: `"turn on audio handoff"` / `"turn off audio handoff"` run
`handoff switch on` / `handoff switch off`.

---

## Settings & Configuration

### In the App

Open **Settings > RemoteCompanion Assistant** (under Connections) to:
- Pick **Default Music Player** (`Auto`, `Spotify`, or `Music`).
- Toggle **Allow Unlock**.
- View, add, edit, or swipe-to-remove **Routines**.

All three options are also indexed in Settings search.

### Via CLI

```bash
rc assistant status
rc assistant music-player [spotify|music|auto]
rc assistant allow-unlock <on|off>
rc assistant routine list
rc assistant routine set "goodnight" "dnd on; brightness 15; lock"
rc assistant routine remove "goodnight"
```

> **Note:** Changing `allow-unlock` or routines only works on the phone itself (from the app or local `rc` CLI), never over the network.

---

## HTTP API (`/api/assistant`)

When the Web UI server is enabled (`rc webui on`), you can send natural-language commands over HTTP with `GET` or `POST`:

```bash
curl -X POST http://[DEVICE_IP]:8080/api/assistant \
  -H "Content-Type: application/json" \
  -d '{"text":"lower youtube volume by 20%","dryRun":true}'
```

Query parameters (`text`, `query`, `utterance`, `dryrun`, `source`, `token`) work with `GET` or `POST`. Protected commands (such as unlocking or triggers containing privileged actions) require your Web UI API token when called over the network.

---

## Security & Safety

- **Command allowlist**: RC Assistant only plans and executes safe allowlisted commands (`RCAssistantValidateCommand`). Root/shell commands, SSH/MQTT/HA writes, backups, respring, reboot, and shutdown cannot be triggered through `rc ask` or routines.
- **Allow Unlock (off by default)**: Waking the screen (`"wake screen"`) is always allowed, while entering the saved passcode (`"unlock iphone"`) is blocked unless **Allow Unlock** is enabled in Settings or `rc assistant allow-unlock on` and a passcode is saved under **Settings > Security**.
- **Saved routines**: Routine targets are validated with the same allowlist before saving, both in the app and over the CLI.
- **Add-on actions**: an add-on action may run through the assistant only if it declares `assistantPhrases` in its add-on file (see ADDONS.md); every other add-on command is blocked, as before.
