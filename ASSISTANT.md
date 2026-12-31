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

Inside `rc chat`, type commands directly (`play jazz on spotify`) or use the built-in commands:
- `/help` (or `?` on an empty prompt) — shortcuts, commands and examples
- `/clear` (or Ctrl+L) — clear the screen
- `/last` — full output of the last command
- `/history` — recent prompts
- `/repeat` (or `!!`) — run the previous prompt again
- `/status` — RC Assistant settings (`allowUnlock`, `defaultMusicPlayer`, routines)
- `/dry-run` — toggle preview mode
- `/json` — toggle raw JSON responses
- `/examples` (or bare `examples`) — example prompts to try
- `/quit` / `/exit` — leave chat

---

## Interactive chat (`rc chat`)

In a terminal, `rc chat` (or `rc ask` / `rc assistant` with no phrase) opens a styled
chat that keeps your scrollback and selection: the transcript scrolls like any shell
session and the prompt sits below it.

```
rc chat · 192.168.1.2                                          /help for shortcuts

› decrease volume 5%
  ● Decrease volume  button voldown                                    0.6s

› next watch face
  ● Next Watch face  watch face next                                   0.4s
  │ Watch face set to Photos

› open music
  ● Open Music  open com.apple.Music                                   1.1s

──────────────────────────────────────────────────────────────────────────────
› open safari
──────────────────────────────────────────────────────────────────────────────
43 done · 1m 02s                       Tab complete · ↑↓ history · ^R · /help
```

- **One header, no repeated chrome.** The session header prints once. After that only the
  composer is redrawn, in place: a hairline rule, the prompt, a hairline rule and a
  one-line footer. Old prompts and results stay in scrollback, never redrawn.
- **Compact turns.** Each prompt commits a `›` line, one result row per resolved `rc`
  command (`●` green for a step, `✕` red for a failure or a refusal, `▲` amber for a
  dry-run preview or a cancellation) with the rc command beside the title and the
  duration at the right edge. Device output sits under a `│` rail, capped at six rows
  with a `… more · /last for all` hint when the rest is folded away. A prompt that
  resolves to several commands gets one row each, so a multi-step chain reads as one
  turn.
- **Live feedback.** While a command runs, the prompt row shows a braille spinner, the
  phase and the seconds so far (`⠋ Thinking… (0.4s)`). It is replaced in place by the
  result when the command answers.
- **Input.** A raw-mode line editor handles `Ctrl+A`/`Ctrl+E`, `Ctrl+W`/`Ctrl+U`,
  `Ctrl+K`, `Option+Left`/`Option+Right` by word, `Ctrl+L` to clear, `Tab` to complete,
  `↑`/`↓` for history, `Ctrl+R` for a reverse search and `Ctrl+C` to cancel. Ghost text
  from your history or from the slash commands shows dim after what you typed and is
  accepted with `Tab` or `→` at the end of the line. Pasting several lines is bracketed
  and lands as one prompt; it never runs anything.
- **`Ctrl+C`** cancels a running command (shown as `▲ Command cancelled`), clears a
  typed prompt, and on an empty prompt asks once before leaving.
- History is kept between sessions in `~/.rc_chat_history` (override the path with
  `RC_TUI_HISTORY_FILE`); consecutive duplicates are skipped.

### When the plain prompt is used

The styled chat needs a real terminal. `rc chat` keeps the plain `rc> ` prompt, byte for
byte, when input or output is not a TTY (pipes and scripts), when `NO_COLOR` is set,
when `TERM` is `dumb`, when `RC_TUI=0` is exported, or with `--plain`:

```bash
rc chat --plain          # Plain 'rc> ' prompt, even in a terminal
NO_COLOR=1 rc chat       # Plain prompt: no styling at all
echo "open spotify" | rc chat
```

`rc ask "<phrase>"` (a single phrase) never opens the chat.

The layout adapts to the terminal width: below 50 columns the header drops its right
half, the footer hints shorten (`Tab · ↑↓ · /help`, then `/help`, then nothing) and long
titles are cut with `…` rather than allowed to wrap. A resize is picked up on the next
key press: the screen is cleared and the turns of this session are drawn again at the
new width. The terminal is restored (cursor, echo, line mode, bracketed paste) on exit,
on `Ctrl+C` and on errors, and a one-line session summary is printed.

---

## Floating overlay on the phone

`rc assistant talk`, `rc assistant type` and `rc assistant chat` open RC Assistant over any
app, the Home Screen or the Lock Screen:

```bash
rc assistant talk       # Listening as soon as it opens
rc assistant type       # Keyboard up, ready for a command
rc assistant chat       # Chat, kept open for a back-and-forth conversation
```

