# RemoteCompanion <img src="docs/images/Icon.png" width="80" align="right" alt="RemoteCompanion" />

RemoteCompanion provides fast, scriptable system control for modern rootless jailbreaks. It lets you bind physical gestures and hardware buttons, or send commands remotely from your computer, to trigger system actions, control media playback, and run custom scripts.

> [!IMPORTANT]
> **What's New in v5.0.0**
> - **Rules**: add extra When, If, and Then automations in **Settings > Rules**. Watch any trigger to **Run Instead** (replace its actions) or **Run As Well** (run alongside them) when conditions match, or watch any command or live log line containing text you choose.
> - **Rules from your editor**: the `rc-mcp` server adds `rc_rule` to list, read, write, enable and delete rules without opening the app.
> - **RemoteCompanion Assistant (RC Assistant)**: control your device in plain English with `rc ask`, `rc chat`, `rc assistant` or `/api/assistant`, including Spotify (`Zefy Reborn`), Apple Music (`MusicRemote`), per-app audio (`Mixer`), routines and Settings pages in the app and Web UI.
> - **App Menu Items**: add custom items with SF Symbol icons to any app icon's long-press menu without opening the app.
> - **Wait and Wait Until improvements**: set delays in minutes and hours (`delay 5m`, `delay 2h`), keep the chosen unit on reopen, edit Wait Until time limits in place and choose Continue or Stop on timeout.
> - **New Trigger index, iPad Portrait Top and NFC broadcast**: alphabetical New Trigger sections with the left-edge letter rail, an iPad portrait top-edge buffer in Swipe Triggers, and the `com.saihgupr.remotecompanion.nfc-tag` Darwin notification for other tweaks.
> - **Fixes and polish**: YouTube links open in the YouTube app on iPhone, Control Center reopens during dismiss, swipe trigger overlays stay upright, add-on CLI replies wait 20 s and return resolved subtitles/errors, and Developer Mode is app-only.

<p align="center">
  <a href="https://saihgupr.github.io/remotecompanion/">Official Website</a> •
  <a href="#features">Features</a> •
  <a href="#remotecompanion-assistant">RemoteCompanion Assistant</a> •
  <a href="#web-ui--automations-hub">Web UI Hub</a> •
  <a href="#cli-commands--system-control">CLI Commands</a> •
  <a href="#integrations">Integrations</a> •
  <a href="#installation--setup">Installation</a> •
  <a href="#developer-tools--apis">Developer Tools</a> •
  <a href="#troubleshooting">Troubleshooting</a>
</p>

<p align="center">
  <img src="docs/images/5.0.0/01-whats-new.png" width="180" alt="What's New in 5.0" />
  <img src="docs/images/5.0.0/02-rules-list.png" width="180" alt="Rules list" />
  <img src="docs/images/5.0.0/03-rule-editor.png" width="180" alt="Rule editor" />
  <img src="docs/images/5.0.0/04-rc-assistant.png" width="180" alt="RC Assistant settings" />
</p>

## Features
- **Hardware Triggers**: Bind actions to Power/Volume buttons, Home button, Touch ID (Tap/Hold), or the Ringer Switch.
- **RemoteCompanion Assistant**: Control your device in plain English (`rc ask`, `rc chat`, or `/api/assistant`), including Spotify (`Zefy Reborn`), Apple Music (`MusicRemote`), per-app Mixer volume/playback, custom routines, and a dedicated **Settings > RemoteCompanion Assistant** screen. See [ASSISTANT.md](ASSISTANT.md).
- **Only Unlock Out of Pocket**: an off-by-default option in Settings > Security that makes Unlock Device and lock toggle skip unlocking while the proximity sensor is covered, such as in a pocket.
- **New Triggers**: Airplane Mode On / Off, Physical Orientation (Portrait Up, Landscape Left, Landscape Right, Portrait Upside Down), Rotated to Landscape / Portrait, Find My Sound (with optional silent ping), Incoming Call / Call Started / Call Ended, Battery Level (fires once at 1-100%), and Focus on / off for a chosen Focus or any Focus.
- **Gesture Recorder**: Settings > Gestures records a mix of taps, swipes and scrolls, saves it under a name, and plays it back at 0.5x to 3x. Each recording can be trimmed, re-recorded, replaced, renamed, exported and imported.
- **Multi-Finger Gestures**: tap, swipe in four directions, rotate either way, slide down from the status bar and slide up from the bottom bar, with two to five fingers. Every gesture is a kind plus a count: the New Trigger menu lists the nine gestures by name (Finger Tap, Finger Swipe Left, and so on), asks how many fingers when one is added and opens that count if it already exists, so two-, three- and four-finger versions of one gesture sit side by side without a row per count. Slides fire by distance with a widened landing zone, and an optional Lock Scrolling During Gestures toggle keeps lists still.
- **Compact Layout and Trigger Icons**: Triggers, Select Action and Settings > Banners can each show a grid of tiles instead of a list (Settings > Layout, list stays default). Button and gesture triggers show a small phone or screen-area icon, app triggers show the app icon, and "Screen Gestures" now reads "Status Bar".
- **Copy and Paste Actions**: select actions in a trigger's ••• menu to copy or delete together, then paste into any trigger. An If block brings its whole block, and the clipboard survives closing the app.
- **Loops and Waits**: Repeat and Repeat While blocks, Exit Repeat and Wait Until, with `{round}` for the current round and nesting inside If blocks.
- **Running and Run History**: see what is running now, stop one run or all, follow a run with the current action highlighted, and keep the last 0 to 50 runs per trigger with the actions as they ran.
- **Stop Trigger Picker**: choose the trigger to stop from a searchable list with icons and sections, instead of one long action sheet.
- **Custom Notification Banner Text**: change the title, message and icon of any action's banner in Settings > Notification Banners.
- **Notification Banners on the Lock Screen**: notification banners show over the lock screen, can wait until the screen turns on with Wait Until Screen Turns On, and can wake the screen with the Wake Screen switch.
- **Variables**: the Set Variable action saves a value, `{name}` in action text becomes its value, a Variable condition compares it, and Settings > Variables lists saved values.
- **App Quick Action**: pick an app, then one of its registered shortcuts read live from SpringBoard, with same-type shortcuts told apart and stale entries reported instead of run.
- **Excluded Apps**: Settings > Excluded Apps lists every trigger that has actions and sets the apps where each trigger does not fire.
- **Universal Search**: Instantly find triggers, actions, shortcuts, and devices with integrated search bars in every picker.
- **Cross-Version Support**: Supports iOS 14 through iOS 17, with partial iOS 26 support, across Rootless, Rootful, and RootHide environments.
- **Advanced Automation**: Full support for NFC tags, custom Lua scripts (with `objc_call` support), and native Siri integration.
- **Remote RC Actions**: add another device's IP and Web UI port under Settings > Integrations > Remote RC Clients, then pick any regular action from the normal list and run it there over HTTP, with no SSH or Shortcuts setup.
- **iPad Experience**: Native landscape orientation and optimized layouts for iPad power users.
- **Live Discovery**: Discovery-based live lists for nearby AirPlay and Bluetooth hardware.
- **Trigger Favorites**: Mark any trigger as a favorite for instant access at the top of the picker.
- **Web UI Light Mode**: the Web UI follows system appearance with a full light palette, dark theme unchanged.
- **Web UI Security Hardening**: optional API token in Settings > Web UI > Access (and `rc webui token`) that gates privileged `/api/command` calls, privileged triggers, and TestKit runs. Sensitive secrets in `/api/config` are masked for unauthenticated callers, CORS rejects public web origins, and trigger config is saved with restrictive `0600` permissions.
- **REST API Actions**: Add a **REST API Call...** action to any trigger to call a URL of your choice, with its method, headers and body. Empty by default, so it can call a webhook, a local service, or RemoteCompanion's own API.
- **True Multitasking**: Concurrent server handling powered by GCD—zero battery drain, zero blocking.

---

## Web UI & Automations Hub