**Chat** keeps the conversation on screen: every turn is added to the transcript with the
steps it ran, the keyboard stays up for the next message (or tap the mic to dictate one),
and the overlay stays open until you close it or start a New Chat. Closing the overlay
keeps the conversation for the session, so opening Chat again picks up where it left off
until New Chat clears it.

The RC Assistant widget has Talk, Type and Chat buttons (the chat bubble on the small
widget opens Chat), custom widget buttons and triggers can pick **RC Assistant (Chat)**,
and `remotecompanion://assistant?mode=chat` opens Chat from a shortcut or URL.

---

## Supported Voice & Text Commands

### Device Controls & Modes

| Category | Example phrases | Underlying command |
|---|---|---|
| **Flashlight** | `"turn on flashlight"`, `"torch off"`, `"toggle flash"`, `"flashlight max"`, `"set flashlight to 50%"`, `"dim flashlight"`, `"turn on dance party"` | `flashlight ...` / `dance party ...` |
| **Volume & Ringer** | `"set volume to 50"`, `"volume twenty five"`, `"louder"`, `"quieter"`, `"mute phone"`, `"silent mode"` | `volume ...`, `mute ...`, `ringer ...` |
| **Brightness** | `"set brightness to half"`, `"dim screen"`, `"set brightness to 70%"` | `brightness ...` |
| **Radios & Modes** | `"turn off wifi"`, `"enable bluetooth"`, `"disable mobile data"`, `"turn on gps"`, `"flight mode on"`, `"disable low power mode"`, `"enable quiet mode"`, `"turn on dark mode"`, `"turn on rotation lock"` | `wifi`, `bluetooth`, `cellular`, `location`, `airplane`, `low power mode`, `dnd`, `appearance`, `rotate` |
| **Device lists** | `"bluetooth list"`, `"list paired bluetooth devices"`, `"airplay list"`, `"list airplay speakers"` | `bluetooth list`, `airplay list` |
| **Headphones & Audio** | `"noise cancellation on"`, `"enable transparency mode"`, `"play on iphone"`, `"airplay to bedroom speaker"`, `"computer speaker"`, `"connect computer speaker"`, `"disconnect airplay"`, `"move headphones here"` *(AudioHandoff add-on)* | `anc ...`, `airplay connect ...`, `handoff connect` |
| **Timers** | `"set a timer for five minutes"`, `"timer 20 minutes called pasta"`, `"set a timer for 1 hour and 30 minutes"`, `"pause timer"`, `"stop timer"`, `"how much time left on timer"` | `timer ...` |
| **Auto-Lock** | `"set auto lock to 5 minutes"`, `"turn off auto lock"` | `autolock ...` |
| **Navigation & Screen** | `"open control center"`, `"go home"`, `"take a screenshot"`, `"close current app"`, `"press cancel button"`, `"tap romain courtois"`, `"close safari tabs"`, `"clear safari history for today"`, `"open spotify"`, `"kill youtube"` | `open control center`, `home`, `button back`, `screen tap ...`, `screenshot`, `kill current`, `safari close-tabs`, `safari clear-history today`, `open ...`, `kill ...` |
| **Lock / Wake** | `"wake screen"`, `"lock iphone"`, `"unlock iphone"` *(requires Allow Unlock)*, plus reversed forms `"iphone lock"`, `"iphone off"`, `"iphone on"`, `"iphone unlock"`, `"iphone toggle"` / `"toggle iphone"` (wakes when locked, locks when unlocked; never enters the passcode) | `unlock`, `lock`, `lock-toggle` |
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
| **Step / Set / Mute** | `"lower volume of youtube"`, `"lower volume spotify"`, `"raise spotify volume"`, `"set spotify volume to 40%"`, `"youtube volume 75%"`, `"volume 50 music"`, `"100% volume music"`, `"mute youtube"`, `"unmute spotify"` | `mixer volume <up\|down\|mute\|unmute\|pct> -- <target>` |
| **Per-app playback** | `"pause youtube"`, `"resume youtube"`, `"toggle youtube playback"`, `"play pause spotify"`, `"next track on spotify"`, `"next track spotify"`, `"next music"` (now-playing), `"previous track on youtube"`, `"pause web audio"` | `mixer playback <play\|pause\|toggle\|next\|previous> -- <target>` |

### Add-on phrases (any add-on)

An add-on can teach the assistant its own phrases by listing `assistantPhrases` on an action in its
JSON file — no RemoteCompanion change needed. The phrase must match exactly (after the usual
cleanup), `{device}` in a phrase stands for the device being spoken to (so `"move headphones to {device}"`
works on the iPhone and the iPad but not cross-device), and `{input}` can sit at the start, middle,
or end as a whole word to pass the matching words as the action's input (for example
`"play {input} on stream"`). Built-in commands are tried first, except add-on phrases starting with
`play ` are checked before the wildcard default-music-player fallback. Only actions that declare
phrases may run through the assistant or be named in a routine.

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