Access the desktop-class automation hub at `http://[DEVICE_IP]:8080` from any computer or tablet on your local network.

<p align="center">
  <img src="docs/images/webui.png" width="600" alt="Web UI Interface" />
</p>

<p align="center">
  <img src="docs/images/logs.png" width="380" alt="System & Trigger Logs" />
  <img src="docs/images/health.png" width="380" alt="Device Diagnostics & Health" />
</p>

> [!TIP]
> **To Enable**: Toggle **Web UI** in the RemoteCompanion Settings (Gear icon) or use the command `rc webui on`.

### Key Features
- **Visual Workflow Editor**: Build complex action sequences with an intuitive drag-and-drop interface.
- **Live Device Discovery**: Dynamically search and select installed Apps, nearby Bluetooth hardware, and Wi-Fi networks using integrated search bars.
- **Remote Testing**: Trigger actions and troubleshoot sequences directly from your browser with live execution buttons.
- **One-Tap API Integration**: Every trigger has a dedicated **Copy API Link** button providing a direct URL to fire that trigger from any network-connected hardware or custom scripts.
- **API Link Copying**: In the Web UI, you can swipe any trigger and tap the **Copy** icon to instantly get the full API URL (including your device's IP).
- **Device Diagnostics & Health Dashboard**: Native iOS-styled inset grouped dashboard monitoring battery, storage, RAM, thermal state, uptime, and quick maintenance actions (Respring, UICache, Flush DNS, Clear Logs).
- **Negligible Battery Impact**: The Web UI server is extremely efficient, consuming zero CPU cycles when idle. It uses a background thread with a blocking `accept()` loop that sits dormant until a connection is made.
- **Configuration Management**: Import and export your entire trigger database for easy backups and migration between devices.
- **Running and History**: A Running sheet lists live runs with Stop and Stop All, plus recent runs and the actions each one took.

---

## RemoteCompanion Assistant

<p align="center">
  <img src="docs/images/5.0.0/rc-assistant-demo.gif" width="760" alt="RC Assistant controlling an iPhone from Mac" />
</p>

Speak or type natural-language commands with `rc ask`, `rc chat`, `rc assistant`, or `POST /api/assistant`. In a terminal, `rc chat` has a styled interface: a compact turn transcript, a live spinner while a command runs, a redrawn single-line prompt and footer, ghost-text suggestions, history between sessions and slash commands (`/help`, `/last`, `/repeat`, `/history`, `/clear`). RC Assistant handles spoken numbers, mild typos, multi-step chains (`"and"` / `"then"`), custom routines, and optional add-ons for Spotify (`Zefy Reborn`), Apple Music (`MusicRemote`), and per-app audio (`Mixer`). See **[ASSISTANT.md](ASSISTANT.md)** for the full reference.

```bash
rc ask "turn on flashlight"
rc ask --dry-run "lower youtube volume by 20%"
rc chat
```

### Mac App (macOS)

On macOS 14+, [`tools/mac-rc-assistant/`](tools/mac-rc-assistant/README.md) provides a standalone native Swift + AppKit chat window for the RemoteCompanion Assistant (no web view). It follows system Light and Dark appearance, keeps local conversation history in a sidebar, renders each step's command and output, shows live thinking progress, and lets you pick which `rc` binary to use in Settings (`⌘,`).

- **Build & Install**: `./tools/mac-rc-assistant/build.sh` (test offline with `./tools/mac-rc-assistant/test.sh`, install with `./tools/mac-rc-assistant/install.sh`).
- **Open**: Launch `RC Assistant.app`, run `rc-assistant` (or `rc-assistant <request>` to send immediately), or open `rcassistant://ask?q=...`.
- **Shortcuts**: `⌘N` new chat, `⌘,` settings, `⌘⇧C` copy transcript, `⌃⌘S` toggle sidebar.

<details>
<summary><b>Command Examples (Device, Media, Spotify, Apple Music, Mixer)</b></summary>

- **Device Controls**: `"turn on dark mode"`, `"set brightness to half"`, `"set a timer for 20 minutes called pasta"`, `"open control center"`, `"run bedtime routine"`
- **Status & System Media**: `"how much battery"`, `"how much time left on timer"`, `"pause music"`, `"like this song"`, `"queue the album"`, `"transfer playback to ipad"`
- **Spotify (`Zefy Reborn`)**: `"play jazz on spotify"`, `"discover weekly on spotify"`, `"play a random album on spotify"`, `"what's playing on spotify"`, `"set spotify sleep timer to 30 minutes"`, `"turn on spotify shuffle"`, `"spotify repeat track"`, `"like this song on spotify"`, `"queue this artist on spotify"`, `"start spotify radio"`
- **Apple Music (`MusicRemote`)**: `"play miles davis on music"`, `"queue album on music"`, `"append artist on apple music"`, `"love this song on music"`
- **Per-App Audio (`Mixer`)**: `"what is youtube's volume"`, `"lower youtube volume by 20%"`, `"raise spotify volume by 25%"`, `"mute youtube"`, `"pause youtube"`, `"next track on spotify"`

</details>

<details>
<summary><b>Settings, Routines & HTTP API</b></summary>

- **In the App**: Open **Settings > RemoteCompanion Assistant** to set **Default Music Player** (`Auto`, `Spotify`, or `Music`), toggle **Allow Unlock** (off by default; screen wake works without it), and add, edit, or swipe-to-remove **Routines**.
- **CLI Configuration**:
  ```bash
  rc assistant status
  rc assistant music-player spotify
  rc assistant allow-unlock on
  rc assistant routine set "goodnight" "dnd on; brightness 15; lock"
  rc assistant routine remove "goodnight"
  ```
- **HTTP API**: `GET` or `POST http://[DEVICE_IP]:8080/api/assistant` with `{"text":"what's playing on spotify","dryRun":true}` (respects your Web UI API token over the network).
- **Safety Allowlist**: Only safe allowlisted commands can be run by `rc ask` or saved as routines — shell/root commands, SSH/HA/MQTT config writes, backups, reboot, and respring are always blocked.

</details>

---

## CLI Commands & System Control

> Run `rc help` (or `rc -h`) for this whole list in the terminal, and `rc help <word>` to show only matching commands.

### Media, Sound & Volume
- `rc play` / `rc pause` / `rc playpause` / `rc next` / `rc prev` (or `rc previous`) - Control media playback.
- `rc player queue album` / `rc player queue artist` - Queue the album or artist of whatever is playing, through that app's add-on (Music, Spotify via Zefy Reborn, or AudioStream). Add `--player music|zefy|audiostream` to pick the app by hand.
- `rc player like` (or `rc player love`) - Like or love the song that is playing, through that app's add-on (Music or Spotify). Add `--player music|zefy` to pick the app by hand.
- `rc player transfer [--to <client>]` - Hand off what is playing to another device set up as a Remote RC Client at the same position, wait for it to start (a cold app can take several seconds), line the positions up, and only then pause this one. YouTube is built in via `RCYouTube` (no add-on required, carrying the watch link and seeking to the exact spot); Apple Music hands off via the MusicRemote add-on; Spotify hands off via the Zefy Reborn add-on on both devices.
- `rc player pull [--from <client>]` - Bring what another Remote RC device is playing here at the same position, waiting for the app to start here before pausing that device (YouTube built in; Music via MusicRemote; Spotify via Zefy Reborn on both devices).
- `rc player seek <position>` - Seek the app that is playing, e.g. `rc player seek 1:23`. Transfer and pull use it to line the two devices up; it also takes `--bundle <id> --wait <seconds>` to wait for an app that is still starting.
- `rc player info [--raw]` - What is playing, as JSON. `--raw` adds every key MediaRemote reports, for finding what an app publishes.
- `rc player handoff [--to <client>]` - Check both ends of a transfer or pull without changing playback: what this device has to hand off, and whether the other device answers. `--raw` prints the same as JSON.
- `rc volume 0-100` - Set volume level.
- `rc volume up [N]` / `rc volume down [N]` - Step volume up or down by N percent (default is 1 native step) and return the resulting volume percentage (e.g. `Volume: 45%`).
- `rc mute [on|off|toggle|status]` - Control media mute state.
- `rc ringer [silent|ring|toggle]` - Control Silent Mode / Ringer Switch state.
- `rc ringer volume 0-100` - Set ringer volume percentage.
- `rc haptics [always|silent-only|ring-only|never]` - Set system haptics mode.
- `rc anc [on|off|transparency]` - Control headphone ANC (requires Sonitus).

> **Trying a handoff with an iPhone and an iPad:** both need this build. Turn on the Web UI on each, add the other under **Settings > Integrations > Remote RC Clients** (its address and port, and its API token if one is set), then play a YouTube video on one and run `rc player handoff`. `rc player transfer` sends it and seeks the other device to the same point; `rc player pull` on the other brings it back. Test Kit's **Handoff** suite runs the same two-device check on each device.

### Device Control
- `rc lock` - Lock the screen.
- `rc unlock [pin]` - Wakes and unlocks the device (or wakes screen if pin omitted). With Settings > Security > Only Unlock Out of Pocket on, it skips the unlock while the proximity sensor is covered.
- `rc lock-toggle [pin]` / `rc lock toggle [pin]` - Toggle screen lock/unlock state (unlocks with optional passcode if locked).
- `rc autolock [toggle|30s|1m|2m|3m|4m|5m|never|off]` / `rc display sleep [duration]` / `rc display time off` - Configure display sleep / auto-lock timeout.
- `rc timer <duration|stop|pause|resume|status> [--label "Name"]` - Start (e.g. `20m`, `1h30m`, `45s`, `20:00`), pause, resume, stop, or inspect a real Apple Clock timer (mirrors to Lock Screen and Apple Watch).
- `rc button [power|lock|home|volup|voldown|mute]` - Simulate physical button presses.
- `rc brightness 0-100` - Set screen brightness.
- `rc brightness up [N]` / `rc brightness down [N]` - Step screen brightness up or down by N percent (10 by default) and return the new level (e.g. `Brightness: 60%`). `rc brightness` or `rc brightness status` prints the current level.
- `rc flashlight [on|off|toggle|status] [level]` - Control the torch. A level is 0-100, a fraction like 0.5, or `low`, `medium`, `high`, `max`; `up [N]` and `down [N]` step it from the current level (25 by default). `torch` and `flash` take the same options.
- `rc dance party [on|off|status]` - Run the torch in time with the music playing in the room. Bare `rc dance party` toggles it, `on` starts it and `off` stops it. It follows the bass through the microphone, so headphones or Bluetooth mean nothing to follow, and it stops after about 15 seconds of quiet or a 15 minute timeout.
- `rc rotate [lock|unlock|toggle]` - Orientation lock control.
- `rc orientation rotate <clockwise|counterclockwise>` - Turn the screen a quarter turn from where it is now, in the direction you choose. It holds the same way `orientation set` does.
- `rc orientation set <portrait|landscape left|landscape right|portrait upside down|auto>` - Turn the screen to that orientation; it holds while rotation lock is on, otherwise the phone takes over when moved. *(First done on iOS by ichitaso's UIRotation for Activator.)*
- `rc appearance [dark|light|toggle]` - Set light/dark appearance.
- `rc night shift [on|off|toggle|status]` - Turn Night Shift on or off; `rc night shift warmth [0-100]` sets how warm it is.
- `rc dnd [on|off|toggle]` - Toggle Do Not Disturb.
- `rc assistive touch [on|off|toggle|status]` - Turn the AssistiveTouch on-screen button on or off.
- `rc low power mode [on|off|toggle]` - Toggle battery saver.
- `rc airplane [on|off|toggle]` - Control Airplane Mode.
- `rc haptic [light|medium|heavy|double|triple|success|warning|error|long]` - Play a haptic pattern.
- `rc haptic pattern <steps>` - Play your own pattern: `light`, `tap`, `heavy` or `hold:<ms>`, with pauses in milliseconds between them (e.g. `rc haptic pattern tap 120 tap 300 hold:400`).
- `rc screenshot` - Screenshot.
- `rc screenrecord [toggle|start|stop|status]` - Native SpringBoard screen recording control.
- `rc snapper [open|freeze|instant|close]` - Direct Snapper 2 / Snapper 3 overlay trigger.
- `rc control-center` - Opens the system Control Center.
- `rc notification-center` - Opens Notification Center, or closes it when it is open.
- `rc switcher` - Opens/toggles the App Switcher.
- `rc spotlight [toggle|open|close]` - Open or close Spotlight.
- `rc reachability [toggle|on|off|status]` - Slide the screen down within reach.
- `rc previous app` / `rc last app` - Returns to the previously active application.
- `rc vibration [silent-toggle|ring-toggle]` - System "Vibrate on Silent/Ring" settings.

### Tweaks
The switches in Settings > iOS Tweaks, also on the Web UI's Tweaks screen. Every switch is off by default.
- `rc tweaks` - List every Tweaks switch and whether it is on.
- `rc tweaks wake-on-power [on|off|toggle]` - Keep the screen dark when a charger connects or disconnects while the display is off or dimmed.
- `rc tweaks power-haptics [on|off|toggle]` - Stop the charging vibration and chime when power connects.
- `rc tweaks unlocked-vibration [on|off|toggle]` - Stop notification vibration while the phone is unlocked; banners, sounds, and urgent alerts still work.
- `rc tweaks watch-notify [on|off|toggle]` - Send notifications to the Apple Watch while the iPhone is unlocked.
- `rc tweaks hide-watch-airplane-alerts [on|off|toggle]` - Hide the notification that says the iPhone could not turn Airplane Mode on or off on Apple Watch.
- `rc tweaks keep-audio [on|off|toggle]` - Keep supported video app audio playing when the phone or iPad locks, the way Picture in Picture does.
- `rc tweaks hide-assistive-touch [on|off|toggle]` - Keep AssistiveTouch running but hide its floating button, so a connected accessory keeps working without the button on screen.
- `rc tweaks all on|off` - Set every switch at once.

### Apps, URLs & Shortcuts
- `rc nav <triggers|settings|ha|km|mqtt|add|advanced|testkit>` - Navigate directly to any RemoteCompanion panel or trigger editor (supports `remotecompanion://` deep linking URL scheme).
- `rc open <alias|bundleID>` (e.g., `youtube`, `spotify`, `settings`, `messages`, `home`, `photos`, `camera`, `clock`, `maps`, `calendar`, `weather`, `notes`, `reminders`, `appstore`, `mail`, `music`, `phone`, `stocks`, `calculator`, `tv`, `wallet`, `facetime`, `files`).
- `rc kill <alias|bundleID>` - Force close an app.
- `rc kill current` - Force close the currently focused app.
- `rc shortcut -r "Name" [-i] [-p "Input"]` - Run any Shortcut (`-i`: silently, without the Shortcuts progress on screen).
- `rc open settings <page>` - Open a page of the Settings app, such as `wifi`, `battery` or `location`. `rc open settings list` lists them.
- `rc url "https://google.com"` - Open any link (with smart unlock). Add `--incognito` to open it in a Safari private tab.
- `rc safari close-tabs` - Close all Safari tabs.
- `rc safari clear-history <last-hour|today|today-and-yesterday|all-time>` - Clear Safari browsing history for that range.
- `rc spotify <playlist|album|artist> <id>` - Play specific Spotify content.
- `rc spotify play` - Resume Spotify playback.

### Connectivity
- `rc wifi [on|off|toggle]` / `rc cellular [on|off|toggle]` / `rc bluetooth [on|off|toggle]` / `rc location [on|off|toggle]`
- `rc wifi [off|toggle] until tomorrow` - Turn Wi-Fi off the way Control Center does: it disconnects, and iOS turns it back on the next day.
- `rc bluetooth [connect|disconnect] <name>` - Connect or disconnect a paired Bluetooth device, classic or low-energy. Low-energy accessories are paired in Settings > Bluetooth, or Settings > Accessibility > Touch > AssistiveTouch > Devices; pair a new one once there, because iOS does not let an app pair an accessory. Disconnecting a low-energy one turns off Allow New Connections until the next `bt connect`, which is how iOS keeps the link down.
- `rc bluetooth [off|toggle] until tomorrow` - Turn Bluetooth off the way Control Center does: accessories disconnect, and iOS turns it back on the next day.
- `rc bluetooth list` - List the names of paired Bluetooth devices, classic and low-energy.
- `rc airplay list` - See speakers and their UIDs.
- `rc airplay connect <name|UID>` - Stream audio to an AirPlay receiver.
- `rc airplay iphone` - Play audio back on the device's own speaker (iPhone or iPad), out of AirPlay speakers or CarPlay.
- `rc airplay disconnect` - Stop AirPlay streaming (the same as `airplay iphone`).

### Text & Notifications
- `rc type "Text"` - Type text (supports symbols).
- `rc paste "Text"` - Paste into clipboard.
- `rc toast "Title" ["Subtitle"] ["SF Symbol"]` - Display a notification banner. *(Use single quotes if passing special characters like `!` to prevent shell history expansion).*
- `rc notify "Title" ["Message"] [--urgent] [--remove-after SECONDS] [--image "sf:NAME"|"app:BUNDLE"] [--image-url URL] [--wait SECONDS]` - Post a standard iOS notification (banner, sound, Notification Center), also when the app is closed. `--urgent` makes it Time Sensitive; `--remove-after` takes it out of Notification Center after that many seconds; `--image` shows a symbol or an app's icon in place of RC's; `--image-url` attaches a photo from the web, shown beside the notification and larger when it is held; `--wait` waits for a tap, button, clear or the time limit and prints the answer (in a trigger it becomes `{notify_response}`). Allow notifications for RC when asked (the first Notification action you save asks).
- `rc notify clear` - Remove all of RC's notifications from Notification Center.
- `rc clear notification [--all] [--app BUNDLE|rc] [--text TEXT] [FILE.txt|TEXT...]` - Clear notifications across any app or selected apps, optionally matching text in their title, subtitle, or message (accepts inline filter phrases or a line-by-line `.txt` file).
- **Notification triggers**: New Trigger > Notification Tap lists your Notification actions and their buttons (shown when the notification is held); the actions you give one run when the notification is tapped or the button pressed, with RC closed. They're listed under Notifications. In commands, `--tap ID` on `notify` runs the trigger `notiftap_ID`, and `--button "ID|Name|flags"` (flags `red`, `unlock`) adds a button that runs `notifbtn_ID`.
- `rc key <hex>` - Specific keyboard keys (e.g., `0x04` for 'A', `0x28` for Enter).
- `rc log` - View the RemoteCompanion server logs.

### Status & Queries
- `rc volume` - Returns current volume %.
- `rc app` - Returns foreground app bundle ID.
- `rc is-locked` / `rc lock status` - Returns `locked` or `unlocked`.
- `rc now-playing` - Returns the title and artist of what is playing, or `Nothing Playing`, also once it has been paused for ten minutes.
- `rc player status` - Returns detailed playback state (`Playing`, `Paused`, `Stopped`, etc.).
- `rc mute status` - Returns current media mute state and level.
- `rc logs` - Stream live debug logs from the device (tail `/tmp/remotecommand.log`).
- `rc vibration [silent-status|ring-status]` - Check current system vibration state.
- `rc orientation status` - Returns `PORTRAIT` or `LANDSCAPE`.
- `rc control center status` - Returns `OPEN` or `CLOSED`.
- `rc notification center status` - Returns `OPEN` or `CLOSED` (`CLOSED` on the lock screen).
- `rc island` - Show what is currently in the Dynamic Island.
- `rc rotate status` - Returns orientation lock state.
- `rc dnd status` - Returns Do Not Disturb state.
- `rc lpm status` - Returns Low Power Mode state.
- `rc airplane status` - Returns Airplane Mode state.
- `rc wifi status` / `rc cellular status` / `rc bt status` / `rc location status` - Returns connectivity and GPS states.
- `rc flashlight status` - Returns torch state and brightness, e.g. `Flashlight ON (75%)`.
- `rc proximity` - Returns `near` or `far`. *(Note: iOS powers off the sensor when the screen is asleep. To test manually while the screen is awake, run `rc proximity on` to force it active, then `rc proximity off` to disable it.)*

### System & Diagnostics
- `rc uicache` - Refresh the icon cache.
- `rc widget show <widget>` - Show a widget in the stacks that have it, by its name, such as `rc widget show Home` or `rc widget show Weather`. With `--on home`, `--on today` or `--on control`, only on the Home Screen, in Today View or in Control Center.
- `rc widget next` / `rc widget previous` - Show the next or the previous widget in a stack, also with `--on`.
- `rc widget stacks` - List the widget stacks, with the ID of each for `--on`, such as `--on control:1`.
- `rc widget refresh` - Read the values on widgets again now, for example at the end of a script that changes one.
- `rc widget icon <button> <symbol> [color]` - Change the icon of a widget button, by its name, such as `rc widget icon "Front Door" lock.fill green`. The symbol is an SF Symbol. Variables work in every part, such as `{door_icon}`.
- `rc widget color <button> <color>` - Change its color: blue, indigo, purple, pink, red, orange, yellow, green, mint, teal, cyan or gray.
- `rc widget reset <button>` - Return to the icon and color from the settings.
- `rc respring` - Restart SpringBoard.
- `rc safemode` - Enter Safe Mode (tweaks disabled).
- `rc ldrestart` - Soft-reboot the device.
- `rc userspace-reboot` - Restart userspace.
- `rc reboot [ask|now]` / `rc shutdown [ask|now]` - Reboot the device or turn it off, which turns the jailbreak off. Asks on the device first unless you add `now`.
- `rc webui [on|off|status]` - Enable, disable, or check the status of the Web UI server.
- `rc webui access [any|networks|local]` - Limit where the Web UI can be reached from (default `any`).
- `rc webui wifi` - Show the current Wi-Fi network name (used for Trusted Networks access).
- `rc focus [on|toggle] <name>` / `rc focus off` / `rc focus status` - Set or query a Focus mode.
- `rc focus [on|toggle] <name> for <time>` / `until evening` / `until morning` / `until leave` - Turn a Focus on for a while (`for 1h`, `for 90m`), until 7 PM or 7 AM, or until you leave this location.
- `rc stop trigger <key>` - Cancel another trigger's running sequence.
- `rc button triggers pause [minutes]` / `rc button triggers resume` - Temporarily return buttons and gestures to stock behavior.
- `rc nfc scanner [pause|resume|toggle]` - Pause or resume NFC tag scanning.

### Backup
- `rc export [path]` - Export the same JSON as Settings > Backup > Export Configuration. The file lands wherever `rc` runs, on your computer or on the device over SSH.
  ```bash
  rc export                    # ./rc_config_20261111_0716.json
  rc export ~/Desktop          # ~/Desktop/rc_config_20261111_0716.json
  rc export ~/Desktop/rc.json  # ~/Desktop/rc.json, overwrites if it exists
  ```
  The export includes any saved passwords and tokens in plain text (Home Assistant, Keyboard Maestro, MQTT, SSH, and the Web UI API). Only the integrations you have set up are included. Keep backups private and treat them like passwords.

<details>
<summary><b>Hardware Triggers Reference (Tweak App)</b></summary>

Configure these in the `RemoteCompanion` app for custom action sequences. Tip: **Long-press** any trigger in the app to instantly test and run its assigned actions.

- **Hardware Buttons**:
  - **Power**: Double-tap, Long-press, **Triple/Quadruple click**, or **Power + Volume Up/Down** combos.
  - **Volume**: Long hold Up/Down (0.3s), **Volume Up + Down** combo, or sequential **Volume Up then Down** / **Volume Down then Up** one-handed pocket gestures.
  - **Home**: Double-tap (Touch ID), Double, Triple, or Quadruple click, **Hold**, or **Home + Power** combo.
  - **CarPlay**: Connected / Disconnected triggers.
  - **Apple Watch**: Ping iPhone (tap or hold Ping on a paired Watch).
- **Touch ID Sensor**: **Single Tap** and **Hold (Rest Finger)** triggers. They stay quiet while iOS asks for a fingerprint itself, such as an App Store purchase, Apple Pay, an app's password sheet, or Settings > Touch ID & Passcode, where resting a finger shows the box it belongs to.
- **NFC Triggers**: Scan physical NFC tags to run actions on screen wake (Optional toggle in Settings).
- **Ringer Switch**: Mute, Unmute, or Toggle triggers.
- **Gestures**: 
  - **Status Bar**: Hold (Left/Center/Right), Double-Tap, Swipe Left/Right, or a multi-finger slide down (2-5 fingers).
  - **Edge Gestures**: Vertical swipe on left/right edges.
  - **Multi-Finger**: Tap, Swipe Left/Right/Up/Down, Rotate Clockwise/Counter-Clockwise, Top Slide Down and Bottom Slide Up, each at 2, 3, 4 or 5 fingers. The New Trigger menu lists them by name and asks how many fingers when one is added, so a three-finger version needs no two-finger one first and each count is its own trigger. Change the count later from the trigger's More menu or the **Fingers** button on the actions screen; its actions, name and history move with it.
  - **Bottom Bar Gestures**: Swipe Left/Right, **3-Zone Swipe Up** (Left 33%, Center 34%, Right 33%), **3-Zone Swipe Down** in place of Reachability (needs Reachability on in Settings > Accessibility > Touch), or a multi-finger slide up (2-5 fingers).
- **Motion Gestures**:
  - **Shake**: Fire actions when the device is physically shaken.
- **System Events**:
  - **Scheduled**: Run actions at specific times (e.g., Daily at 4 PM).
  - **WiFi/Bluetooth**: Trigger actions on network or device connectivity.
  - **App Launch**: Fire actions when a specific app is opened.
  - **App Exit**: Fire actions when a specific app is switched away from.
  - **Long Press App Icon**: Fire actions when an app's icon is long pressed on the Home Screen. One app or several, and the normal Haptic Touch menu and drag still work.
  - **Audio Output**: Fire actions when an AirPlay, Bluetooth, or iPhone output is set or unset.
  - **Calls**: Incoming Call, Call Started and Call Ended, for Phone, FaceTime and other calling apps.
  - **Battery Level**: Fire once when the battery drops to or rises to a chosen level from 1 to 100%.
  - **Focus**: Run when a chosen Focus, or any Focus, turns on or off.
  - **Airplane Mode**: Airplane Mode On and Airplane Mode Off, when Airplane Mode flips on or off.
  - **Camera**: Camera Started and Camera Stopped, when an app starts or stops using a camera.
  - **Find My Sound**: Run when Play Sound is sent to the phone from Find My or iCloud.com.
  - **Rotation**: Rotated to Landscape / Portrait, after a half-second settle. These follow the screen, so orientation lock and the app in front decide when they fire.
  - **Physical Orientation**: Portrait Up, Landscape Left, Landscape Right or Portrait Upside Down, from the accelerometer, so it fires however the phone is actually held even with orientation lock on. Face up and face down are ignored.
  - **Action Sequence Edited**: Run when any trigger's actions change, including this trigger's own, with an optional debounce (15 seconds by default) so a run of edits runs it once.

</details>

<details>
<summary><b>Blacklist (App Exclusion)</b></summary>

RemoteCompanion includes a blacklist system to prevent hardware triggers and gestures from firing while specific apps are in the foreground. This is useful for avoiding conflicts with apps that use the same buttons or gestures (e.g. games, camera apps).

Use the `rc blacklist` command to manage the list:
- `rc blacklist list`: View currently blacklisted bundle IDs.
- `rc blacklist add <bundleID>`: Add an app to the blacklist (e.g. `rc blacklist add com.apple.camera`).
- `rc blacklist remove <bundleID>`: Remove an app from the blacklist.
- `rc blacklist reset`: Reset the blacklist to the factory defaults.

</details>

<details>
<summary><b>Conditional Actions & Proximity Rules</b></summary>

Combine status queries with actions for smart automation:
- **Pocket/Proximity-Awareness**: `If Proximity Sensor is Near (Covered / Pocket)` -> `Skip Action` (perfect for preventing accidental pocket flashlight activation).
- **Orientation-Awareness**: `If Orientation is Landscape` -> `Flashlight Toggle`.
- **Bluetooth/Wi-Fi State**: `If Wi-Fi is OFF` -> `Wi-Fi ON`.
- **Time of Day**: `If Time is Between 22:00 and 07:00` -> `Do Not Disturb ON`.
- **Variables**: `If Variable score is above 10` -> `Notification Banner "High score"` (set with the Set Variable action, used as `{score}` in action text).

> [!NOTE]
> **Proximity Sensor Cooldown**: To conserve battery, the proximity sensor is only powered on dynamically during button holds and is shut off immediately on release. Due to iOS kernel-level hardware power-gating, rapid consecutive clicks (within ~5 seconds) may temporarily bypass proximity evaluation until the sensor's hardware cooldown window resets.

</details>

<details>
<summary><b>Backup & Export CLI Commands</b></summary>

### Configuration Export & Import
- `rc export [path]` - Save everything on the device in one JSON file: settings, integrations, triggers, add-ons, gestures, notification filters, variables and the app blacklist. Import it from Settings > Backup > Import Configuration, or with `rc import`.
  ```bash
  rc export                    # ./rc_export_20261114_1500.json
  rc export ~/Desktop          # ~/Desktop/rc_export_20261114_1500.json
  rc export ~/Desktop/rc.json  # ~/Desktop/rc.json, overwrites if it exists
  ```
- `rc import <path>` (or `rc restore <path>`) - Put an exported configuration file back on the device exactly as it was.

The exported JSON file is plain text and holds your passwords and tokens. Keep it private.

### IAmLazy Tweak Backups
Requires `me.lightmann.iamlazy-cli` (`/var/jb/usr/local/bin/ial`) on the device.
- `rc backup [path]` - Run an IAmLazy standard tweak backup on the device, verify the archive size after copying it to your Mac, and delete the `.tar.gz` from the device.
  ```bash
  rc backup                    # ./IAL-20261114_1.tar.gz
  rc backup /Volumes/Backups   # /Volumes/Backups/IAL-20261114_1.tar.gz
  rc backup ~/Desktop/my.tar.gz
  ```
- `rc pull-backup [dir]` - Move the newest existing IAmLazy archive (`.tar.gz`, or `.tar.xz` from older versions) from the device to `<dir>` (default: `~/Desktop/RC-Backups/iamlazy`), deleting it from the device once verified.
- `rc ialazy backup` - Start an on-device IAmLazy backup in the background (leaving the `.tar.gz` on the device).
- `rc ialazy list` - List `.tar.gz` archives currently in the device's IAmLazy backup folder.

</details>

<details>
<summary><b>Integrations CLI Commands (HA, Keyboard Maestro, MQTT)</b></summary>

### Home Assistant
- `rc ha toggle <entity_id>` - Toggle a Home Assistant light, switch, or entity (e.g. `rc ha toggle light.bedroom_lights`).
- `rc ha turn_on <entity_id>` / `rc ha turn_off <entity_id>` - Turn on or off a Home Assistant entity.
- `rc ha call <domain.service> <entity_id>` - Call any Home Assistant service (e.g. `rc ha call light.turn_on light.bedroom_lights` or `rc ha call scene.turn_on scene.movie_night`).
- `rc ha raw <domain.service> <json_payload>` - Send custom JSON payloads to any Home Assistant service endpoint (e.g. `rc ha raw light.turn_on '{"entity_id":"light.bedroom","brightness":200}'`).

### Keyboard Maestro
- `rc km trigger <macro_name_or_uuid> [value]` - Trigger a Keyboard Maestro macro on your Mac by Name or UUID (e.g. `rc km trigger "Sleep Display"` or `rc km trigger 12345678-ABCD-EF01-2345-6789ABCDEF01 "MyParam"`).
- `rc km url <web_trigger_url>` - Trigger a full Keyboard Maestro Web Server action URL (e.g. `rc km url "http://192.168.1.50:4490/action.html?macro=Sleep%20Display"`).

### MQTT
- `rc mqtt pub <topic> [payload]` / `rc mqtt publish <topic> [payload]` - Publish messages to an MQTT broker (e.g. `rc mqtt pub "home/livingroom/light/set" "TOGGLE"` or `rc mqtt pub "remotecompanion/device/ping"`).

</details>

---

## Integrations

<details>
<summary><b>Home Assistant Integration</b></summary>

### 1. Controlling Home Assistant from RemoteCompanion

Enable two-way automation between your iOS device and Home Assistant:

1. In the Web UI or iOS App, go to **Settings** &rarr; **Integrations** &rarr; **Home Assistant**.
2. Toggle on **Enable Home Assistant**.
3. Enter your **Server URL** (e.g., `http://192.168.1.100:8123`) and a **Long-Lived Access Token** (generated under your Home Assistant Profile &rarr; Long-Lived Access Tokens).
4. Click **Test Connection** to verify setup.

<p align="center">
  <img src="docs/images/4.1.0/05_home_assistant.png" width="220" alt="Home Assistant Setup" />
</p>

Once configured:
- Use **Control Home Assistant Entity…** in any trigger sequence to search and select entities (lights, switches, scenes, scripts, automations, locks) with live state badges and quick action options (Toggle, Turn On, Turn Off), or enter custom commands manually.
- Execute HA commands directly via CLI: `rc ha toggle light.bedroom_lights`, `rc ha call light.turn_on light.bedroom_lights`, or `rc ha raw light.turn_on '{"entity_id":"light.bedroom","brightness":200}'`.

### 2. Controlling RemoteCompanion from Home Assistant

Control your iPhone or iPad directly from Home Assistant via SSH `shell_command`:

```yaml
shell_command:
  iphone_remote: >
    ssh -o "StrictHostKeyChecking=no" mobile@YOUR_IPHONE_IP "rc {{ cmd }}"
```
Then call it in automations or scripts:

```yaml
service: shell_command.iphone_remote
data:
  cmd: 'play'
```

Alternatively, call the Automations API endpoint: `http://[DEVICE_IP]:8080/api/command?cmd=lock`.

</details>

<details>
<summary><b>Keyboard Maestro Integration</b></summary>

### Controlling Keyboard Maestro from RemoteCompanion

Trigger macros on your Mac directly from iPhone hardware gestures, buttons, NFC tags, or scripts:

1. In Keyboard Maestro on your Mac, open **Preferences** &rarr; **Web Server** and check **Enable Web Server**.
2. Note your Mac's IP address and Port (default: `4490`), and set a Username/Password if desired.
3. In the RemoteCompanion Web UI or iOS App, go to **Settings** &rarr; **Integrations** &rarr; **Keyboard Maestro**.
4. Toggle on **Enable Keyboard Maestro**.
5. Enter your **Web Server URL** (e.g., `http://192.168.1.50:4490`) and optional **Username** and **Password** (supports HTTP Basic Authentication).
6. Click **Test Connection** to verify connectivity.

<p align="center">
  <img src="docs/images/4.1.0/06_keyboard_maestro.png" width="220" alt="Keyboard Maestro Setup" />
</p>

Once configured:
- **Visual Macro Picker**: Open **Keyboard Maestro: Trigger Macro…** in the action picker to browse and search all macros categorized by group, with instant live filtering and parameter selection.
- **Parameter Support**: Tapping or long-pressing any KM action in an action sequence allows you to edit or remove its `%TriggerValue%` parameter, test execution immediately, or switch to a different macro.
- **CLI & Scripts**: Execute KM commands directly via CLI: `rc km trigger "Sleep Display"` or `rc km "My Macro Name" "Optional Value"`.

</details>

<details>
<summary><b>Remote RC Clients</b></summary>

### Running actions on another iPhone or iPad

1. On the other device, turn on **Settings > Web UI** and note its IP address and port (`8080` by default).
2. In the RemoteCompanion iOS App, go to **Settings &rarr; Integrations &rarr; Remote RC Clients** and tap **+**.
3. Enter a name, the device's address and port, and the other device's Web UI API token if it has one.
4. Tap **Test Connection** to check that the Web UI answers.

To run something there, add a **Remote RC: Run Command...** action to any trigger. Pick the client, then pick from the normal action list: media, lock, volume, shortcuts, camera, and the rest are all available. The action is saved as `rc-run <clientId> <command>`.

The Assistant understands the device's name too: on the iPhone, `rc ask "lower the volume of ipad"` lowers the iPad named in Remote RC Clients. See [ASSISTANT.md](ASSISTANT.md).

- The target device only needs Wi-Fi and its Web UI enabled, no SSH or Shortcuts setup.
- Privileged commands (`root`, `exec`, `ssh-run`) need the target's API token.
- The token is stored in the shared config (mode `0600`) and masked in `/api/config` for unauthenticated callers.

</details>

<details>
<summary><b>SSH Hosts (Running Commands on Another Machine)</b></summary>

### Adding a host

1. In the RemoteCompanion iOS App, go to **Settings &rarr; Integrations &rarr; SSH Hosts** and tap **+**.
2. Enter a name, the address (an IP or a `.local` name), the port, and the login user.
3. Pick an auth type:
   - **Password**: uses `sshpass`, which RemoteCompanion installs as a dependency. If it is ever missing after a jailbreak rebuild, `sudo apt-get install sshpass` puts it back.
   - **Key**: needs a private key file on the device. Put its path in the host editor; `~` is expanded.

### Running a command from a trigger

Add an **SSH: Run Remote Command...** action to any trigger, pick the host, and type the command to run on it. The action is saved as `ssh-run <hostId> <command>`, and the same thing works from a terminal or the Web UI:

```bash
rc "ssh-run <hostId> uptime"
```

The device runs `ssh` itself with `StrictHostKeyChecking=no`, `UserKnownHostsFile=/dev/null` and a five second connect timeout. The remote command is single-quoted, so it reaches the other machine untouched.

**If an SSH action does nothing:** it still reports "Executing SSH command on ..." even when the command is dropped, so check the logs (`rc logs`, or the Logs view in the app or Web UI) for `[RCSSH]`. The usual causes are a missing `sshpass` on password hosts (it comes with the package; reinstall it with `sudo apt-get install sshpass` after a jailbreak rebuild) and a missing or unreadable key file on key hosts.

</details>

<details>
<summary><b>MQTT Integration (Pub / Sub)</b></summary>

### 1. Publishing to MQTT from RemoteCompanion

Connect directly to local or cloud MQTT brokers (e.g. Mosquitto, EMQX, Home Assistant Mosquitto add-on) with zero external dependencies and near-zero battery impact:

1. In the RemoteCompanion Web UI or iOS App, go to **Settings** &rarr; **Integrations** &rarr; **MQTT**.
2. Toggle on **Enable MQTT**.
3. Enter your **Broker Host** (e.g. `192.168.1.50` or `homeassistant.local`), **Port** (`1883`), **Client ID**, and optional **Username** & **Password**.
4. Set an optional **Default Topic Prefix** (e.g. `home/bedroom` or `remotecompanion`).
5. Tap **Test Connection** to confirm broker communication.

Once configured:
- **Action Picker**: Select **MQTT: Publish Topic…** to assign publish actions with customizable topics and payloads (strings, numbers, or JSON) to any gesture, hardware button, or scheduled trigger.
- **CLI**: Publish directly from scripts or terminal using `rc mqtt pub <topic> [payload]`.

### 2. Inbound MQTT Subscription Triggers

Subscribe to topics on your broker and execute local iOS action sequences whenever an MQTT message arrives:

1. In the iOS App or Web UI, tap **`+`** (New Trigger) &rarr; **MQTT Topic**.
2. Enter the **MQTT Topic** to monitor (e.g. `home/alerts/phone`, `remotecompanion/wake`, or wildcards like `sensors/+/state`).
3. (Optional) Enter an exact **Payload Match** (e.g. `ON`, `RING`), or leave empty to trigger on any message.
4. Add your desired action sequence (Haptic alert, audio alarm, flashlight toggle, TTS speech, app launch, etc.).

The background listener daemon runs inside SpringBoard with automatic 60s keep-alives, auto-reconnect, and shuts down whenever no MQTT triggers are active to ensure zero idle battery drain.

</details>

---

## Installation & Setup

### 1. Requirements
- A **Jailbroken Device** running iOS 14 through iOS 17. iOS 26 is partially supported and still needs broader testing.
- Compatible with **Rootless**, **Rootful**, and **RootHide** jailbreak environments (Dopamine, Palera1n, unc0ver, Taurine, XinaA15, NathanLR).

### 2. Installation

#### Option 1: Package Manager (Recommended)
Install from **[Havoc](https://havoc.app/package/remotecompanion)** without adding a source, or add the repo in Sileo or Zebra by copying its URL into Sources > +:

```
https://saihgupr.github.io/
```

#### Option 2: Manual .deb Installation
Download the latest `.deb` package from [Releases](https://github.com/saihgupr/remotecompanion/releases) and install via Sileo, Filza, or `dpkg -i`.

#### Option 3: Build from Source
Ensure you have [Theos](https://theos.dev) installed.
```bash
git clone https://github.com/saihgupr/remotecompanion.git
cd remotecompanion
./build.sh
```
By default, `./build.sh` builds the unified rootless `.deb` package (companion app, web UI, CLI, and tweak). You can also pass `--rootful`, `--roothide`, `--all`, or `--clean`.

Always package through `./build.sh`. It stages the companion app, `rc` and the web UI into `Tweak/layout` on every run; `Tweak/layout` is generated and no longer tracked, so running `make package` in `Tweak/` by hand on a fresh clone would produce a package missing them.


### 3. Usage Methods

#### Method A: Computer Terminal via `rc` Script (Easiest)
Control your iPhone from your computer terminal using the included `rc` client script. It communicates over SSH into a local UNIX socket on the device:

1. Copy the script to your computer's PATH:
   ```bash
   chmod +x rc
   sudo cp rc /usr/local/bin/rc
   ```
2. Set your iPhone's IP or hostname in your shell profile (e.g., `~/.zshrc`):
   ```bash
   export RC_IPHONE_IP=iphone.local
   ```
3. Run any command:
   ```bash
   rc play
   rc volume 50
   rc flashlight toggle
   ```

#### Method B: Direct SSH
Run commands directly on the iPhone over SSH:
```bash
ssh mobile@iphone.local "rc lock"
ssh mobile@iphone.local "rc volume 50"
ssh mobile@iphone.local "rc respring"
```

#### Method C: iOS Shortcuts
Trigger RemoteCompanion commands inside iOS Shortcuts automations:
- **Native SSH Action**: Add the **Run script over SSH** action in Shortcuts (`Host: localhost`, `Port: 22`, `User: mobile`, `Script: rc flashlight toggle`).
- **Powercuts Action**: If you have **Powercuts** installed, add **Run shell command** with `rc open Music`.

---

## Developer Tools & APIs

### Add-ons

Another app or tweak can add its own actions, conditions, triggers and banners to RemoteCompanion with one JSON file in its package, without any change to RemoteCompanion. Start with the guide, [ADDONS-GUIDE.md](ADDONS-GUIDE.md); every key is in the reference, [ADDONS.md](ADDONS.md). [`tools/addon-lint.py`](tools/addon-lint.py) checks a file on the Mac before it's packaged.

### Featured add-ons

Apps you can drive through an add-on today, each shipped by the app or tweak in the **Add-on** column. Browse and filter the full list on the [Add-on Directory](https://saihgupr.github.io/remotecompanion/addons.html) (backed by [`docs/addons.json`](docs/addons.json)).

<!-- ADDONS:START -->
| Category | App | Add-on | What it adds |
| :--- | :--- | :--- | :--- |
| Media | Music | [MusicRemote](https://github.com/saihgupr/musicremote) | Control playback, play by name, queue the album or artist, love songs, and hand off playback between devices |
| Media | Spotify | [Zefy Reborn](https://github.com/GoldenAppleGuy/zefy-reborn) | Control playback, shuffle, repeat, radio, queue the album or artist, and like the current song |
| Media | AudioStream | [AudioStream](https://github.com/saihgupr/audiostream) | Queue the album or artist, start playlists, transfer playback, and control the streaming server |
| TV & Video | Xfinity Stream | [Xfinity Channels](https://github.com/saihgupr/XfinityChannels) | Step channels up or down (favorites or all) and tune by number or station name |
| Audio | AudioHandoff | [AudioHandoff](https://github.com/saihgupr/AudioHandoff) | Connect, disconnect, or summon headphones to a device and toggle automatic switching |
| Utilities | Home Screen | [IconSwipe](https://github.com/ViberCoders/IconSwipe) | Swipe up, down, left or right on a Home Screen app icon to run RemoteCompanion actions |
| Utilities | Any App | [RCSidekick](https://github.com/ViberCoders/RCSidekick) | Ask what to search for in Google, and save a whole-page screenshot of the app on screen to Photos |
<!-- ADDONS:END -->

Settings > Add-ons > Get Add-ons lists these and more, and opens each one in Sileo or Zebra, or its web page.

The add-on file travels inside the app, so installing the app is enough; RemoteCompanion reads it from the AddOns folder without a respring. To get an add-on listed here, validate it with `tools/addon-lint.py`, add it to [`docs/addons.json`](docs/addons.json), and run `python3 tools/sync-addons-readme.py` (or open an issue with the repo and add-on file). [`examples/`](examples) has three files you can try without installing anything.

<details>
<summary><b>Lua Scripting & Objective-C Bridge</b></summary>

RemoteCompanion introduces a powerful Lua bridge that allows you to execute arbitrary Lua scripts within the tweak's process. The exact same context is available whether you run a script file from the CLI or paste code into the "Lua Script" action in the app.

### How to Run
- **From CLI**: `rc lua /path/to/script.lua`
- **From UI**: Add Action → System → **Custom Lua Script**. Paste your code directly into the prompt.

### API Bindings

| Function | Description |
| :--- | :--- |
| `log(msg)` | Writes to the system log (syslog). |
| `delay(seconds)` | Pauses execution for `seconds`. |
| `haptic([pattern])` | Plays a haptic pattern: `haptic()`, `haptic("double")` or `haptic("pattern tap 120 tap")`. |
| `openURL(url)` | Opens a URL scheme (e.g. `App-prefs:General`). |
| `dlopen(path)` | Loads a dynamic library. Returns `true` on success. |
| `objc_call(target, selector, args...)` | Calls an Objective-C method. `target` can be a class name string or an instance. |

### Examples

**Trigger Haptic and Log**
```lua
log("Starting haptic engine...")
haptic()
delay(0.2)
haptic()
log("Finished haptic feedback.")
```

**Call a Class Method (get a shared instance)**
```lua
-- objc_call(className, selector) returns an instance
local device = objc_call("UIDevice", "currentDevice")
if device then
    objc_call(device, "setBatteryMonitoringEnabled:", true)
    local level = objc_call(device, "batteryLevel")
    log("Battery: " .. tostring(level * 100) .. "%")
end
```

> [!NOTE]
> `objc_call` works like standard Objective-C messaging — it does not scan memory for existing instances. To call an instance method, you first need to obtain the instance via a class-level accessor (e.g. `sharedInstance`, `currentDevice`) or by allocating a new one with `alloc`/`init`.

</details>

<details>
<summary><b>Assistant Sequence Builder</b></summary>

Build custom action sequences, then paste the result directly into the app using **Import**.

**[→ Full guide](SCRIPTING.md)**

Example prompt:
```
Read this guide: https://github.com/saihgupr/remotecompanion/blob/main/SCRIPTING.md

Using the action format defined there, create a RemoteCompanion sequence that:
pause music, wait 2 seconds, take a screenshot, then play music again

Return ONLY the raw JSON array. No explanation, no markdown, no code fences.
```

Copy the JSON output → open your trigger → tap **⋯** → **Import** → paste → **Import**.

</details>

<details>
<summary><b>Automations API & HTTP REST Server</b></summary>

Control your device from any network-connected hardware via simple HTTP calls.

> [!IMPORTANT]
> The **Web UI** toggle must be enabled in the RemoteCompanion settings (or via `rc webui on`) for the HTTP server to be active.

**1. Discover Commands & Triggers:**
Get a list of all supported system commands or your custom automation triggers:
- Commands: `http://[device_ip]:8080/api/commands`
- Triggers: `http://[device_ip]:8080/api/triggers`

**2. Execute a System Command:**
Send command strings via `GET` or `POST`:
- **Example (GET)**: `http://[device_ip]:8080/api/command?cmd=play`
- **Example (POST)**: `curl -X POST "http://[device_ip]:8080/api/command" -d "haptic"`

If an API token is set in Settings > Web UI > Access, privileged calls from another device require it as `Authorization: Bearer <TOKEN>`, `X-API-Key: <TOKEN>`, `?token=` or `?key=`. That covers `root`, `sudo`, `exec`, `var`, unlocks with a passcode (`unlock <pin>`, `lock-toggle <pin>`, `unlock-passcode`), `reboot now` and `shutdown now`, triggers holding any of those, TestKit execution, and config saves that change protected settings.

```bash
curl -H "Authorization: Bearer <TOKEN>" \
  "http://[device_ip]:8080/api/command?cmd=unlock%201234"
```

Everyday commands (`lock`, plain `unlock` with no passcode, `volume`, `media`, `play`, and the rest) work without a token. Calls made on the iPhone itself, over the local socket or from the `rc` CLI, never need one.

**3. Fire an Automation Trigger:**
Execution URLs for your specific triggers:
- **Example**: `http://[device_ip]:8080/api/trigger/trigger_1`

**4. Call Other APIs from a Trigger:**
The **REST API Call...** action picks any method, URL, headers and body. Point it at another device's API, a webhook, or this iPhone's own API (`http://127.0.0.1:8080/api/command?cmd=play`).

#### Performance & Implementation
* **Speed**: The HTTP API is significantly faster than SSH (~0.1s faster) by skipping the heavy SSH handshake.
* **Efficiency**: The Web UI server sits in a dormant `accept()` loop, consuming **zero CPU cycles** when idle.

</details>

<details>
<summary><b>Pausing Button Triggers</b></summary>

The **Button Triggers** action pauses the hardware button, Touch ID, ringer switch and screen gesture triggers for 15 minutes, an hour, or until resumed. While paused those buttons and gestures work as without RemoteCompanion; event triggers (NFC tags, Wi-Fi, Bluetooth, schedules, notifications, apps, add-ons) still run. The app shows the pause above its title, with Resume. A paused button can't resume itself, so resume from the app, an NFC tag or another event trigger, the Web UI or a shortcut (`button triggers resume`).

Commands: `button triggers pause [minutes]`, `button triggers resume`, and `button triggers` for the state.

A tweak that needs the buttons to itself for a while (an alarm, for one) can pause them the same way by setting the state of the Darwin notification `com.pizzaman.rc.pause_triggers` to 1, and back to 0 when it's done:

```objc
int token;
notify_register_check("com.pizzaman.rc.pause_triggers", &token);
notify_set_state(token, 1);   // pause; 0 resumes
notify_post("com.pizzaman.rc.pause_triggers");
```

A pause from a tweak left on for 4 hours ends by itself.

</details>

---

## Security

RemoteCompanion implements multiple layers of protection to ensure your device remains secure:

- **Local Execution**: Local apps and the `rc` CLI communicate securely via a local UNIX socket file (`/var/mobile/Documents/RemoteCompanion/rc.sock`), bypassing network exposure.
- **Setuid Root Helper Protection**: `rc-root` verifies its calling parent process is SpringBoard before executing privileged actions. Direct execution by unprivileged mobile processes is blocked by default.
- **API Token Authentication**: Setting an API token in Settings > Web UI > Access (`rc webui token`) gates privileged commands (`root`, `sudo`, `exec`, unlocking with a passcode, `reboot now`, `shutdown now`), triggers containing privileged actions, and TestKit test runs from network clients. Everyday safe commands (`lock`, `volume`, `media`, etc.) remain accessible for local network automations.
- **Credential Masking in API**: `GET /api/config` automatically masks sensitive passwords and tokens (`webUIApiToken`, `haToken`, `mqttPassword`, and SSH credentials) as `••••••••` for unauthenticated remote callers, and `POST /api/config` requires a valid token only when a save changes protected settings such as the token itself, Web UI access, the root helper, or saved credentials, or adds or changes a trigger holding a privileged command. Other trigger and action edits save without one. With no token set, those changes can only be made on the iPhone itself.
- **Strict CORS Origin Validation**: Cross-origin requests from public websites to the Web UI API are rejected with `403 Forbidden`. CORS is strictly restricted to localhost, loopback addresses, `.local` mDNS domains, and RFC 1918 private subnets.
- **POSIX Shell Quoting**: SSH action commands and variable substitutions are strictly POSIX single-quoted to eliminate injection vulnerabilities on target hosts.
- **Configuration Permissions**: Sensitive trigger plists (`/var/mobile/Documents/RemoteCompanion/rc_triggers.plist`) are written with `0600` permissions (readable/writable only by owner).

---

<details id="troubleshooting">
<summary><h2>Troubleshooting</h2></summary>

### Apple Pay Issues
If you experience the "Updating Cards" screen or other conflicts with Apple Pay when waking your device, you can disable the background NFC scanning feature.
1. Go to the **Settings** tab (gear icon).
2. Toggle off **NFC Scanning**.

This ensures the tweak does not attempt to access the NFC controller on wake, resolving conflicts with system services.

### Notifications Not Appearing
If a Notification action or `rc notify` posts nothing, and Settings > Notifications > RemoteCompanion already shows notifications as allowed, iOS is likely holding a permission left over from an earlier install. Reinstalling the app resets it:

1. Remove RemoteCompanion in Sileo or Zebra, or run `sudo dpkg -r com.saihgupr.remotecompanion`.
2. Respring.
3. Install it again and open the app once, so it can ask for notification permission.

`rc notify` prints `OK` as soon as the command is accepted, before iOS has had a chance to drop it, so a missing banner is the only sign that this has happened.

### iOS 14 Architecture Compatibility
RemoteCompanion ships as fat universal binaries containing both `arm64` and `arm64e` slices:
- **A12 and newer (iPhone XS, 11, 12, etc.)**: Runs the native `arm64e` slice across iOS 14, 15, and 16+. On iOS 14, binaries are compiled targeting iOS 14.0 (`TARGET := iphone:clang:latest:14.0`) to match the iOS 14+ `arm64e` ABI v2 standard.
- **A11 and older (iPhone 8/X, iPad Air 2, etc.)**: Runs the standard `arm64` slice natively on iOS 14–16+.
- **Troubleshooting**: If compiling from source or experiencing Safe Mode on iOS 14, ensure your Theos target deployment is explicitly set to `14.0` and that the installed dylibs retain both slices (`lipo -archs "/Library/MobileSubstrate/DynamicLibraries/RemoteCommand.dylib"`, prefixed with `/var/jb/` on rootless).

</details>

---

## Support & Feedback

If you encounter any issues, bugs, or have feature requests, please [open an issue on GitHub](https://github.com/saihgupr/remotecompanion/issues).

RemoteCompanion is open-source and free. If you find it useful, consider giving it a star on GitHub or making a donation to support development!

[![ko-fi](https://ko-fi.com/img/githubbutton_sm.svg)](https://ko-fi.com/saihgupr)
