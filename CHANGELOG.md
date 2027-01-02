# Changelog

All notable changes to this project will be documented in this file.

## [Unreleased]

### Added
- **Glass menu cards**: Choose from Menu draws its card as a dark blurred panel over the screen, with large rounded corners, white symbols, inset separators and a spring as it opens. Its page has an Appearance choice, Glass, the default, or Classic, the card as it was.
- **App icon**: Settings > Appearance > Icon chooses the app's Home Screen icon: RemoteCompanion, the default, or RC Assistant, the opposed-arc mark.
- **Show Widget**: a new action that turns a widget stack to a widget you choose, or to the next or the previous one. It works with the stacks of the Home Screen and Today View, whatever apps their widgets are from, and with the new Control Center stacks. With triggers, a stack can change by place, Focus, time or a connected device, and a button in a widget can turn to another one. In the CLI, `rc widget show <widget>`, `rc widget next`, `rc widget previous` and `rc widget stacks`.
- **Control Center stacks**: a widget in Control Center can share its place with others. Swipe sideways to go through them, round and round. Add them under Control Center Stack in the widget's settings.
- **Share a widget**: Share Widget, in a widget's settings or with a swipe in Settings > Widgets, makes a file with its look, its buttons and their actions. Import Widget adds one from a file, and lists every action first. Passcodes aren't in the file: an unlock action uses the one saved on the device.
- **Camera triggers and condition**: Camera Started and Camera Stopped, in New Trigger > Device State, run when an app starts or stops using a camera, such as for a video call. The Camera condition checks whether one is in use, and which, front or rear. The flashlight doesn't count. In the CLI, `rc camera status`.
- **Hide Watch Airplane Alerts**: Settings > iOS Tweaks has a Notifications switch that hides the notification saying the iPhone could not turn Airplane Mode on or off on Apple Watch ("iPhone could not disable Airplane Mode on Apple Watch..."), in either direction. Other notifications, Home Assistant's included, are unchanged. It is off until switched on; the Web UI and `rc tweaks hide-watch-airplane-alerts [on|off|toggle]` control the same switch.
- **Incognito links**: `rc url <url> --incognito` opens the link in a new Safari private tab instead of the default browser; a regular `rc url` after one switches Safari back to normal browsing.
- **Custom widget colors**: a button's icon can have any color, picked with the rainbow circle after the named ones. The Widget Icon and Color action has it too, and `rc widget color` takes a hex color such as `#ff8800`.
- **Show Name for each button**: a button can show or hide its name whatever the widget's Show Names says.
- **Tile Style for each button**: a button or value in a widget can be Neutral, Badge or Plain whatever the widget's Tile Style says.
- **Thin widgets**: a button widget can be as low as one row of apps. Choose the size in the Add Widget screen, or for Control Center in the widget's settings. It has its own columns and positions, under Thin. In the Home Screen, Today View and Control Center, on iPhone with iOS 15 or later. While the jailbreak is off, iOS leaves the widget out.
- **Widget icon size**: each button and value in a widget has an Icon Size, from 50% to 400%, for example to fill a larger button. The icon grows as far as there is room beside its name or value. Fit Icon to Button always uses all of that room. Each widget size has its own.
- **Manual widget positions and sizes**: in Settings > Widgets, Position can be Manual for each size of a widget. Buttons and values then stay where they are dropped, with empty places between them, and dropping one on another swaps them. With Manual or Automatic, a selected one has a Width and a Height, to cover more than one place, such as Now Playing across the whole widget. With Automatic the others follow in order. A larger button never hides another: the widget gets another column or row when it needs one. The Home Screen, the preview and Control Center show the same layout.
- **Wi-Fi Off Until Tomorrow**: the Wi-Fi action can turn Wi-Fi off the way Control Center does, which disconnects it until the next day, and toggle it that way (`rc wifi off until tomorrow`, `rc wifi toggle until tomorrow`). The Wi-Fi condition has Off Until Tomorrow too; Off is true in that state as well.
- **Bottom Swipe Up on the Lock Screen**: On Lock Screen, in the menu of a Bottom Swipe Up trigger, sets what the swipe does there: Unlock, as before, Run and Unlock, or Run Only ([#272](https://github.com/saihgupr/RemoteCompanion/issues/272)). Run Only shows a warning first. One swipe always unlocks: with all three set to Run Only, the center still does. A swipe that opens Control Center unlocks as usual when iOS doesn't allow Control Center on the Lock Screen.
- **Keep Default Action for Bottom Swipe Up**: outside the Lock Screen, the trigger runs and the swipe still goes Home or opens the App Switcher. It goes Home as well when iOS doesn't take the swipe: one that starts too high, or the first swipe in an app that asks for two.
- **Swipe on trigger tiles**: in the Compact layout, swiping a trigger to the left shows its controls: Favorite, Turn Off, Share and Delete. They were only in Edit before, or not in Compact at all.
- **Turn a trigger off**: a trigger can be turned off and on again without losing its actions, from a swipe in the Triggers list, in both layouts, or from the menu on its page. It is dimmed and marked Off, and editing its actions no longer turns it back on. It is the same setting as the switch in the Web UI.
- **Bluetooth Off Until Tomorrow**: the Bluetooth action can turn Bluetooth off the way Control Center does, which disconnects accessories until the next day, and toggle it that way (`rc bluetooth off until tomorrow`, `rc bluetooth toggle until tomorrow`). The Bluetooth condition has Off Until Tomorrow too. In that state the condition's On no longer matches, and `rc bluetooth status` says OFF (until tomorrow).
- **See your widgets in Settings**: Settings > Widgets shows the buttons of each widget, with their icons and current values, instead of a line of text. Swipe across them to see the rest.
- **Reboot and Shut Down**: new System actions (`rc reboot`, `rc shutdown`) that reboot the device or turn it off. Ask First, the default, asks on the device before it does, since the jailbreak turns off; Right Away (`now`) doesn't ask, and is ignored for the first three minutes after SpringBoard starts, so a trigger can't reboot the device after every jailbreak. From another device, `now` needs the API token. The assistant can't run them.
- **Open Settings Page**: a new action that opens a page of the Settings app, such as Wi-Fi, Battery or Location Services, picked from a list. Also `rc open settings <page>`, and `rc open settings list` for the names.
- **Any bundle ID in the app lists**: typing a full bundle ID in the search field of an app list offers that app, also when the list leaves it out, such as a hidden system app or one that isn't installed. In the app and the Web UI ([#249](https://github.com/saihgupr/RemoteCompanion/issues/249)).
- **Any App**: the Front Application condition can be Any App: true while an app is open, and false on the Home Screen ([#249](https://github.com/saihgupr/RemoteCompanion/issues/249)).
- **Run Mode in the Web UI**: the bolt button at the top left turns the triggers into buttons: a click runs one instead of opening it. Right-click still offers Edit Trigger. The browser remembers it ([#270](https://github.com/saihgupr/RemoteCompanion/issues/270)).
- **Widget Trigger in the Web UI**: Add New Trigger offers a Widget Trigger, a trigger with no gesture, to run from the Web UI or a widget ([#270](https://github.com/saihgupr/RemoteCompanion/issues/270)).
- **Play Tone / Ringtone**: new action (`tone play` / `tone stop` / `tone list`) to play built-in ringtones, alert tones, or imported custom audio files (`.m4r`, `.caf`, `.mp3`, `.wav`, `.m4a`, `.aiff`), with volume, repeat, and ignore-silent options, a searchable picker with preview, and Files import. Available in the app, Web UI, `rc tone`, and `GET /api/tones`.
- **Mute App Notifications**: new action (`app-notifications mute|unmute|toggle|status|list`) to temporarily silence notifications for specific apps without changing iOS Settings or Focus modes, with an optional timer (like `30m`, `2h`, or `1d`) that restores them automatically. Available in the app, Web UI, `rc app-notifications`, and `GET /api/muted-notifications`.
- **Focus durations**: Set Focus can turn a Focus on for 1 hour, until this evening, until morning, or until you leave this location, as Control Center does (`focus on Work for 1h`, `until evening`, `until morning`, `until leave`; any length works, such as `for 90m`).

### Fixed
- **YouTube links stay with the YouTube app**: after incognito links, a regular `rc url` routes web links through Safari so it leaves private tabs behind, which also took a YouTube link to Safari on iPad instead of the YouTube app. A YouTube link now goes to iOS as before while the YouTube app is installed, so it opens the app again.
- **Choosing a condition from a search**: the choice was saved, but the list of conditions stayed open, so choosing it again added it twice. It now goes back to the actions. A condition found with a search in the Compact layout opens as it should.
- **Choosing a tone from a search**: the tone was chosen, but the list of tones stayed open. It now goes back to Play Tone / Ringtone.
- **Done while searching for an icon**: the icon page hid Done during a search, so the search had to be canceled first. Done now stays at the top.
- **Widgets after a change in Settings**: a change made in Settings > Widgets could take a long time to show on the Home Screen, because iOS puts off updates the app asks for. SpringBoard now updates the widgets about a second after the last change.
- **Tiles per row after Split View**: in the Compact layout, rotating back to portrait with a trigger open in Split View could leave the tiles at their Split View size, with fewer per row than chosen.
- **Crash when leaving Split View**: with the handle dragged all the way toward the trigger, rotating back to portrait could close the app in the Compact layout.
- **Title moving when opening a trigger**: the title of the Triggers screen no longer shifts as a trigger opens, or after coming back from one.
- **Locks and screenshots after an overlapping Power press**: when the Power button was released while RC was repeating an earlier press, RC took it for still held. Locking by other tweaks, such as double tap to lock, then did nothing until the next Power press, which could also take a screenshot. RC also no longer looks for Home + Power on devices without a Home button ([#277](https://github.com/saihgupr/RemoteCompanion/issues/277)).
- **Links to a trigger after its gesture changed**: changing a gesture's finger count left the rules and the actions that run that trigger pointing at the old one, so they stopped working. They now follow it.
- **Bluetooth Toggle after Control Center**: when Bluetooth was turned off with Control Center's button, which only stops its connections, the toggle turned it off completely. It now turns it back on ([#261](https://github.com/saihgupr/RemoteCompanion/issues/261)).
- **MQTT triggers after a lost connection**: when the broker closed the connection, for example because it restarted, the listener could keep a processor core busy for up to 45 seconds before it connected again. It now notices at once and connects again after 5 seconds. With two or more topics, messages that the broker sends right after connecting are no longer lost, and saving a change that has nothing to do with MQTT no longer reconnects. The MQTT code is in its own file now (`Tweak/RCMQTT.m`), with a test that runs on a Mac (`tools/test_mqtt.py`).
- **Triggers missing from the Web UI**: Control Center Buttons, Widget Triggers and Location triggers had no section in the Web UI's list, so they didn't show there.

### Changed
- **Menu time limit off by default**: a new Choose from Menu waits until an option or Cancel is tapped, in the app and the Web UI. Time Limit still offers 5, 10, 15, 30 and 60 s.
- **Menu number icons optional**: an option without an icon no longer shows its number in a circle since Number Icons is off by default. Choose from Menu has a Number Icons switch, in the app and the Web UI.
- **Replay Onboarding removed**: Settings no longer has the Replay Onboarding row. Onboarding still shows on a first install.
- **Drag a block's top or bottom row to nest actions**: dragging an If, Repeat or Menu block used to move the whole block, its If and End rows together. Now the row you hold moves on its own, so dragging a block's bottom row down past actions nests them, and dragging its top row down past them takes them out of the block. Blocks stay whole either way.
- **Widget button settings**: a button's width and height come first, under the preview. Behavior shows its action and value with their icons, as in the Triggers list, and Appearance has its name, icon and color.
- **Widget Trigger**: the trigger without a gesture, for widgets and the Web UI, was called Widget Button. In a widget's Add Button menu it comes first, followed by Existing Trigger, and Action is now Single Action.
- **Update Interval for widgets**: Settings > Widgets > Update Interval sets how soon the Home Screen shows the next automatic change: 2, 5 (as before), 10 or 30 seconds, or 1 minute.
- **Refresh Widgets shows new values at once**: the Home Screen waited up to five seconds between two updates, also for the Refresh Widgets action (`rc widget refresh`) and a tap on a widget. These now show the new values right away, 20 times a minute. Settings > Widgets > Refresh Limit changes that, from 10 to 60. Above the limit, new values wait as automatic ones do. Before, one from a custom command could then stay out of date until the next minute.
- **Status bar and bottom bar triggers combined**: New Trigger lists each gesture once, such as Status Bar Tap or Bottom Swipe Up, and asks where on the bar. The position can be changed later on the trigger's page, and the trigger keeps its actions. The Web UI does the same. Triggers already set up stay as they are.
- **Check for the action lists**: `tools/action-lists.py` compares the app's action picker, names, icons and editors with the Web UI's and with the commands the tweak knows, and says where an action is missing. `build.sh` runs it and shows a warning. The differences there were already are listed in the script.
- **Persistent data folder**: on the first SpringBoard start after this update, RemoteCompanion moves its allowlisted files, custom tones and Test Kit reports from `/var/mobile/Documents` into `/var/mobile/Documents/RemoteCompanion`. When both copies exist, the newer copy remains active and the other is kept under `Backups`; unrelated files stay put. Scripts and add-ons that hard-code the old RemoteCompanion paths, including `rc.sock`, need updating. Before downgrading to a build that predates this change, copy the managed files back to `/var/mobile/Documents`.

### Fixed
- **Missing action names and icons**: in a trigger's list, the two Ask RC Assistant actions and IAmLazy: Back Up Tweaks now have their name and icon in the app and the Web UI. In the Web UI, so do Copy Text on Screen, Copy All Text on Screen and NFC Scanner, and App Switcher, Previous App, Soft Reboot, Userspace Reboot, Refresh Icon Cache and Disconnect AirPlay have their icon.

## [5.2.0]

### Added
- **What's New for 5.2**: 5.2 has its What's New entry and Version History highlights, and its new trigger and actions show under New in New Trigger and Select Action.
- **Haptic patterns**: Haptic Feedback now has patterns: Light, Medium, Heavy, Double, Triple, Success, Warning, Error and Long, or your own, recorded by tapping a rhythm. They work as an action, as `rc haptic <name>` or `rc haptic pattern <steps>`, as `haptic("<name>")` in Lua, and as a trigger's own feedback (the trigger's `...` menu) in place of on or off. The Web UI has the same choices, with steps typed in. Existing actions and trigger settings keep working.
- **Add button widgets as needed**: Settings > Widgets starts without button widgets instead of listing four empty ones. Add Widget creates one, up to 20, and Remove Widget (or a swipe) takes it away, from the Home Screen too. The Add Widget screen lists only the ones you've added, or an empty RC Buttons widget while there are none, and tapping a suggestion for a removed one opens RC's widgets there. Widgets that already have buttons or a title of their own stay.
- **Values on widgets**: a place in a widget can show information instead of only an icon: the battery level, the Focus, the Wi-Fi network, what's playing, a variable, or what any command answers. Add one with Value in Settings > Widgets, or give an existing button one. When Tapped sets what a tap on it does: an action, a trigger, a routine or RC Assistant, or only reading the value again. Values update by themselves, on the Home Screen and in Control Center, as soon as iOS reports a change. Commands of your own are asked again after an action and every minute while the screen is on, and right away with the new Refresh Widgets action, `rc widget refresh`, from any trigger or script. A running timer shows when it ends. Long ones take several lines where there's room. `now-playing` is a new command that answers with the title and the artist, until they have been paused for ten minutes. Tapping Now Playing opens the app that plays, Music and Podcasts at their player.
- **Change widget icons and colors**: the new Widget Icon and Color action changes how a widget button looks, or returns it to its original look. In scripts, `rc widget icon "Front Door" lock.fill green` changes the icon and color of a widget button, `rc widget color` only its color, and `rc widget reset` returns to the ones in the settings. They work in triggers and scripts, with variables in any part.
- **Icons and names on widgets**: in the settings of each button or value, Icon Style makes its icon tiny in the corner or leaves it out, and Show Name hides its name. Both give the text more room.
- **Widgets in Control Center**: each button widget has a Control Center choice in Settings > Widgets: Small, Medium or Large shows the widget as a module of that size, with the same buttons and layout. Add it under its title in Settings > Control Center. Needs CCSupport, iOS 14 to 17.
- **Columns and rows for widgets**: choose how many a button widget has in Settings > Widgets, for each size on its own. A small widget takes up to 9 buttons, medium 18 and large 36. Names are hidden on buttons too small for them.
- **Widgets with icons only**: each button widget has a Show Names switch. With it off, the icons are larger and in the middle of their buttons.
- **Single actions on widgets**: tap an empty place in Settings > Widgets and choose Action to put one straight on a button, without a trigger for it. The button takes the action's name and icon, and tapping its Action picks another one.
- **Plain tile style for widgets**: a third Tile Style shows larger icons without a background.
- **Icon position on widgets**: medium and large button widgets can show each icon beside its name instead of above it, which makes it larger. Settings > Widgets has an Icon Position choice for each widget, Top by default.
- **Edit widgets on their preview**: in Settings > Widgets, the widget itself is now the editor. Tap a button to select it and change its name, icon, color, haptic and actions right below, hold and drag to move it, and tap an empty place or + to add one. Existing Trigger and Saved Assistant Routine open searchable lists. A trigger's button gets the icon it has on the Triggers screen, and the icon picker has a Triggers category with all of them. The name and title show in the widget as you type. This replaces the list of buttons and its menus.
- **Widget Settings on a widget's menu**: touch and hold an RC widget on the Home Screen and choose Widget Settings to open its settings in RC.
- **Widget button feedback**: each widget button has a Haptic Feedback setting, and a tapped button shrinks for a moment while its background changes shade. Settings > Widgets has a Tap Effect switch for each widget, on by default.
- **Custom notification banner text**: Settings > Notification Banners can change the title, message and icon of any enabled action's banner, in the app and the Web UI. `{status}` in the text stands for what the banner would have said (On, an app's name), saved variables fill in too, and Reset to Default brings back the original.
- **iPad Portrait Top**: Swipe Triggers adds an iPad-only buffer below the top edge where status bar gestures and Top Swipe Down start in portrait, where a swipe that starts off the screen at the top right lands lower than on a phone (and iOS reads it as a centre Search). Adjust on Screen gains a Screen tab on iPad with a top edge to drag and − and + buttons, and the app and Web UI have the same row. It starts at 0, so phones and landscape are unchanged.
- **Hide Multitasking Button**: Settings > iOS Tweaks has an iPad-only Multitasking switch, off by default, that hides the ••• multitasking button iPadOS 15 draws at the top center of the screen while the iPad is in landscape, so it no longer sits over the split view. The button comes back in portrait or when the switch is turned off; the Web UI and `rc tweaks hide-multitasking [on|off|toggle]` control the same switch.
- **Landscape Split View on Triggers**: in landscape the Triggers screen can now put the selected trigger's actions beside the list instead of over it, in two rounded cards on a lighter surface with dark space between them and a draggable handle that sets their widths. The actions open in a pane on the right with their own navigation (so action pickers, editors and run history stay in the pane), and tapping the trigger again closes it. Tapping another trigger swaps the pane and moves the highlight; tapping the same one closes it; search, delete and rename keep working with the pane open, deleting the trigger shown there closes it, and New Trigger and app pickers land their new trigger in the pane. Rotating keeps the screen you are on (an open pane moves its stack onto the list in portrait and back into the pane in landscape), while the pane's nav bar keeps an inline title and no back chevron and Compact caps the pane at three tiles per row. Settings > Layout has a new Landscape section with a Split View switch, on by default; the selected row or tile uses a monochrome highlight (slightly lighter in dark mode, slightly darker in light mode), and the iPad, iPhone SE, both appearances, VoiceOver and Reduce Motion are handled. Portrait is unchanged.
- **Start on a new chat in RC Assistant**: Settings now has a Start on a new chat switch for the macOS app. Turned on, launching RC Assistant from quit opens a blank new chat instead of the last conversation; off, the default, keeps restoring the last active chat.
- **Bluetooth list in the CLI reference and assistant**: `rc help` now lists `rc bluetooth list` with the other Bluetooth commands, and the assistant runs `bluetooth list` (or `list paired bluetooth devices`) and `airplay list` (or `list airplay speakers`) to read back the paired Bluetooth devices or AirPlay receivers.
- **Get Add-ons**: Settings > Add-ons > Get Add-ons lists public tweaks and apps that come with an add-on and opens each one in Sileo or Zebra, adding its source first when it's missing, or on its web page. The list is the one the project's Add-ons page uses. It refreshes from GitHub each time, and the last one downloaded is kept for next time and offline.
- **Night Shift**: a Night Shift action (On, Off or Toggle), Set Night Shift Warmth, and a Night Shift condition, in the app and the Web UI. In the CLI, `rc night shift [on|off|toggle|status]` and `rc night shift warmth [0-100]`; the assistant understands "turn on night shift".
- **`rc chat` has a styled terminal interface**: in a terminal, `rc chat` opens a chat that keeps your scrollback and selection: one header at the top, compact turns (`›` for the prompt, a `●` row per resolved `rc` command with its duration at the right, device output under a `│` rail, capped at six rows with a `… more · /last for all` hint), and a single redrawn composer with a hairline rule, the prompt and a one-line footer showing the count and time so far (`43 done · 1m 02s`) beside key hints that shorten on narrow terminals. A command in flight shows a braille spinner with the phase and the seconds so far, and the result replaces it in place. The prompt is a raw-mode editor with `Ctrl+A`/`E`, `Ctrl+W`/`U`, `Ctrl+K`, `Option+Left`/`Right`, `Tab` completion, `↑`/`↓` history kept between sessions in `~/.rc_chat_history`, dim ghost-text suggestions, `Ctrl+R` reverse search, bracketed multi-line paste that never runs anything, and a `Ctrl+C` that cancels a command, clears a typed line and asks once before leaving. Slash commands: `/help` (or `?`), `/clear`, `/last`, `/history`, `/repeat` (`!!`), `/status`, `/dry-run`, `/json`, `/examples`, `/quit` (bare `examples` does the same). Sizes and padding follow the visible width of a line (ANSI codes ignored, wide characters counted as two), a resize is picked up on the next key, and the terminal is restored on exit. Piped input or output, `NO_COLOR`, `RC_TUI=0`, a dumb terminal or `--plain` keep the plain `rc> ` prompt unchanged. See [ASSISTANT.md](ASSISTANT.md).
- **Section index on New Trigger**: the New Trigger menu has the same left edge letter rail as the Triggers list, in List layout with no category picked, and it follows the Index Bar style picked in Settings > Layout. That row now shows on the New Trigger layout screen too, and picking a style on either screen sets both, since they share the one setting. The menu's sections are now listed alphabetically like the Triggers list (New still first, when there is anything new), so the rail's letters run in order and sections with the same initial batch under one letter.
- **Minutes and hours in Wait**: the Wait (Delay) action now takes minutes and hours as well as seconds. Its editor has s, min and h buttons and steps by the chosen unit, and a hand-written sequence can say `delay 5m`, `delay 2h` or `delay 1h30m`. Rows, run history and the Web UI show the time as `5 min` or `1 h 30 min` instead of a count of seconds. The value is still saved in seconds, so existing sequences, backups and `delay 300` keep working.
- **Wait Until can stop the sequence on time limit**: the Wait Until time limit screen now has a Continue / Stop choice. Continue, the default, runs the next actions when the time runs out, as before. Stop ends the run there instead, and Run History shows the wait hit its time limit. The choice is saved on the action (`timeoutAction`), so sequences and backups from before keep carrying on, and a Stop row reads "then stop". The Web UI has the same choice and row text.
- **Wait Until edits in place**: a Wait Until row now carries its time limit on its pill, like Delay, and pressing the row opens the time limit and Continue / Stop choice right in the row instead of opening the condition picker. A new Wait Until starts expanded so its time limit can be set straight away. The condition still edits from the row's long-press menu, and Edit Time Limit there now uses the delay editor's stepper.
- **RemoteCompanion Assistant**: control your device in plain English with `rc ask`, interactive `rc chat` (with `dry-run`, `json`, `status`, and `help` built-ins), or `GET`/`POST /api/assistant`. Supports spoken numbers, mild typos, status queries, timers, Focus modes, multi-step `"and"` / `"then"` chains, custom routines (`rc assistant routine set|remove`), allowlist validation, and an off-by-default **Allow Unlock** setting (`rc assistant allow-unlock`). See [ASSISTANT.md](ASSISTANT.md).
- **RemoteCompanion Assistant media and per-app audio control**: voice support for Spotify (`Zefy Reborn`), Apple Music (`MusicRemote`), and per-app audio (`Mixer`). Opens Spotify or Music automatically before play-by-name commands (also allowing bare `<name> on spotify|music` without `play`), adds a configurable default music player (`auto`, `spotify`, `music`), adds Spotify commands (sleep timer for 15–90 minutes/off/status, now-playing status, shuffle, repeat, like/unlike, album/artist open & queue, random picks, and radio), adds Apple Music queue/append/love commands, and controls `Mixer` per-app volume, custom step deltas (`lower youtube volume by 20%`), single-app volume queries (`what is youtube's volume`), and per-app playback (`pause youtube`, `next track on spotify`).
- **RemoteCompanion Assistant Settings**: Settings > RemoteCompanion Assistant in the app lets you choose Default Music Player (`Auto`, `Spotify`, or `Music`), toggle Allow Unlock, and view, add, edit, or swipe-to-remove custom routines (all indexed in Settings search). The Web UI has the same page, saving to the same config; Allow Unlock and routine changes made from another device ask for the Web UI API Token, as the app's phone-only rule says.
- **RC Assistant chat**: `clear` clears the chat screen, and bare `rc assistant` now opens chat like `rc chat` (`rc assistant status` and the other settings subcommands are unchanged).
- **Assistant commands on another device**: name a device set up as a Remote RC Client and the command runs there — `rc ask "lower the volume of ipad"` on the iPhone lowers the iPad's volume, and the same works for lock, wake, flashlight, playback and the rest of what the assistant understands, in multi-step chains too. The inner command must still pass the assistant safety list; unlocking the other device uses its saved passcode and the API token stored in its Remote RC Client entry. Status questions on the other device run there without bringing the answer back yet, and naming a device that is not set up says so and lists the ones that are. `transfer playback to ipad` and `pull playback from ipad` now name that device instead of always using the first Remote RC Client.
- **Add-ons can teach the RemoteCompanion Assistant phrases**: an add-on action can list `assistantPhrases` in its JSON file, and saying one of those phrases (`rc ask`, `rc chat`, `/api/assistant`) runs the action — no per-add-on parser code in RemoteCompanion. `{device}` in a phrase stands for the device spoken to, so "move headphones to {device}" matches only on the device it names. Only actions that declare phrases pass the assistant's safety list (so they can also be named in a routine); phrases of switched-off or not-installed add-ons are not offered. AudioHandoff's `handoff connect` uses it, so "move headphones here" brings the managed headphones to the device you said it to, and a trailing `{input}` phrase captures the rest of what was said as an action's input — AudioHandoff's `handoff summon` uses that, so "connect headphones to mac mini" said to the iPhone sends the headphones to the Mac Mini over the mesh. The old built-in `audiohandoff enabled/auto on|off|toggle` command is gone (its assistant phrasing never matched the handler anyway); the toggle now lives in AudioHandoff's add-on as `handoff switch on|off|toggle`, with the same spoken phrases.
- **Web UI Assistant chat redesign**: the Web UI assistant drawer now looks like a modern AI chat — assistant replies are plain full-width text beside a gradient sparkle orb instead of grey bubbles, your messages are soft filled bubbles, the example prompts are suggestion rows, and the composer floats as a rounded box with a monochrome send button and a blue focus ring. Same commands, alternatives and voice input as before, in light and dark.
- **Rules in the Web UI**: Settings > Rules in the Web UI lists, adds, renames, enables and deletes the same rules as the app. A rule's When picks any trigger (even one with no actions), a CLI Command or a Log Entry, with plain-text matching for events; If edits the same conditions as an If action; Then switches between Run Instead and Run As Well and opens the rule's actions in the normal action editor. Rules stay out of the trigger list and are saved as the same private `rule_` entries beside your triggers, so the app, Web UI, backup and `rc-mcp` all read and write one set.
- **Text scanning actions**: `scan camera [SECONDS]`, `scan photo [SECONDS]`, `scan clipboard`, and `scan file <PATH>` read text with OCR, copy it to the clipboard, and return it. The live camera scanner starts on the 2x lens with a 1x toggle, highlights text boxes in place, lets you tap highlighted text directly or freeze with the shutter to select lines, drag a box, or Copy All, and switches back to the previous app afterward; the Photos picker needs no photo library permission prompt on iOS 14+.
- **Home Screen widgets**: adds `RemoteCompanionWidget` with button and RC Assistant widgets, configured in Settings > Widgets. Small widgets handle taps directly without opening the app.
- **Control Center Button long press**: custom Control Center buttons now support an optional paired Long Press trigger (`trigger_cc_button_hold_<id>`), keeping each button as a single module in Settings > Control Center. Configure it from the button's settings (slider icon) in the app or trigger settings in the Web UI; holding for 0.45 s plays a haptic and runs only the long-press actions without firing tap on release.
- **Power Clicks With Screen Off**: Settings > Buttons (and the Web UI Buttons page) adds a **Screen Off** switch, off by default. When on, pressing Power with the screen off waits for a second click before waking so double, triple and quadruple clicks run without waking the screen (single presses wake cleanly via iOS's own wake sequence). When off, Power wakes right away and still counts as the first click.
- **Floating RC Assistant overlay**: adds a floating RC Assistant overlay, an RC Assistant item on the RemoteCompanion app's long-press menu, and CLI routing for assistant `talk`, `type`, and `overlay`.
- **Share triggers over SSH**: swipe right on a trigger row and tap **Share** to copy it (and any referenced Keyboard Maestro display names) to another jailbroken iOS device over SSH using `ssh-share-trigger`. Uses a minimal device picker and toast pills (`Sending to …` / `Sent to …`), checks that the target is an iOS device before writing, writes `/var/mobile/Documents/rc_triggers.plist` with mode `0600`, falls back to a POSIX `awk` XML plist merge when `python3` is not installed, and posts `com.pizzaman.rc.configchanged`.
- **App icon beside the Web UI title**: the RemoteCompanion icon now sits to the left of the large title in the Web UI.
- **What's New for 5.1**: 5.1 has its What's New entry and Version History highlights, and its new actions show under New in Select Action. It had no entry, which hid the What's New row in Settings. The 4.9 entry now matches the released 4.9.

### Changed
- **Holiday Mode removed**: removed the Holiday Mode toggle, snowfall overlay, and Web UI assets.
- **Inline trigger renaming**: removes the separate `Name (optional)` row on newly created triggers; tap the title of any renamable trigger to edit it directly in place, and clear it to restore the default name.
- **Percentage slider and `40 pt` inline editor bars**: Set Volume, Set Ringer Volume, and Set Brightness now use a `40 pt` slider with `−` / `+` buttons and a tappable readout for typing exact numbers (dragging keeps the row open and ticks at quarter stops). Compact stepper and text bars match the `40 pt` icon tile height and `tertiarySystemFillColor` fill.
- **AudioMix support removed**: the AudioMix action and built-in `audiomix` command are gone from the app, tweak, Web UI, add-on built-in list, and `rc-mcp` commands.
- **Multi-finger gesture icons redrawn**: three-, four- and five-finger icons used the two-finger layout stretched wider, so fingertips ran together or past the phone's outline. Every count now fits inside the phone with each fingertip apart, taps share one set of ripples, and rotations show two curved arrows around the fingertips. New Trigger shows these drawings too, and the Web UI matches.
- **Finger counts are easier to find**: New Trigger lists 2–5 Fingers under each multi-finger gesture, and searching for a count such as `3-finger` finds them. On the trigger's page the count is changed from a hand icon at the left of the other buttons, in place of the words.

### Fixed
- **Quick taps on two widgets**: a tap on a medium or large widget right after one on a small widget was ignored.
- **Trigger icons in lists**: the lists for picking a trigger (Stop Trigger, a rule's When and a widget button's Existing Trigger), the Running screen, chained trigger steps and the Layout previews now show the same icons as the Triggers screen, add-on icons included.
- **Small button widgets on iOS 14 to 16**: one tap could run its button twice.
- **Widgets on the Add Widget screen**: each button widget shows its own title and buttons there instead of a sample, and tapping one no longer runs a button.
- **Widgets update when their settings change**: changes made in Settings > Widgets were saved but not drawn, because the app lacked the permission iOS needs to redraw widgets.
- **Badge tiles on small widgets are centered**: the icon and name sit in the middle of the tile, as in the Neutral style, instead of along its left edge.
- **Widget buttons run without opening the app on iOS 17 and later**: a tap on a widget in Today View or on the Home Screen could open RemoteCompanion first. iOS 17 renamed the methods the tweak uses to catch the tap.
- **Widgets fit on iOS 17 and later**: built with a current SDK, the widgets got extra margins from the system and did not declare their background, which squeezed them and cut off their text. Names of several words can take two lines on small widgets.
- **Widgets are back after a restart**: iOS removed RC's widgets from the Home Screen and Today View when the device restarted, as they don't exist until it is jailbroken again. They now return to their places, also in stacks, once the jailbreak is running.
- **Multi-select app picker keeps `Done` visible while searching**: searching in multi-select app pickers (such as Front Application's **Choose Apps…**) no longer hides the navigation bar and its `Done` button, and tapping `Done` dismisses search cleanly before returning the selected apps.
- **Choose Apps… from a searched Front Application condition**: with the condition list's search open, tapping Choose Apps… closed the search and opened the app list in the same step, and the push was dropped, leaving the If Condition list showing again; the search now stays up under the app list, so the apps open and the chosen ones are added as the condition.
- **Remove Top Gap is iPhone-only in Settings**: the tweak already skips iPad, so Settings > iOS Tweaks now leaves the Control Center switch out on iPad along with its section, and Settings search stops listing it there. Its saved setting stays in the config either way.
- **Scrolling right after switching apps**: with Lock Scrolling During Gestures on, an app that was in the background during a gesture got the signal to hold its lists only when it was opened again, and didn't scroll or take taps for about 2 seconds ([#271](https://github.com/saihgupr/RemoteCompanion/issues/271)).
- **Previous App**: goes to the right app after going Home and back to the same app, when used right after switching apps, and when an app was only open for a moment. It also works right after a respring, and skips apps that were removed and the call screen.
- **NFC scanning no longer hangs the device**: while the NFC service of iOS did not answer, as can happen right after a restart, SpringBoard waited for it and was restarted every minute. RC now asks it in the background, so only NFC triggers wait.
- **NFC scanning runs once**: background services of iOS that RC is loaded into started its NFC scan too when the screen turned off, were refused, and tried again twice a second. Only SpringBoard scans now.
- **Delay opening Version History**: the screen made every version's rows before it could slide in. It now makes only the ones on screen.
- **Delay going back to All on New Trigger and Select Action**: tapping the chosen category again took a moment to show the full list.
- **Quick back swipes no longer lock up the app**: a second back swipe made while the last screen was still sliding away could leave the app ignoring every tap until it was left and reopened. A back swipe now waits until the screen has finished moving.
- **`tap "Text"` taps visible text**: the older `tap` command took anything that wasn't two numbers as x=0, y=0 (so `rc tap "ECSTATIC DANCE"` sent a HID tap to the top-left corner and replied "Tap sent via IOHIDEvent"); a non-numeric `tap` now uses the same OCR text tap as `screen tap "Text"`, while coordinate taps work as before.
- **Assistant commands on another device now run in order**: a multi-step remote command (`play jazz on ipad`) sent its steps to the other device at the same time, so the search could run before Music had even opened and nothing played. Remote steps from the assistant now wait for the other device to answer before the next one is sent, the same way they run locally.
- **Assistant remote output is readable**: chat and the Web UI showed the raw client ID and the other device's JSON acknowledgement under each remote step. They now show the command with the device name (`play on iPad`) and stay quiet when the other device simply acknowledged.
- **Watch face changes show their result in chat**: `watch face …` steps now capture the phone's reply, so a successful switch shows the new face name and a failure (e.g. watch unreachable while faces load) shows as a red ✗ with the reason instead of silently doing nothing.
- **RC Assistant understands bare AirPlay output names**: `computer speaker`, `iphone computer speakers` and `connect computer speaker` now connect AirPlay output by device name (after Bluetooth, gated on a connect verb or the word "speaker" so no AirPlay scan happens for unrelated phrases) instead of erroring or hijacking a same-named trigger.
- **RC Assistant understands `100% volume music`**: per-app volume now accepts value-first word order (`100% volume music`, `set 50 volume youtube`) as well as `volume 50 music`, and tolerates volume-word typos (`volumem 100% music`); plain `volume 50` still means system volume.
- **RC Assistant understands `next track music`**: next/previous now accept a bare trailing player with no "on/in" (`next track spotify`, `next spotify`), and a generic player word (`next music`, `previous music`) falls back to plain now-playing transport instead of erroring — parser fix, no MusicRemote add-on change needed.
- **Tap-by-text matches across line breaks, and tap failures say so**: screen tap now matches text split over adjacent lines (e.g. a channel name wrapped as "Terrence" / "Stephens..."), via the same matcher `screen find`/`screen wait` use; an assistant tap that finds nothing now shows a red ✗ with the phone's reason instead of a green success line.
- **RC Assistant can tap by visible text**: `tap romain courtois` (or any on-screen words) taps the matching on-screen text via the phone's existing OCR `screen tap` command (the one the MCP tool uses); hardware names keep their meanings (`tap home button` → home) and coordinate taps stay blocked.
- **RC Assistant understands `press cancel button`**: no cancel-specific path — `tap`/`press`/`click`/`hit`/`push <text> [button]` all tap visible text via OCR screen tap, so `press cancel button` taps the Cancel button when one is shown; `go back` sends the edge-swipe back gesture via `button back`.
- **RC Assistant understands `clear safari history`**: `clear safari history for today`, `... for the last hour`, `... today and yesterday` and bare `clear safari history` (all time) map to the phone's `safari clear-history` ranges; only those four exact commands are allowlisted.
- **RC Assistant understands `close safari tabs`**: `close safari tabs`, `close all safari tabs` and `quit safari tabs` now run the phone's `safari close-tabs` command instead of failing (and instead of killing Safari). App open/close also gets one narrow second pass that drops filler words (`close all youtube`, `open spotify app`) before giving up.
- **RC Assistant says what is playing in words**: `what's playing` now answers with a sentence ("Nothing is playing", or "Playing: <song> by <artist> on <app>") instead of the raw `player info` JSON blob; the JSON is still in the step output for `--json`/API callers.
- **RC Assistant understands bare per-app volume phrasing**: `lower volume spotify`, `raise volume youtube by 20%`, `set volume spotify to 40` and `volume 50 music` now work like the `of`/`set` forms (`lower volume of spotify`, `set spotify volume to 40`), while plain `lower volume` and `volume 50` still mean system volume.
- **RC Assistant understands reversed lock phrasing**: `iphone lock`, `iphone off`, `iphone unlock` and `iphone on` now work like `lock iphone` / `unlock iphone`, and `iphone toggle` / `toggle iphone` toggles lock state (wakes when locked without entering the passcode, locks when unlocked).
- **On Home Screen condition on the Home Screen**: the condition only recognised SpringBoard itself as the front app, but on some iOS versions no app in front _is_ the Home Screen and the front app reads back as nothing at all, so "On Home Screen: Yes" was false while sitting on the Home Screen and the actions under it never ran. No front app (or an empty bundle ID) now counts as the Home Screen too, the same way Kill Current App already read it.
- **No "None" under Letter Tag or Excluded Apps**: a trigger with no letter tag and no excluded apps no longer shows "None" under those rows in its More menu; the count still shows when apps are excluded, and the Settings and Web UI Excluded Apps rows are blank instead of "None" when nothing is excluded.
- **Player action names are plain**: Pull Playback, Transfer Playback, Like Song, Queue Album and Queue Artist no longer carry a "(Playing App)" suffix in the action picker, run history or the Web UI — the playing app is the default, so they need no tag. The AudioStream-only queue actions take the tag instead, as Queue Album AudioStream and Queue Artist AudioStream, and the Web UI's Queue Artist also drops a "(Shuffle)" tag the app never showed.
- **Wait keeps its unit**: the Wait action's editor folded back to seconds, so a delay set as 5 min or 2 h reopened in seconds. It now keeps the s, min or h that was chosen and writes it into the action (`delay 5m`), which the tweak, the Web UI and plain `delay 300` values all read the same way.
- **Command rules fire however the command was run**: a rule watching a command (Settings > Rules > When > Command) used to fire only for commands arriving from the CLI or the Web UI command box, so a rule on `next` missed the same `next` run by a button press, a chained or scheduled trigger, or a test run from the app. Command rules now also fire when the command runs as an action in any sequence, under the same name in the picker ("Command", stored under the same key as before, so existing rules and backups are unchanged). A rule's own actions and the commands its condition checks run still never set rules off, and commands carrying a secret (unlock, passcode) are matched on their redacted form, the way the log writes them.
- **Add-on output and cold-launch timeout in CLI replies**: add-on actions whose stdout is captured into `"as"` (such as `zefy name`) now return their resolved banner subtitle instead of a generic title, surface trimmed `stderr` messages on failure, and wait up to 20 seconds (up from 10) for cold-launched apps like Spotify and Music.
- **Bare Spotify and Music queue commands**: RC Assistant now matches bare queue commands for Spotify and Apple Music and checks full subcommands cleanly.
- **YouTube links open the app on iPhone**: a YouTube link sent with `rc url` opened in Safari on iPhone (Send to iPhone links from Dia included), because an https link handed to openURL in SpringBoard goes to the default browser there. On iPhone the `url` command now sends YouTube links (watch, youtu.be and Shorts) as the app's own `youtube://watch?v=` link, keeping any start time or playlist, and falls back to the web link if the YouTube app cannot be opened. iPad keeps the web link, which already opens the app there.

## [5.0.0] - 2026-12-27

### Added
- **Rules**: Add extra automations in **Settings > Rules** with When, If, and Then. Watch any trigger and choose **Run Instead** (replaces the trigger's normal actions) or **Run As Well** (runs alongside them) when all conditions match — even if the trigger has no actions of its own. Each rule has its own name, switch, and run history, stays out of the main Triggers list and `rc list-triggers`, and is included in backups.
- **Command and Log Entry rules**: Rules can also watch any command (from the CLI, Web UI, trigger actions, chained/scheduled triggers, or test runs) or any new line in the live log containing text you choose (case-insensitive). Command rules match redacted forms for secrets (unlock, passcode), work with Log Level Off, and never trigger off their own actions or condition checks. Log rules follow the current Log Level.
- **Rules in `rc-mcp`**: `rc-mcp` has an `rc_rule` tool beside `rc_trigger`: `list`, `get`, `save` (a new rule can leave its key out and gets `rule_<UUID>`), `delete` and `enable`. It writes the same `rule_` entries over the Web UI config path, backing the config up and reading it back to check.
- **RemoteCompanion Assistant (RC Assistant)**: control your device in plain English with `rc ask`, interactive `rc chat` (`clear`, `dry-run`, `json`, `status`, and `help` built-ins), bare `rc assistant`, or `GET`/`POST /api/assistant`. Supports spoken numbers, mild typos, status queries, timers, Focus modes, multi-step `"and"` / `"then"` chains, custom routines (`rc assistant routine set|remove`), allowlist validation, and an off-by-default **Allow Unlock** setting (`rc assistant allow-unlock`). See [ASSISTANT.md](ASSISTANT.md).
- **RC Assistant media and per-app audio control**: voice support for Spotify (`Zefy Reborn`), Apple Music (`MusicRemote`), and per-app audio (`Mixer`). Opens Spotify or Music automatically before play-by-name commands (also allowing bare `<name> on spotify|music` without `play`), adds a configurable default music player (`auto`, `spotify`, `music`), adds Spotify commands (sleep timer for 15–90 minutes/off/status, now-playing status, shuffle, repeat, like/unlike, album/artist open & queue, random picks, and radio), adds Apple Music queue/append/love commands, and controls `Mixer` per-app volume, custom step deltas (`lower youtube volume by 20%`), single-app volume queries (`what is youtube's volume`), and per-app playback (`pause youtube`, `next track on spotify`).
- **RemoteCompanion Assistant Settings**: Settings > RemoteCompanion Assistant in the app lets you choose Default Music Player (`Auto`, `Spotify`, or `Music`), toggle Allow Unlock, and view, add, edit, or swipe-to-remove custom routines (all indexed in Settings search). The Web UI has the same page, saving to the same config; Allow Unlock and routine changes made from another device ask for the Web UI API Token.
- **App Menu Items**: add custom items to any app icon's long-press menu with a label, an SF Symbol icon and the apps that show it. The tweak registers them as dynamic Quick Actions in SpringBoard and runs the trigger's actions without opening the app.
- **Section index on New Trigger**: the New Trigger menu has the same left-edge letter rail as the Triggers list in List layout with no category picked, following the Index Bar style in Settings > Layout (also shown on the New Trigger layout screen). Sections are listed alphabetically (New still first when present), so the rail letters run in order.
- **Minutes and hours in Wait**: the Wait (Delay) action takes minutes and hours as well as seconds (`s`, `min` and `h` buttons, or `delay 5m`, `delay 2h`, `delay 1h30m`). Rows, run history and the Web UI show formatted units while the value stays saved in seconds so existing sequences, backups and `delay 300` keep working.
- **Wait Until time limit options and inline editing**: Wait Until adds a Continue / Stop choice (`timeoutAction`) when the time limit runs out, displays the time limit on its pill, and edits right in the row like Delay (starting expanded when newly added). The condition remains editable from the long-press menu, and Edit Time Limit uses the delay stepper.
- **iPad Portrait Top**: Swipe Triggers adds an iPad-only buffer below the top edge where status bar gestures and Top Swipe Down start in portrait. Adjust on Screen gains a Screen tab on iPad with a draggable top edge and − / + buttons, mirrored in the app and Web UI. It starts at 0, so phones and landscape are unchanged.
- **NFC tag read notification**: posts Darwin notification `com.saihgupr.remotecompanion.nfc-tag` with the tag ID in notification state whenever a tag is read, whether or not a trigger exists for it. See [ADDONS.md](ADDONS.md).

### Changed
- **Developer Mode removed from the Web UI**: the Web UI's Diagnostics page no longer shows the Developer Mode switch or its description. It remains in the app under Settings > Diagnostics.
- **Wait keeps its chosen unit**: reopening a Wait action preserves `s`, `min` or `h` and writes it back into the action (such as `delay 5m`) instead of folding back to seconds.
- **Player action names are plain**: Pull Playback, Transfer Playback, Like Song, Queue Album and Queue Artist drop the "(Playing App)" suffix in the action picker, run history and Web UI. The AudioStream-only actions read Queue Album AudioStream and Queue Artist AudioStream, and Web UI Queue Artist drops "(Shuffle)".
- **No "None" under Letter Tag or Excluded Apps**: empty Letter Tag and Excluded Apps rows stay blank instead of showing "None" in the trigger's More menu, Settings and Web UI; the count still shows when apps are excluded.
- **RC Assistant naming and icon**: shortened to RC Assistant with the Listening Arcs icon and a simpler chat greeting.

### Fixed
- **YouTube links open the app on iPhone**: `rc url` sends YouTube watch, `youtu.be` and Shorts links as `youtube://watch?v=` on iPhone, keeping any start time or playlist and falling back to the web link if YouTube cannot open. iPad keeps the web link.
- **Control Center reopens when triggered while still closing**: treats `isDismissedOrDismissing` as closed so triggering Open Control Center during the dismiss animation reopens it instead of closing it again.
- **Swipe trigger overlay stays upright**: keeps the Adjust on Screen / swipe trigger overlay upright in landscape and portrait (only flipping for upside-down portrait).
- **Add-on output and cold-launch timeout in CLI replies**: add-on actions capturing stdout into `"as"` (such as `zefy name`) return their resolved banner subtitle instead of a generic title, surface trimmed `stderr` errors on failure, and wait up to 20 seconds (up from 10) for cold-launched apps like Spotify and Music.
- **Bare Spotify and Music queue commands and Apple Music queries**: matches bare queue commands cleanly, checks full subcommands, and keeps genre and playlist keywords for Apple Music queries.

## [4.9.0] - 2026-12-20

### Added
- **Location triggers**: New Trigger > Location runs a trigger when you arrive at or leave a place picked on a map. It asks for Location access set to Always and shows a note at the top while it is not granted.
- **Brightness Up and Down**: `rc brightness up [N]` and `rc brightness down [N]` step the screen brightness by N percent (10 by default) and print the level they land on, the way the volume steps do, and `rc brightness` (or `rc brightness status`) prints the current level. Both steps are in the app's action picker and the Web UI under Device Controls, with their own banner toggle and a result banner showing the new percentage.
- **Search in Notification Banners**: Settings > Banners has a search field over its list, finding actions by name as you type, within the category picked above.
- **Keep Audio When Locked**: Settings > iOS Tweaks has a Playback switch that keeps audio playing when the phone or iPad locks in supported video apps, the way Picture in Picture does, and puts the video back when the app is active again. It detaches the playing AVPlayer from its on-screen layer and holds the app's own pause and item-teardown calls while the device locks, so nothing is paused and resumed. It is off until switched on; the Web UI and `rc tweaks keep-audio [on|off|toggle]` control the same switch.
- **Hide AssistiveTouch Button**: Settings > iOS Tweaks has an Accessibility switch that hides the floating AssistiveTouch button while AssistiveTouch keeps running, so a connected accessory's gestures still work. The nub is hidden in `com.apple.assistivetouchd`, where it is drawn, and comes back when the switch is turned off. It is off until switched on; the Web UI and `rc tweaks hide-assistive-touch [on|off|toggle]` control the same switch.
- **2-finger distances**: Swipe Triggers adds 2-Finger Top Slide and 2-Finger Bottom Slide (28 points by default) and 2-Finger Swipe (32 points), how far the fingers move before those triggers run, in the app, the Web UI and Adjust on Screen. Every swipe trigger's distance can now be set, except Bottom Swipe Down, which uses iOS's own Reachability swipe.
- **Layout for Select Condition**: Settings > Layout has a Conditions screen for the If, Else If, Repeat While and Wait Until condition picker, with List or Compact, Per Row, Section Headings, Tile Names and Category Bar like the other screens. In Compact a condition's tile opens its choices on a page of their own. It starts as before: a list with no category bar.
- **Version History**: Settings has Version History at the top, listing every release's highlights newest first, each opening its own list.
- **Category Bar Off**: Layout can turn a screen's category bar off as well as set how many lines it takes.
- **Select several actions in the Web UI**: the action list's more menu has Select Actions, with Select All and Deselect All, a count and Copy/Delete in a bar at the bottom, and Paste N Actions or Paste N Actions Below. Nested If and Repeat blocks expand as a whole.
- **MCP capture and replay**: `rc-mcp` can capture a trigger sequence and replay it, with dry-run defaults and a confirmation before actions or Power.
- **Annotate & Send without a screenshot**: the Developer Mode action can send just a note, and open a new Freebuff chat in a project.
- **Remove Top Gap in Control Center**: Settings > iOS Tweaks has a Control Center switch that lifts Control Center's modules into the empty band under the status bar, so less of the screen is wasted at the top. It is off until switched on, and applies the next time Control Center opens.
- **Transfer and pull playback between devices**: `rc player transfer [--to <client>]` hands what is playing to another device set up as a Remote RC Client, waiting until that device has the item (even on a cold app start), lining the positions up and only then pausing this one, and `rc player pull [--from <client>]` brings that device's playback here at the same position, waiting the same way before pausing that device. YouTube is built in via `RCYouTube` (no add-on required); Apple Music hands off via the MusicRemote add-on (which sends the track, queue and position itself); Spotify hands off via the Zefy Reborn add-on on both devices (reading the playing track URI from Zefy's now-playing state, starting it on the other device with `zefy play`, and lining up the position). `rc player seek <position>` sets the playing app's position on its own. A YouTube tweak such as YTKace or YTLite can hide the player response that names the video, leaving the captured link on an older one; the link is then checked against the title and, if stale, the playing video is found by title and checked the same way, so the other device gets the right video or a clear error instead of the wrong one. `rc player info [--raw]` prints what is playing as JSON, and `GET /api/nowplaying` serves the same to another device, needing the API token over the network. `rc player handoff [--to <client>]` checks both ends without changing playback (`--raw` for JSON), and Test Kit's Handoff suite runs the same checks on each device. Transfer and pull wait for the receiving app to report playing (a cold app start can take several seconds), pause both ends, line the position up while they are stopped, and resume the receiving app from that spot; the sending device pauses only after that; if the receiver never starts, the source keeps playing. Both actions are in the action picker, notification banners, and the Web UI under Media.
- **Audio to iPhone / iPad**: `rc airplay iphone` moves the audio output back to the device's own speaker from AirPlay speakers, a Bluetooth speaker or CarPlay, without opening Control Center, and `airplay disconnect` now does the same instead of being listed but unimplemented. It is in the app's action picker and the Web UI under Connectivity, named Audio to iPad and printing `Audio Output: iPad` when the device is an iPad.
- **Three-, four- and five-finger gestures**: every multi-finger gesture — tap, swipe left/right/up/down, rotate clockwise/counter-clockwise, top slide down and bottom slide up — now takes 2-5 fingers, each with its own trigger (`trigger_three_finger_tap`, `trigger_statusbar_four_finger_swipe_down`, `trigger_bottom_five_finger_swipe_up`, and so on). The New Trigger menu lists the nine gestures by name only (Finger Tap, Finger Swipe Left, and so on) and asks how many fingers when one is added — 2 through 5 — opening the count that already exists instead of adding it again, so a three-finger Tap needs no two-finger Tap first and two counts of one gesture sit side by side, each count marked Added on its own line of that question; the count is a Fingers choice in the trigger's More menu, which moves the whole trigger (actions, enabled state, name, letter tag, excluded apps and run history) to the new key and points chain steps and favorites at it. If that count already has its own trigger it offers to open it instead. The actions screen also shows the count as a **3 Fingers** button in the navigation bar, so it is visible without opening a menu. A gesture is locked to its count: a three-finger swipe never fires a two-finger trigger, and six or more fingers are ignored. The Web UI has the same nine rows, the same count question and N-finger icons, Settings > Swipe Triggers relabels the three distance rows Multi-Finger, and the app, tweak and Web UI all read one trigger catalog (`RCTriggerCatalog`, mirrored into the Web UI by `tools/trigger-catalog.py`).
- **Authenticate action and Require Face ID / Touch ID**: a new Authenticate step asks for Face ID or Touch ID (with the device passcode as fallback unless turned off) before the next actions run. Cancel, a failed check, timeout (30 s default), or a stopped run ends the sequence. Require Face ID / Touch ID in the trigger's More menu (in the app and Web UI) adds or removes the Authenticate step at the top, Touch ID triggers pause while the prompt is open, and `rc authenticate` runs the prompt and logs the result.
- **On Lock Screen and On Home Screen conditions**: new Device conditions for checking whether the device is on the Lock Screen or Home Screen, in the app, tweak and Web UI.
- **Front Application matches multiple apps**: the Front Application condition can tick several apps (`expectedValues`, keeping `expectedValue` as the first for older builds), in the app and the Web UI.
- **Index rail styles**: Settings > Layout adds Glass, Dots, and Card styles for the Triggers section index rail and its floating popup. New installs start on Glass.
- **Status Bar Double Tap setting**: Swipe Triggers > Taps and Holds sets the double-tap window (0.20–0.80 s, default 0.35 s) in the app and the Web UI, and sets how long a single-tap trigger waits.
- **Web UI undo and redo**: undo and redo buttons in the Web UI action sequence editor.

### Changed
- **Dynamic Island triggers removed**: the Dynamic Island Tap and Hold triggers are gone; the Dynamic Island condition and `rc island` remain.
- **Disable Vibration When Unlocked**: the iOS Tweaks switch was named for the stock behavior it kept (Vibrate When Unlocked), so it started on and its off position turned the tweak on, unlike every other switch. It is now named for the tweak and starts off; on stops notification vibration while the phone is unlocked, with banners, sounds, alarms, calls and critical alerts unchanged. The saved setting is the same, the Web UI has the same label and wiring, and `rc tweaks unlocked-vibration` now shows the same state as the app instead of the opposite one.
- **Status Bar Hold**: Swipe Triggers > Holds sets how long a touch on the status bar is held before it counts as a hold (0.3 s by default, 0.2 to 0.8 s), in the app and the Web UI.
- **Web UI nested cards**: a nested If or Repeat now insets its rows' cards the way the app does, with the nesting rails on the card edges.
- **Web UI picker search and If blocks**: opening the action, condition, app, symbol, Home Assistant or Keyboard Maestro picker puts the cursor in its search field; the If block menu adds Add Else If, Add Nested If, Add Else, Remove Else, Edit Condition and Delete Else If; touching and holding a row opens its menu.
- **Variable comparison chips**: comparisons wrap, and four fit on the first row.
- **Disable Wake Screen on Power and Disable Charging Haptics**: like Disable Vibration When Unlocked, the two Power switches were named for the stock behavior they kept (Wake Screen on Power, Charging Haptics), so a new install showed them on and their off position turned the tweak on, unlike every other switch. They are now named for the tweak: on keeps the screen dark when power connects or disconnects while the display is off or dimmed, or stops the charging vibration and chime, and off leaves iOS alone. Both start off, the saved settings are the same, the Web UI has the same labels and wiring, and `rc tweaks` lists them under the new names.
- **Copying the Web UI API token shows a toast** instead of an alert dialog.

### Fixed
- **Touch ID triggers in Settings**: a finger used on Settings > Touch ID & Passcode, to see which box it belongs to or to add one, no longer fires Touch ID Tap or Hold. The touch is tracked so its lift cannot fire after the page closes either.
- **Changing or clearing the Web UI API token**: the page switched to the new token and reloaded while saving, so the reload brought the old token back and a change made from another device was refused by the phone, which checks the token in use. It now saves with the current token first, then switches and reloads, and puts the old token back if the save fails.
- **Web UI app picker**: choosing an app now adds it to the action; the choice was cleared when the picker closed.
- **Variable condition icon**: the Variable condition in the If condition picker, and in its search results, shows the italic x used for Variables instead of the square root symbol.
- **Keep Default Action for Find My Sound in the Web UI**: turning it off now sticks; it used to remove the setting, which for this trigger means on.
- **No dark band on a swipe back to New Trigger**: going back from a screen with a small title, such as Notification Tap's Notification or Focus, the bar grew to New Trigger's large title at once and showed as a dark band over that screen until the swipe ended.
- **Set Orientation on iOS 17 and later**: the action and `orientation set` turned only SpringBoard's own windows, so the app stayed as it was and the Dynamic Island was drawn sideways on a portrait screen until a respring. iOS 17 decides the orientation in SpringBoard's traits pipeline, so the orientation asked for now goes there, and the app turns with the screen. The phone takes over again when it turns, as before. With rotation lock on, the lock moves to the new orientation, where before it stayed put. iOS 16 had the same problem and goes through its earlier form of the pipeline now (checked in the iOS 16.1 and 16.4 simulators, not yet on a phone). On iOS 15, with rotation lock off, the screen went straight back the way the phone was held; Set Orientation now turns rotation lock on in the orientation asked for until the phone turns or Auto is chosen, and a lock it leaves behind across a respring is taken off as SpringBoard starts. Before each turn, Set Orientation sets the state of the Darwin notification `com.saihgupr.remotecompanion/orientation` (the orientation in the low 8 bits, a count above) and posts it, so tweaks that hold the screen, such as ConfirmRotate Reborn, can tell its turns from the phone's.
- **Lua Script actions from the Web UI run** (#232): the Web UI saved them as `lua:CODE`, a form the tweak never ran, so the action was skipped without a word while the rest of the sequence ran. New ones are saved as `Lua CODE`, as the app saves them, and ones already saved as `lua:` run as they are, as code or as the file they name. Like the other Lua forms, `lua:` now needs the API token from another device. Editing a `lua /path/script.lua` action in the app keeps it a file instead of turning the path into code, and `rc lua X` runs the file X when there is one and otherwise X as code, as `rc help` describes it.
- **The app crashed at launch on some phones (#240)**: on an iPhone 15 Pro Max with iOS 17.0, every version after 4.1.0 closed as soon as it opened, and Settings crashed on 4.1.0. The app wasn't allowed to use the GPU, so drawing a styled icon in a list fell back to an OpenGL path that crashed. It may now use the GPU and the shared graphics buffers.
- **Duplicate paste in Freebuff**: a note is pasted once when Freebuff's composer shows its placeholder.
- **On Home Screen condition on the Home Screen**: the condition only recognised SpringBoard itself as the front app, but on some iOS versions no app in front _is_ the Home Screen and the front app reads back as nothing at all, so "On Home Screen: Yes" was false while sitting on the Home Screen and the actions under it never ran. No front app (or an empty bundle ID) now counts as the Home Screen too, the same way Kill Current App already read it.
- **Favorites stay in their category**: a favorited trigger shows under Favorites and in its own section, so picking a category like Apple Watch no longer leaves it missing from that list, in the app and the Web UI; the single-grid compact layout still lists each trigger once.
- **Touch ID triggers fire again after a system prompt closes**: suspended `CoreAuthUI` no longer counts as an active Face ID / Touch ID prompt, so Touch ID Tap and Hold resume once a prompt closes.
- **Status bar double taps require two real taps and hold scroll-to-top**: touches are paired once by their own timestamps, and SpringBoard holds the system scroll-to-top action during the double-tap window when a double-tap trigger is configured for that side (dropping it if the second tap arrives, passing it through otherwise).
- **Pausing button triggers no longer stops NFC tags**: NFC tags continue firing while button triggers are paused, and remain available as chain steps.
- **iOS 14 arm64e load crash**: builds `arm64e` without signed Objective-C class data pointers (`-fptrauth-objc-class-ro`) so SpringBoard and the Control Center provider load cleanly on A12+ devices running iOS 14.
- **Watch settings on iOS 17**: uses the iOS 17 runner calls instead of crashing SpringBoard, routes execution through `siriactionsd`, and reads the Watch's response and error properly.
- **iPhone-only tweaks hidden on iPad**: Charging Haptics, Disable Vibration When Unlocked, and Send to Watch When Unlocked are omitted on iPad in the app, Web UI, and `rc tweaks` (Wake Screen on Power stays, and saved settings are kept).
- **Hide AssistiveTouch applies to early rockers**: buttons already present before the switch loads are hidden once the setting is read.
- **Web UI import dialog and swipe settings repaired**.

## [4.8.0] - 2026-12-13

### Added
- **Test Kit Coverage**: Test Kit has a Coverage page listing every trigger in the New Trigger menu, every action in the action picker and every If condition, each with the suites that test it on this phone or marked Not Tested (a filter shows only those). `testkit coverage` (`/api/testkit/coverage`) gives the same from the tweak.
- **Chained Triggers**: New Trigger > Combinations > Chained Trigger runs its own actions when its steps happen one after another, in order, each within a set time of the last (Within, 2 s to begin with). Steps are quick, deliberate triggers (buttons, screen gestures, Shake, NFC tags, Control Center buttons and the like) and need no entry of their own; a trigger that's only a step isn't listed on the Triggers screen. Under Existing Triggers, each step is Enabled (its own actions run as usual) or Disabled (they wait while the chain is under way, and run only if it doesn't complete). Its icon shows its steps: in a list, up to three side by side, scrolling along a longer chain; in Compact, across the tile in a slow, endless scroll with faded ends; elsewhere one at a time, sliding from one to the next (with Reduce Motion, still: the first three and "+N", or a small grid). Edit Steps opens with the chain's steps: each tap on a trigger adds it as the next step (a trigger can be more than one), its step numbers shown on it, and the steps themselves come first, in their own section (tap one to take it out, touch and hold to move it); it has a search; and Settings > Layout has a Chain Trigger screen for it (Layout now picks its screen from a row of chips, which scrolls when there are more than fit). Its settings button changes the steps.
- **Dynamic Island triggers and condition**: Dynamic Island Tap and Dynamic Island Hold run when the island is tapped or held for half a second, in portrait, while it isn't expanded. They come before the status bar's center zone. Unless Keep Default Action is on, the island doesn't open or expand the Live Activity as well. The Dynamic Island condition checks for a Live Activity running or none, and for the island expanded or not, and `rc island` shows what's in it. All of this appears only on phones with the island.
- **Letter tags**: any trigger's More menu has Letter Tag, for one letter or digit shown in a small badge on its icon, as NFC tags and other created triggers have. On a created trigger it takes the place of the letter its name gives; empty takes it off.
- **Choose from Menu**: a block in Scripting & Logic, built like If: Choose from Menu, an Option row for each choice with its own actions under it, and End Menu. When it runs, a card in the middle of the screen lists the options, over any app and on the lock screen (it wakes the screen first). The option picked runs, `{menu}` holds its name for the rest of the run, and the actions after End Menu follow. Cancel, a tap outside the card, or the time limit (10 s unless set; 0 waits) ends the trigger there, or the time limit can pick an option instead. Menus can nest. Options sit indented under the menu, with their actions one level further. Each has an icon: one picked for it, or its number in a circle. Adding the action, or tapping any of its rows, opens its own page: the title; the options (tap to rename, pick an icon from the same symbol picker as banners, or delete; drag to reorder, and their actions move with them; Add Option); the time limit (Off, 5, 10, 15, 30 or 60 s); and, with a time limit, what happens when it runs out (Cancel the Trigger, or one of the options). Tapping an option in the trigger's list offers Add Action to This Option, which puts the new action under it rather than at the end of the list. The Web UI edits them too.
- **What's New**: the first launch after an update shows a card with the version's new features, and a first install shows a short welcome on the same card. Settings has What's New at the top to see it again. New Trigger and Select Action list the version's new triggers and actions first, under New, each marked (a red dot in a list, a NEW badge on a tile) until it's used or dismissed (the cross or a swipe in a list, touch and hold on a tile, or Dismiss All).
- **Rotate Screen Clockwise / Counterclockwise**: `rc orientation rotate clockwise|counterclockwise` turns the screen a quarter turn from where it is now, in the direction you pick. It is a one-tap action in the app and the web UI, and holds the way Set Orientation does.
- **Dance Party**: `rc dance party [on|off]` runs the torch with the music playing in the room, following the bass. Bare `rc dance party` toggles it. It stops after about 15 seconds of quiet or a 15 minute timeout, and headphones or Bluetooth mean the microphone hears nothing to follow. It is also under Device Controls in the action picker as a toggle, like Flashlight.
- **Flashlight brightness options**: `rc flashlight low|medium|high|max` sets one of the four levels iOS's own slider uses, `rc flashlight up|down [N]` steps from the current level (25 by default), and `rc flashlight status` now prints the level, e.g. `Flashlight ON (75%)`. `on` takes the same names or a percentage, and `torch` and `flash` accept everything `flashlight` does.
- **Record a gesture from Play Gesture**: the Play Gesture page starts with Record New Gesture. It asks for a name, steps aside for you to do the gesture and tap Stop, and comes back with the new gesture picked, so a new action doesn't need a trip to Settings > Gestures first. A gesture can be deleted there too: swipe it left, or touch and hold it.
- **Spotlight and Reachability actions**: `rc spotlight` opens Spotlight over the home screen or an app, as Command-Space on a keyboard does (`toggle`, `open` and `close` say which), and `rc reachability` slides the screen down within reach (`on`, `off`, `status`). Reachability needs Settings > Accessibility > Touch > Reachability turned on, and says so if it isn't. Both are under Apps & Navigation in the action picker.
- **`previous` as an alias for `prev`**: `rc previous` skips to the previous track, the same as `rc prev`, in scripts and the CLI.
- **Section index on the Triggers screen**: a letter index down the left edge jumps to the first section under each letter as a finger slides along it, with a star at the top for Favorites. A floating capsule lists every section filed under the letter under the finger, the one the list jumps to at full strength and the rest quieter, every new letter gives a haptic tick, and the list glides there with the scroll indicator kept out of sight. It shows in List mode with more than one letter, and steps aside for the Compact grid, a picked category and an empty list.
- **Queue the playing album or artist**: `rc player queue album` and `rc player queue artist` queue from whichever music player is playing, using that app's add-on (Music through MusicRemote, Spotify through Zefy, AudioStream through its own add-on). `--player music|zefy|audiostream` picks one by hand. Both are in the action picker and the Web UI under Media.
- **Like or love the playing song**: `rc player like` (or `rc player love`) toggles the heart on whichever music player is playing, through that app's add-on: MusicRemote's loved flag in Music, Zefy's like in Spotify. `--player music|zefy` picks one by hand. AudioStream keeps no liked state. It is in the action picker and the Web UI under Media.

### Changed
- **Touch ID Hold is quicker**: a finger resting on the Touch ID sensor counts as a Hold after 0.35 s instead of 0.5 s, so it answers as fast as Volume Hold. Settings > Triggers > Buttons > Button Timing has Touch ID Hold to change it (0.20 to 0.80 s), in the Web UI too. On the lock screen the extra 0.3 s wait for the unlock to win is unchanged.
- **Picker list icons**: in List layout, New Trigger and Select Action show the icons their Compact tiles have, larger and in the text's color, instead of small grey symbols.
- **Letter index appears under a finger**: the section index on the Triggers screen stays out of sight until a finger lands in the left margin, then fades away when the finger lifts, instead of sitting on the edge of the list all the time. Sliding into the floating capsule still picks any category under the letter.
- **Triggers in alphabetical order**: the trigger sections are sorted by name, with Favorites kept at the top, so the list, the category chips and the letter index all agree on where a category is. The triggers inside a section keep their order.
- **Annotate toast**: a successful send to OpenCode is just "Sent to OpenCode" or "Pasted to OpenCode", without the session title underneath, which was long and often named the device.
- **Home Button haptic**: the Home Button action gives a tap as it runs, like the real button, so a press that takes the screen away still answers. It is on by default and follows the Haptics switch and the Excluded Apps list, the same as `rc haptic`.
- **Faster test suites**: Button Triggers, Gestures & Sensors and Stock vs Tweak no longer wait a fixed time after every step. A step ends once its triggers have fired and the longest button window (or, for Stock vs Tweak, what iOS shows) has settled. Steps the test kit does itself in Gestures & Sensors also pause less before and after.
- **Web UI menu editor**: Choose from Menu has its own page in the Web UI, as in the app: the title, the options (rename, icon from the banner icons, move up or down, delete with their actions, add), the time limit and what happens when it runs out. Tapping an option in the trigger's list offers Add Action to This Option, which puts the new action at the end of that option.
- **New Trigger large title**: the New Trigger picker uses the same large title as the Triggers screen it opens from, instead of a small one at the top.
- **Settings layout**: Advanced Settings is gone. Settings is arranged like iOS Settings: Enable All Triggers on its own at the top, then Triggers (Buttons, Swipe Triggers, NFC, Excluded Apps), Appearance (Layout, Banners), Connections (Web UI, Integrations, Add-ons), Data (Gestures, Variables, Backup) and System (iOS Tweaks, Security, Diagnostics). Every row opens a page, and each has a white symbol on a rounded square of color. A name too long for its line wraps onto the next. The Web UI page holds its switch, Access, Open in Safari and the address; Backup holds Export and Import; Diagnostics holds Logging, Developer Mode, Activity (what Running was) and Test Kit. The chips at the top show one group at a time, with less space around the headers, and a search field finds any setting by name, here or on a page, and opens it with the row highlighted. Swipe Triggers splits its values into Zones and Distances, with Lock Scrolling During Gestures. The Web UI's Settings has the same groups and pages, apart from the ones it doesn't have (Excluded Apps, Gestures, Add-ons, Variables). `remotecompanion://layout`, `banners`, `buttons`, `swipes`, `nfc`, `webui`, `backup`, `security` and `diagnostics` open a page (`developer` still works); `remotecompanion://advanced` opens Settings. No existing setting or config key changed.
- **Setting things up where they're needed**: an action that needs a server or another device (SSH, Annotate & Send, Remote RC) offers Add Server or Add Device when there's none, and at the end of the list when there are some. The editor opens right there, and the new one is picked once it's saved. The Home Assistant and Keyboard Maestro pickers offer Set Up when they aren't set up, and load their lists once you're back. A trigger's More menu has its Excluded Apps, and for a swipe, button or NFC trigger, Adjust Zones, Button Timing or NFC Scanning. It also has Delete Trigger, below Clear All Actions, which asks first.
- **Export without passwords and tokens**: Settings > Data > Backup has Include Passwords and Tokens, off to begin with. Left off, an export hides the passwords and tokens saved for Home Assistant, MQTT, Keyboard Maestro, SSH servers and Remote RC devices, the Web UI's API token, passcodes typed into Unlock and Lock Toggle actions, and saved variables. Importing that file keeps the ones the device already has; on another device they're entered again. The Web UI's export has the same switch, and its import now takes a full backup from the app (its configuration). `rc backup config no-secrets` makes one from the command line.
- **Icon picker**: it's a fifth screen in Settings > Layout, Icons, with Per Row (4 to 6), Tile Names and its own Category Bar Lines (the bar now takes that many lines; it was always one). It starts at 6 per row, names hidden and 2 lines. Tapping an icon marks it and Done keeps it, so others can be tried first; Back leaves the icon as it was. Its category chips have icons too.
- **Settings without category chips**: the main Settings screen no longer has a category bar; its groups are all shown, with search above them.
- **Layout, screen by screen**: Settings > Layout sets up Triggers, New Trigger, Select Action and Banners each on its own, picked with the control just above the settings (the preview shows that screen). Each has List or Compact and Category Bar Lines, and in Compact: Per Row (2 to 4 on Triggers, 3 to 5 on the others), Section Headings (Hide puts everything in one grid while no category is picked) and Tile Names (Hide turns the tiles square around a much larger icon; VoiceOver still reads each name). Triggers keeps the settings it had; the other screens start out as they looked.
- **Layout preview**: Settings > Layout shows a small copy of Triggers, New Trigger, Select Action or Banners at the top, drawn with the app's own grid, tiles, rows and category bar and sample triggers and actions. It shows the screen picked above the settings and changes with each of its settings, and with Wrap Long Names.
- **Activity**: Running is now called Activity (it shows the runs going now and the ones before them), and it and Test Kit have icons on the Diagnostics page.
- **Number settings are sliders**: Button Timing and Swipe Triggers set each value with a slider in fine steps (0.01 s, 1 pt or 1%), between − and + buttons that repeat when held, with a mark at the default (in its right place from the start). A round button before − puts the default back, and turns into Undo, which puts the value from before back. It and the lock are held, not tapped: a ring around the button fills, and it acts once full. A lock after + (held the same way; a quick tap on either fills a quarter of the ring, to show it wants holding) keeps a value from being changed by accident until it's unlocked the same way, in the app, the Web UI and Adjust on Screen (which draws a locked handle, both of the edge strip's, gray with a white padlock, gives a firm bump instead of moving it, and leaves it out of Revert and Reset). Locks are kept in the config's new `lockedSettings` list. Tapping the value shows the setting's range and default and types an exact value. The range is what the tweak accepts. The Web UI has the same sliders.
- **Selected apps first**: when picking several apps (Excluded Apps, and other lists of apps), the ones ticked are listed together at the top, and move there or back as they're ticked.
- **Settings pages tidied**: Banners opens straight to its list, with Wake Screen in a card above it. Security adds Saved Passcode (save, change or forget the passcode Unlock Device and Lock Toggle enter). Open Web UI is now Open in Safari, with an arrow out of the app, and an Address row that copies the address. iOS Tweaks is two groups, Power and Notifications, with icons and switches named for what they keep on (Wake Screen on Power, Charging Haptics, Vibrate When Unlocked); the saved settings are the same, and search finds them. Excluded Apps shows each trigger's icon, its section icons, and the icons of the apps it excludes. Variables lines up with the rows around it. Experimental NFC explains itself the first time it's turned on, as well as when it turns NFC With Screen Off to Off.
- **Settings spacing**: the first section header sits closer under the large title, matching the Triggers screen, while the gaps between the rest of the sections stay the same.

### Fixed
- **SSH Host's Password / Private Key choice**: it fills its row again, instead of sitting small at the left.
- **Add-on changes need the API token**: `addons root`, `addons set`, `addons enable` and `addons disable` could be sent through the Web UI's command address by any device that reached it, without the token. Run as Root lets an add-on's programs run with full access to the phone, so these now need the token, like `exec` and `var`. Listing, reloading, checking and reading settings don't, and the app and the phone itself are unaffected.
- **Running a trigger by its key needs the API token when its actions do**: `trigger:NAME`, or a trigger's key on its own, sent through the Web UI's command address ran that trigger without the check `trigger NAME` gets, so a trigger with Terminal or root actions could be run from another device without the token. All three forms are checked the same way now.
- **Swiping up on a notification in landscape ran a status bar swipe** (#209): a banner over a landscape app reports its touches turned with the app, and they were read as if the phone were upright, so swiping the banner away could run Status Bar Swipe Left or Right. Touches in a turned window are now turned back first, for every swipe and edge trigger.
- **Opening a value in the action list made the list jump**: tapping a row's value (a Wait's seconds, say) or folding it again, with Wrap Long Names on, sent every other action away and slid them back in from far up. The table now remembers each row's height and moves only the rows below, which slide out of the way and back.
- **`root` and the IAmLazy backup on rootful jailbreaks**: both only looked for the root helper where rootless jailbreaks put it (`/var/jb/usr/bin/rc-root`), so on a rootful phone `rc root ...`, `rc sudo ...` and the backup did nothing. They now use `/usr/bin/rc-root` there, and the backup also finds IAmLazy itself, its backups folder and RC's fix for it at the rootful paths. `ialazy list` and `rc pull-backup` also find backups saved by older IAmLazy versions (`.tar.xz`), which they skipped.
- **Editing a Timer or Clear Notifications action in the Web UI**: tapping one already on a trigger did nothing, because the editor read the action through a helper that was missing. It opens with the action's settings now.
- **Blank icons in the Web UI**: about twenty icons named symbols the Web UI's icon set doesn't have, so they showed empty: If and If Condition, Previous App, AirPlay and audio output, AudioMix, Screen Recording and Record Gesture, Snapper Freeze, Tap and Hold, Wake on Wrist Raise, REST API Call, the Video Camera action, the Flashlight, Screen and Volume conditions, and others. Each uses the nearest icon the set has.
- **Control Center button trigger icon in the Web UI**: these triggers showed a blank icon, because the Web UI's icon font has no switch symbol. They show sliders now.
- **Web UI settings pages open again**: Buttons, Swipe Triggers, NFC, Layout, Web UI, Backup, Security and Diagnostics did nothing when tapped. Opening them still called the Tweaks row's count, which was removed along with the count.
- **Side and bottom gesture interference (#189)**: side-edge, bottom-up, and top-down gesture recognizers no longer block other tweaks' SpringBoard gestures (such as InstaLauncher or SquidGestures), unused edges or zero-action/excluded triggers no longer claim touches, bottom-up/top-down touch capture scales with the configured Swipe Triggers distance, and tiny horizontal jitter at the start of an upward Home swipe no longer cancels closing an app when Bottom Bar Swipe Left/Right is enabled.
- **Large title on the Triggers screen**: the main screen opened, and came back from a trigger, with the small title even though the list was at the top. The category bar added its space before the table was on screen, so the navigation bar started collapsed and only opened after a scroll. The space is added after the first layout now, so the large title shows from launch and on the way back.
- **Bluetooth low-energy connect and disconnect**: `rc bluetooth list` now adds the low-energy devices iOS has paired, which live in a separate bluetoothd database, so a BLE mouse or keyboard such as Glisse appears alongside the classic devices. `bt connect` and `bt disconnect` use that bond's address to reach the device. iOS has no per-device way to drop an LE link, so `bt disconnect` turns off Allow New Connections (the switch Settings shows) to keep it down, and `bt connect` turns it back on; the Settings banner is expected until then. A device that is not paired yet gets the one-time pairing step, because iOS does not let an app pair an accessory; the old advice to forget the device or turn Bluetooth off and on is gone.

## [4.7.0] - 2026-11-19

### Added
- **Status bar zones**: New Trigger > Status Bar adds a tap, a double tap, and a swipe left and right for each of the left, center and right of the status bar. A zone's own trigger runs when it's set up; otherwise the whole-bar Double Tap and Swipe Left/Right run as before. A tap waits briefly for a second tap when a double tap is set up. Swipe Triggers adds Status Bar Height: how close to the top a status bar gesture has to start (25 points by default; 40 or more suits phones with the Dynamic Island, where taps on the status bar land further down).
- **Top Swipe Down triggers**: Status Bar gains three Top Swipe Down zones (Left, Center, Right) for a swipe down that starts within 25 points of the top edge. A zone with actions runs its trigger instead of pulling Notification Center; the pull is held back and slides closed again. The Web UI and Excluded Apps list them with the other status bar triggers.
- **Bottom Swipe Down triggers**: Bottom Bar Gestures gains a three-zone Swipe Down (Left, Center, Right) in place of Reachability. They use iOS's own Reachability gesture, so they react exactly where Reachability does and add no new touch handling: a trigger with actions runs instead of Reachability, or as well with Keep Default Action. Reachability has to be on in Settings > Accessibility > Touch, and phones with a Home button leave the three triggers out.
- **Open Notification Center action**: opens Notification Center, or closes it when it is already open, from the app, the Web UI, add-ons and `rc notification-center`. Control Center is put away first, and while the phone is locked nothing happens, so the action never starts an unlock.
- **Tweaks screen**: Settings lists Tweaks under Variables, and it holds iOS behavior tweaks that are off by default. Disable Wake Screen On Power keeps the screen dark when a charger connects or disconnects while the display is off or dimmed; battery and charging triggers still update. Disable Power Connected Haptics stops the charging vibration and chime. Disable Vibration When Unlocked stops notification vibration while the phone is unlocked, with banners, sounds, alarms, timers, calls, and critical alerts unchanged. Send to Watch When Unlocked forwards notifications to the Watch while the iPhone is unlocked, following each app's Watch notification settings. The Web UI has the same rows and screen, and `rc tweaks` lists every switch with `rc tweaks <wake-on-power|power-haptics|unlocked-vibration|watch-notify> [on|off|toggle]` to set one, or `rc tweaks all on|off` for every switch. The app reloads its copy when the tweak saves a change, so a switch flipped from the CLI, a trigger, or the Web UI moves on an open screen too.
- **AssistiveTouch from scripts**: `rc assistive touch [on|off|toggle|status]` puts the AssistiveTouch on-screen button on or takes it off without a respring, and prints whether it is on. `assistive-touch` and `assistivetouch` work too, and bare `rc assistive touch` toggles. It is in the action picker, the Web UI's list of commands that answer with a value, and `rc help`, and a trigger that runs it shows the state it switched to.
- **Control Center and Notification Center conditions**: If, Repeat While and Wait Until can check whether Control Center or Notification Center is open or closed, under Device. The lock screen counts as Notification Center closed. `rc control center status` and `rc notification center status` print the same.
- **Swipe Triggers settings**: Advanced Settings (and the Web UI's settings) adds a Swipe Triggers section. Edge Strip sets how close to the left or right side an edge swipe has to start, and Edge Swipe, Status Bar Swipe, Top Swipe Down, Bottom Bar Swipe and Bottom Swipe Up set how far each kind of swipe goes before its trigger runs. Bottom Zone Height sets how close to the bottom a bottom swipe has to start, and Bottom Left Zone and Bottom Right Zone how much of the bottom edge the left and right Bottom Swipe Up zones take. Status Bar Left Zone and Status Bar Right Zone set how much of the status bar its left and right zones take, for taps, double taps, holds and swipes. Adjust on Screen draws every zone and distance at its real size over any app, with a handle to drag and - and + buttons for each. Changes apply at once, so a swipe trigger can be tried against the zones as drawn; Hide tucks it into a small button at the side. While it's open, iOS's edge gestures are held back (on a phone without a Home button, two swipes up still go Home) and the status bar is hidden, and triggers pause while a handle is dragged. Longer distances and smaller zones leave more room for the Home swipe and other tweaks' gestures. Each default is the size the triggers always used (#189).
- **Long Press App Icon trigger**: New Trigger > Apps adds Long Press App Icon, which fires when an app's icon is long pressed on the Home Screen. It takes one app or several, and the trigger is named after them, like "Long Press Safari, Notes". The icon still opens its normal Haptic Touch menu and can still be dragged, since the trigger only watches. In the configuration it is `app_hold_<bundleId>`, with the other apps of a multi-app trigger in its `apps` list.
- **Developer Mode: annotate the screen and send it to an editor**: a new Developer action freezes a screenshot, lets you mark it up and add a note by typing or dictating, then sends the picture and the note over SSH to OpenCode or Antigravity IDE on your computer. For OpenCode, Auto-Send hands it to OpenCode's local API and queues it in the active session, opening that session in a background tab so it is waiting when you switch to OpenCode without taking focus away from what you are doing, and with Auto-Send off it activates OpenCode and pastes into the composer. For Antigravity IDE, it opens the project folder if set, focuses the Agent chat panel, pastes the screenshot and note, and submits when Auto-Send is on. Set the computer, the editor and an optional project folder in the action. The note box grows to nearly half the screen so long notes stay readable, and a Pause Music switch pauses whatever the phone is playing, plus Music or Spotify on the Mac, while the overlay is open and resumes it after sending or cancelling. It stays out of the action list and the Web UI until Developer Mode is turned on in Settings > Advanced Settings > Developer, and `dev-annotate {"..."}` runs it from scripts.
- **Airplane Mode triggers**: New Trigger > Device State adds Airplane Mode On and Airplane Mode Off, firing whenever Airplane Mode flips on or off from Control Center, Settings, Shortcuts, or `rc airplane`.
- **Apple Watch actions**: Theater Mode, Silent Mode, Wake on Wrist Raise, Water Lock and Always On are under Device Controls, each set, cleared or toggled through the Watch's own intents. `watch theater|silent|wake|water|alwayson [on|off|toggle]` does the same from scripts, the Web UI and the CLI.
- **Apple Watch face action**: a Watch Face action switches the Watch to a face picked by name or UUID, or steps to the next or previous face. `watch face <name|uuid|next|prev|status|list>` does the same from scripts.
- **Apple Watch triggers**: Watch Connected, Watch Disconnected and Watch Face Changed, the last for any face or a chosen one, so a sequence can run as the Watch comes and goes or as its face changes. `watch status` reports CONNECTED or NOT_CONNECTED.
- **Watch-only notifications**: the Notification action gains a Watch Only (Quiet iPhone) option, and `notify ... --watch-only` does the same from scripts, so the alert buzzes the wrist and leaves the iPhone dark.
- **Set Orientation action**: New Action > Device Controls > Set Orientation picks Portrait, Landscape Left, Landscape Right, Portrait Upside Down or Auto Rotate. The screen turns straight away and holds only while rotation lock is on; with lock off the phone takes over again as soon as it moves. Auto Rotate releases the hold. `orientation set <mode>` does the same in scripts, the Web UI and the CLI.
- **Physical orientation triggers**: New Trigger > Physical Orientation adds Portrait Up, Landscape Left, Landscape Right or Portrait Upside Down, each its own trigger. They read the accelerometer, so they fire for the way the phone is actually held, even with orientation lock on and whichever app is in front. Face up and face down are ignored, and a quick tilt and back fires nothing. The existing Rotated to Landscape / Portrait triggers are unchanged and still follow the screen, so the two are listed separately.
- **Test Kit passcode Forever**: the Keep For row now has a Forever choice. A passcode set with it never expires by time and survives a respring and a restart, until it is forgotten, replaced, or fails an unlock. After a reboot it is available once the phone has been unlocked, since the Keychain cannot be read before that. The 30 minute to 8 hour choices behave as before, and a passcode that doesn't unlock is still forgotten after one try.
- **MCP server: state, triggers and debugging tools**: the local `tools/rc-mcp` server now has an offline index of every command (`rc_help`), a one-call state read (`rc_state`), full trigger control (`rc_trigger`: list, inspect, run, stop, create, edit, enable, delete), config read and write with a backup and read-back (`rc_config`), sequence validation (`rc_sequence`), and `remotecompanion://` navigation (`rc_deeplink`). Debugging covers the app log, running and recent runs, files, screenshots, the Test Kit (probe, journal, mark, suites, reports, snapshot, restore) and add-ons (validate, parse, trace, reload).
- **Native Apple Timer action, UI & CLI**: added **Timer...** under Device Controls (and `timer` in CLI/scripting/WebUI) using `MobileTimer.framework` so timers run as real Apple Clock timers—syncing with Lock Screen, Control Center, and vibrating your Apple Watch where you can stop or dismiss them. Supports start durations (`20m`, `1h30m`, `45s`, `20:00`, seconds, or `{variable}`), `pause`, `resume`, `stop`, `status`, and optional `--label` naming on iOS 17+.
- **Copy Text on Screen**: two actions and CLI commands that read drawn text anywhere on the screen with Apple's text recognition and copy it to the clipboard. **Copy Text on Screen** (`screen copy rect [SECONDS]`, default 20 s, at most 120) captures the screen first and lets you drag a rectangle over text with one finger to copy the lines it touches (falling back to cropping and enlarging small text); tapping cancels without changing the clipboard. **Copy All Text on Screen** (`screen copy`) copies every line on the screen at once, and both return the copied text.
- **Control Center Button trigger**: New Trigger > Control Center Button makes a button for Control Center with a name, an SF Symbol icon and its own action sequence; tapping it runs the actions. Buttons appear dynamically in Settings > Control Center under their RemoteCompanion name as you create them (and disappear when deleted), with no 4-button limit. Needs CCSupport and iOS 17 or earlier.
- **Real touches for gesture commands**: `gesture tap`, `hold`, `swipe`, `drag`, `swipe2`, `pinch` and `rotate` move the touchscreen itself, so apps receive them like a finger, where the older `tap`, `hold` and `swipe` commands do not always reach them and stay as they are. Points are screen points as the screen is turned, a touch that starts on an edge still starts the home or back gesture, and a still finger keeps reporting so long presses register. After a reboot, touch the screen once before the first touch command (#157).
- **Screenshot command**: `screen capture [PATH] [SCALE] [QUALITY]` writes a JPEG of the screen, half size in points unless told otherwise, with `grid` for labelled lines to read positions off the picture. `screen settle [SECONDS]` waits until the screen stops changing, for actions that run after a page slides in or an app opens. `screen` and `gesture` are privileged commands, so they need the API token when they arrive over the network (#157).
- **Tap Text on Screen and Wait for Text**: actions that read the screen with Apple's text recognition, so any text that is drawn counts, in any app, then tap it where it shows or wait until it appears. Matching ignores case and takes the same text first, then a line starting with it, then one containing it. `screen tap`, `screen wait`, `screen find` and `screen ocr` do the same from the CLI, and the new `rc-ocr` tool reads the screen on iOS 15 where SpringBoard's own careful read fails (#158).
- **Text on Screen condition**: in If and Wait Until, true while the text shows anywhere on the screen (#158).
- **MCP server for assistants**: `tools/rc-mcp` is one Python file that lets an MCP client look at the screen, tap, swipe, type and run any RC command over SSH. Nothing is installed on the phone (#159).
- **Compact New Trigger menu**: Settings > Advanced Settings > Layout has a New Trigger row, List or Compact. Compact shows the trigger types as tiles with the icons their triggers use, the same category bar as Triggers, and a check on types already added; a search stays within the picked category. Choosing a search result now opens its setup screen instead of dropping the tap (#146).
- **Banner categories**: Settings > Banners now has the same category bar as Select Action, with All, Enabled and a chip per category. A category chip shows all of its actions whether checked or not, Enabled shows only the checked ones, and each chip has its category icon; the bar hides while scrolling down (#156).
- **Standard iOS notifications**: `notify` now posts a real notification as the RemoteCompanion app, with a banner, a sound and an entry in Notification Center, whether or not the app is running. The Notification action gets an editor for the title, message, a symbol or app icon, Time Sensitive, Remove After, up to four buttons, and Wait for Response, whose answer becomes `{notify_response}`. Notification Tap triggers run from a tap or a button, and `notify clear` removes them (#153).
- **Action Sequence Edited trigger**: fires when any trigger's action sequence changes, including this trigger's own, from the app or the Web UI. Add, remove, reorder or edit an action and it runs, with an optional debounce (15 seconds by default, Off, 5, 10, 30 seconds, 1, 2 or 5 minutes) that waits until the edits stop so a run of changes runs the sequence once.
- **Undo and Redo for action sequences**: changing a sequence puts an Undo button left of Play, and undoing brings a Redo button back beside it. A mistaken add, delete, move, paste, cut or Clear All can be stepped back and redone, up to 50 steps.
- **SSH host connection test**: the New SSH Host and Edit SSH Host screens gain a Test button. It saves the host, runs a quick command over the saved settings and reports Connected or the exact failure.

### Changed
- **Switch actions in trigger summaries**: a trigger that runs a toggle now reads as the switch's name and the state it moved to, such as "Silent Mode On", instead of the raw command.
- **Nested cards, Copy, Paste and Cut**: a nested If or Repeat now indents its rows' cards to the nesting line instead of leaving every card the same width. Swiping a row to the right offers Copy, Paste and Cut alongside the existing Delete swipe, and an empty sequence shows a paste button left of Play when an action is copied.
- **New Trigger menu: one Device State section**: Battery Level, Focus and Control Center Button now sit under Device State with the lock, power and other device-state triggers, instead of a separate Device section.
- **Action summaries without brackets**: SSH and Remote rows show the computer or client name plainly, like "SSH Mac Mini: ..." and "Remote iPad: ...", instead of putting it in square brackets.
- **Set Variable tile selection**: the chosen kind in the Set Variable and Variable condition editors, in the app and the Web UI, is shown by its blue icon, title and border; the blue fill behind the tile is gone.
- **Watch features hide without the Watch app**: the Watch actions and triggers only appear on iPhones with the Apple Watch app installed, so a phone that has none does not show rows that cannot work.
- **Timer editor redesign**: the Timer screen now opens on its own look instead of a stock settings table. A large duration readout sits at the top, the action is a row of pills, and the hour, minute and second wheels run straight into the duration expression field, all drawn with the same panels, borders and accent as the rest of the app.
- **MCP server: one gesture tool**: tap, hold, swipe, drag, two-finger swipe and pinch are now one `gesture` tool with a `kind`, so the server lists 21 tools instead of 26 and sends about 650 fewer tokens of tool schemas.
- **Clear Notifications action and CLI**: replaced **Clear RC Notifications** with **Clear Notifications**, letting you target Any App or specific apps (including RemoteCompanion) and add or paste as many case-insensitive text filters as you want. `rc clear notification` (and `rc notify clear`) now accepts `--all`, `--app`, inline filter strings, and line-by-line `.txt` files.
- **Tighter bar gesture zones**: the status bar and bottom bar gesture areas now cover 25pt from the edge instead of 50pt, so a touch has to land closer to the bar. Two-finger slides keep their wider 75pt landing zone.
- **Readable Home Assistant toasts**: an HA action now names what changed, like "Bedroom Occupancy On" or "Living Room Lamp Off", instead of showing the raw service call like `input_boolean.turn_on`. It uses the entity's own name from Home Assistant and falls back to the entity ID made readable.
- **Home Assistant actions read plainly**: an HA action in the sequence shows a house icon and a plain name, like "Bedroom Occupancy On", instead of a lightbulb and "HA Turn On: Bedroom Occupancy". Toggles read "Toggle Bedroom Occupancy", and the Web UI shows the same names.
- **Shorter action names**: a Keyboard Maestro row shows the macro's own name without the "KM:" prefix, and the AudioHandoff action reads "Automatic Switching" instead of a longer label that was cut off in the row. The Web UI matches.
- **Stepper Delay editor**: the Delay action now opens a big readout with half-second minus and plus buttons and an Exact row for typing a time or inserting a variable, instead of the plain field row. Repeat, time limit and level settings keep the plain number panel.
- **Inline value editing in the action sequence**: tapping a Delay, Volume, Ringer Volume or Brightness row now expands it in place with a stepper card (half steps for Delay, whole numbers for the rest) and an Exact field for typing a value or inserting a variable, instead of opening a sheet. A toggle row opens its choices the same way, saving each tap, and a Toast row opens its message field. The value shows as a chip on the row, with a caret instead of a chevron, while the other rows dim. Other actions keep their editors. The sequence restyles to the prototype's look and feel: every row stands alone as its own rounded card with a breath between rows, its icon in a rounded tile, the row's editor fading in as the card grows and folding back the same way, with a light haptic as it opens.

### Fixed
- **Flashlight with Siri and Control Center**: the flashlight actions, `rc flashlight`, the Flashlight condition and its banner now use iOS's own flashlight, the one Siri and Control Center use. A light turned on with Siri or Control Center now reads as on, and Toggle Flashlight turns it off instead of flashing it off and back on. A light turned on by RemoteCompanion can be turned off from Siri or Control Center again. `flashlight status` no longer turns the light off, and `torch off` works.
- **Swipe triggers getting in the way of other gestures** (#189): holding lists still during a swipe trigger no longer turns off iOS's system gesture window, so a swipe up to close an app that drifts sideways no longer gets cancelled while Bottom Bar Swipe Left or Right is on, and other tweaks' screen-edge gestures keep working. The left and right edge triggers now fire only on swipes that go clearly up or down along the edge, and a swipe in from the edge (a launcher tweak, an app's back swipe) is left to whoever wants it.
- **SSH tools come with the package**: RemoteCompanion now depends on `openssh-client` and `sshpass`, so SSH actions and Developer Mode annotation sending work right after installing instead of failing with `sshpass: not found`. Existing installs pick both up on the next upgrade.
- **Dictation in the annotation overlay**: the dictation helper now carries the prerecorded dictation entitlement, so speech recognition is allowed to run behind the overlay and the note box no longer says Mic unavailable.
- **Home Assistant call actions read plainly**: an action saved as `ha call automation.trigger automation.pause_one_hour` now reads "Trigger Pause One Hour" in the app and the Web UI instead of "HA Call automation.trigger: Pause One Hour". Scripts read "Run …", scenes "Activate …", and other services show the entity name with the action after it.
- **Touch ID triggers stay quiet while iOS asks for a fingerprint**: a finger used to confirm an App Store purchase, sign in to an Apple ID, pay with Apple Pay or approve an app's password sheet no longer fires Touch ID Tap or Hold. The touch is tracked so its lift cannot fire after the prompt closes either.
- **Pause Music no longer starts playback**: the switch used to treat the pause as done even when nothing was playing, so closing the overlay sent play. It now checks first and only pauses and resumes audio that was actually running. Music that was already paused is left paused.
- **Notification actions read as just the notification**: a notification now saves as `notify "Hi"` instead of `notify "Hi" "" --tap 1a2b3c4d5e`, with no empty message and no tap ID until a Notification Tap trigger picks it. The Actions list shows the same `notify "Hi"`, so the tap ID and the other options no longer trail off the end of the row.
- **Wi-Fi off no longer runs the Wi-Fi Network disconnect trigger**: turning the radio off with `wifi off` or `wifi toggle` is the command itself, not the network going away, so `wifi_disconnect_<SSID>` is skipped for a few seconds afterwards. An action that turned Wi-Fi off could otherwise be undone by that trigger's own actions a second later.
- **Cards keep their portrait width after rotating**: the rounded card behind action rows and trigger rows is now redrawn to the row's real width, so in landscape it reaches the normal right margin instead of stopping halfway across the screen. The Trigger and Action Sequence screens both use the same card view.
- **Notifications ask for permission on first launch**: the app now requests notification permission when it opens instead of only inside the notification action editor, so a fresh install can post Notification actions and `rc notify` straight away.
- **Clear Notifications with a full `.txt` list**: `rc clear notification FILE.txt` sends the command in one write, so a long list like the 66-line `CleanNotifications.txt` is no longer cut at 1 KB and silently ignored.
- **Backup privacy warning**: the README Backup section, the app's export confirmation, and the Web UI export toast now say the configuration file may contain saved credentials and should be kept private.
- **Imported Keyboard Maestro actions show their macro names**: importing a configuration now merges the saved macro name map, so a `km trigger <uuid>` action reads as "KM: Macro Name" instead of a bare UUID on the other device.
- **The API token covers file reads and REST calls into the phone**: `read file` and `http-request` now need the token when they arrive from another device, like `root` and `exec`. A REST API Call to the phone's own address is no longer treated as a trusted local request, and the Web UI reads an origin as an address instead of matching text, so a public name like `10.example.com` no longer counts as local. The Keyboard Maestro password is masked in the config like the other secrets.
- **Backups hold what restore needs and nothing that can grant root**: a backup now keeps add-on icon images and the switched-off add-ons list, and leaves out the add-on catalog and the Run as Root list, so importing a file from somewhere else cannot turn on Run as Root. A restore writes only the files a backup holds, and add-ons go to the jailbreak's own folder even when it does not exist yet.
- **HTTPS certificates are checked**: REST API Call and Remote RC refuse an invalid certificate, and a request to a home server with a self-signed one can add `"insecure": true` to allow it.

## [4.5.0] - 2026-11-11

### Added
- **Add-ons**: another tweak or app can add actions, conditions, banners and triggers with one JSON file in `/var/jb/Library/RemoteCompanion/AddOns` on rootless or `/Library/RemoteCompanion/AddOns` on rootful. Files are checked as they load, `addons validate <file>` gives the same answer, and Settings > Add-ons shows what loaded, what is not installed, and what failed and why. An action can post a notification, read or write a preference, run a program, open a URL or run another RC command, with its options shown inline in the picker. Running a program as root stays off until it is turned on for that add-on (#129, #130, #131, #132, #133).
- **Full backup and restore**: Settings > Backup > Export Configuration now writes one file with everything on the device, including integrations, SSH hosts, tokens, add-ons, gestures, notification filters, variables and the app blacklist. Import Configuration puts it back on a new device exactly as it was, and still accepts older configuration files. `rc export [path]` and `rc import <path>` do the same from a terminal.
- **Triggers only when added**: the Triggers screen now starts empty and lists only the triggers you add. Every built-in trigger moved into the + menu, including volume, power, status bar, edge and bottom bar gestures, multi-finger slides, Home/Touch ID, ringer, motion, device state, media, calls and Apple Watch, so the list stays short instead of showing dozens of unused rows. A trigger added from the menu starts enabled, so it works as soon as it has an action.
- **First-trigger onboarding**: with nothing added, the app shows a friendly invitation and a hand-drawn arrow curving up to the + button, plus an Add a Trigger button. The Web UI has the same empty state and add menu.
- **Remote RC actions**: Settings > Integrations > Remote RC Clients stores another device's address and Web UI port (8080 by default) plus an optional API token. A new Remote RC action runs regular RC commands on that device over its Web UI, with no SSH needed. Creating one opens the normal action list filtered for the remote, so play, lock, volume, shortcuts and the rest are picked and parameterized the same way as local actions.
- **Remote actions edit like local actions**: a remote Mute action shows the same blue Toggle suffix and opens the same state picker, and every parameter editor (volume, delay, shortcuts, Home Assistant, Keyboard Maestro, MQTT, toast, SSH and the rest) works on the remote command exactly as it does locally, while keeping the target client. The long-press menu has Remote Client... to change the device.
- **`rc pull-backup`**: copies the newest IAmLazy backup from the phone to a folder on the Mac and prints its path. A file that is already there is left alone, and a destination on an unmounted drive is refused instead of being created on the boot disk, so a scheduled macro can fetch it safely.
- **Duplicate actions**: the long-press action menu can duplicate a row in place, and the Web UI's right-click menu has the same. If and Repeat blocks, including their Else branches, duplicate whole so a block is never split.

### Changed
- **Built-in triggers can be deleted**: removing a button or gesture trigger puts it back in the + menu, just like a tag, network, app or schedule trigger. The list never shows a trigger that was not added.
- **Integrations fold into their own lists**: Snapper and SneakyCam show as one row each in Select Action > Integrations with a chevron, opening just their actions, so the section stays short. Search still finds every action directly, and Settings > Banners keeps the full flat list.
- **Variables icon**: the Variables row uses an orange italic x, in the style of Shortcuts' variable glyph. Set Variable actions use the same x in the normal action icon color.
- **Terminal command editor**: creating or editing an `exec` or `root` action now uses the same Settings-style screen as the SSH command editor, with the root switch in its own section above the monospaced command field.
- **Home Assistant actions edit like the entity picker**: tapping an existing HA action in the app, or clicking one in the Web UI, shows its Toggle, Turn On and Turn Off choices with the current one ticked, plus Change Entity. Raw and custom commands keep an Edit Command option instead of being overwritten.
- **REST API Call editor**: the app's editor uses one-line hints instead of long footer paragraphs and shorter header and body fields, so the whole request fits without the dead space.
- **Run strip waits for slow runs**: a sequence that finishes in under half a second no longer flashes the green strip at the top of the actions screen. Once it appears it stays for at least a second, so a quick run reads as nothing instead of a blink.
- **Switched-off integrations show dimmed**: a trigger or action that needs MQTT, Home Assistant or Keyboard Maestro stays in its list and stays editable while that integration is off. The row is dimmed and marked "MQTT off" or "Home Assistant off" in the app and the Web UI, so it is clear why it does nothing; turning the integration back on restores the normal look.

### Fixed
- **Home Button action is instant**: on a device with a Home button it now runs the handler a real Home press ends in, instead of injecting a press that SpringBoard then sits on for about a third of a second, so the Home Screen starts moving as soon as the action runs. Phones without a Home button keep the injected press.
- **Trigger name after editing a schedule**: the trigger's screen updates its title as soon as a new time or days are saved, instead of showing the old name until you go back and open it again (#145).
- **Test Kit on iOS 26**: Spotlight and the Today view are found and closed through the home screen controller, so a step starts on the right screen. Test Kit only, no user-facing change (#151).
- **Two-finger and Bluetooth trigger icons**: each two-finger slide has its own drawing instead of the same generic hand, in the app and the Web UI, and Bluetooth Device triggers show a drawn Bluetooth logo instead of a lightning bolt (#154).
- **MQTT Topic in the + menu**: the entry only appears once MQTT is enabled in Settings > Integrations, so an editor that cannot publish is no longer offered. A topic added earlier stays in the trigger list when MQTT is turned off.
- **Add-on programs run again**: every add-on `exec` step and exec condition failed with "stopped or killed" on rootless, because the runner waited on its output pipes with `poll()`, which SpringBoard's sandbox refuses with `EPERM`. The pipes are read without `poll()` now, so `exec` steps and exec conditions work, including the Uptime add-on.

## [4.4.0] - 2026-11-06

### Added
- **REST API Call action**: a new action that calls any http:// or https:// URL with the method, headers and body you choose. It is empty by default, so it can hit a webhook, a local service, or this iPhone's own `/api/command` endpoint. Requests run in the background and the reply is written to the log. In the app, pick **REST API Call...** under Integrations to edit it; in the Web UI it is in the same section. Also available as the `http-request` command for scripts and imports.
- **Compact layout**: Triggers, Select Action and Settings > Banners can each show a grid of tiles instead of a list, chosen in Advanced Settings > Layout. List stays the default. Trigger tiles are cards with the icon beside the name, with Triggers per Row at 2, 3 or 4, an optional Compact Sections mode that puts every trigger in one grid, and a 1 to 3 line category bar. Edit adds a star (favorite) and a minus (delete, asked first) to each tile, and favorites can be dragged to reorder. Select Action and Banners tiles show an icon over the name, with a small chevron for actions that open another screen, and enabled banners tinted and checked (#110).
- **Trigger icons and names**: button and gesture triggers are drawn as a tiny phone with the pressed button, or the touched part of the screen, marked and the outcome in the middle (2x, a clock for a hold, + for two buttons). App Launch and App Exit show the app's icon with a green check or red x. Category chips and section titles each have an icon, and created triggers (NFC tags, networks and devices) get theirs too. "Screen Gestures" now reads "Status Bar" (#110).
- **Trigger search**: the New Trigger screen has a search field that filters as you type by trigger name, section, detail and keywords, ignoring case and punctuation, so "wifi" finds Wi-Fi Network and "applaunch" finds App Launch. Sections with no matches drop out, an empty result says "No Triggers Found", and choosing a result closes search before the setup screen opens.
- **Gesture Recorder**: Settings > Gestures records a mix of taps, swipes and scrolls, then names the recording and plays it back. Play Gesture runs a recording at 0.5x to 3x, or the latest one; Record Gesture starts and stops recording from a trigger. Each gesture can be trimmed, re-recorded, replaced, renamed, exported and imported, with Show Touches and Stop on Touch options (#120).
- **App Quick Action**: choose an app in the icon or search picker, then one of its registered shortcuts, read live from SpringBoard's application model so the Home Screen menu no longer has to be opened first. Same-type shortcuts with different payloads are told apart, and unavailable or changed shortcuts are reported instead of running stale data (#126).
- **Excluded Apps**: Settings > Advanced Settings > Options lists every trigger that has actions, grouped and ordered like the Triggers page and searchable. Each row shows its action sequence and the apps where that trigger should not fire, and the list follows the Wrap Long Names setting (#126).
- **Rotation triggers**: Rotated to Landscape and Rotated to Portrait fire when the screen finishes rotating, after a half-second settle so a quick turn and back does nothing. They follow the screen, so rotation lock or a portrait-only app fires nothing (#111).
- **Find My Sound trigger**: runs when Play Sound is sent to the phone from Find My or iCloud.com. Keep Default Action is on by default and the sound plays as usual; switched off, the ping is silent, with no sound, vibration, flash or alert. Pings sent to AirPods don't count (#112).
- **Call triggers**: Incoming Call, Call Started and Call Ended, for Phone, FaceTime and other calling apps. They follow the phone as a whole, so a call relayed from another device on the account still fires each one once (#113).
- **Battery Level trigger**: fires once when the battery drops to, or rises to, a chosen level from 1 to 100% (#114).
- **Focus triggers**: run when a chosen Focus, or any Focus, turns on or off, including switches straight from one Focus to another (#115).
- **Copy and paste actions**: Select Actions in a trigger's ••• menu highlights actions to copy or delete together, and Paste adds them to any trigger. An If block brings its whole block along, and the clipboard survives closing the app (#116).
- **Loops and waits**: Repeat runs a block up to 1,000 times, Repeat While repeats while a condition holds, Exit Repeat leaves the loop, and Wait Until waits for a condition with a time limit (60 seconds unless set, up to a day) and then carries on either way. Blocks nest with If blocks in either order, `{round}` inside a loop becomes the round number, and each round takes at least 0.1 seconds so a loop with no delay cannot lock up SpringBoard. Adding a loop switches the trigger to Restart when triggered again, and deleting a block with actions asks whether to keep or delete them (#104).
- **Running page and Run History**: Settings > Diagnostics > Running lists the triggers running now with the step, loop round and length, plus Stop for each run or Stop All, and tapping a run opens its actions read-only with the current action highlighted. Run History in a trigger's ••• menu and Recent on the Running page keep each run's time, length and result, replay the actions as they were, and show what happened at each If, loop and Wait Until. Keep sets 0, 5, 10, 25 or 50 runs per trigger (10 by default), and the Web UI has the same Running sheet with Stop and recent runs (#104).
- **Web UI light mode**: the Web UI now follows the system appearance. Every surface, card, dialog, log viewer and control has a light palette driven by `prefers-color-scheme`, and the dark theme is unchanged.
- **Toasts on the lock screen**: toasts now show over the lit lock screen instead of behind it. With the screen off they wait and show one after another on the next wake (up to three, dropped after 30 minutes), or turn the screen on right away with the new Advanced Settings > Banners > Wake Screen switch, off by default, while the phone stays locked (#117).
- **Only Unlock Out of Pocket**: Settings > Advanced Settings > Options (and the Web UI's Advanced panel) has an off-by-default toggle that makes Unlock Device, `rc unlock` and lock toggle skip unlocking while the proximity sensor is covered, such as in a pocket. The check turns the sensor on briefly and blocks if it cannot confirm the phone is clear.
- **Variables**: the Set Variable action saves a value, changes it with math or an RC command, or keeps it for one run only. `{name}` in action text becomes its value, a Variable condition compares it, and Settings > Advanced Settings > Variables lists saved values. The number, time, command and Toast editors have a + menu to insert one (#108).
- **Two-finger slides**: the bottom bar and the status bar now recognize a two-finger slide up or slide down as their own triggers (`trigger_bottom_two_finger_swipe_up` and `trigger_statusbar_two_finger_swipe_down`), with distance-based firing, a widened landing zone, Control Center suppression mid-gesture, and a Lock Scrolling During Gestures toggle (off by default) that keeps lists still while gesturing.
- **SSH host editor**: adding or editing a host now opens a proper Settings-style screen (Server details plus a Password / Private Key picker) instead of a cramped popup. The password field is masked with a show/hide eye button and never displays the saved password: leave it blank to keep the current one.
- **SSH command editor**: creating or editing an `ssh-run` action now shows a host picker plus a full command editor, instead of a one-line popup with the raw `ssh-run <id> ...` string.
- **API token gating for `/api/command`**: `root`, `sudo`, `exec`, `var`, unlocks with a passcode (`unlock <pin>`, `lock-toggle <pin>`, `unlock-passcode`), and TestKit test runs require an API token when called from the network. Unauthenticated callers from the local network receive a 403 Forbidden response for privileged actions, while safe commands (`lock`, bare `unlock` with no passcode, `volume`, `media`, etc.) remain accessible. Local IPC calls over `/var/mobile/Documents/rc.sock` bypass auth. Tokens can be provided via HTTP headers (`Authorization: Bearer <TOKEN>` or `X-API-Key: <TOKEN>`), query parameters (`?token=<TOKEN>` or `?key=<TOKEN>`), or a JSON body. Settings > Web UI > Access generates and copies tokens, `rc webui token` does the same from the CLI, and the Web UI dashboard prompts for a token and caches it in localStorage.
- **Run Action in the action menu**: the long-press action menu has a "Run Action" option at the top that runs just the highlighted action via `RCServerClient executeCommand:`, matching the Web UI's "Run Action Now". It is hidden for non-executable If/Else structural rows.
- **Per-trigger toast toggle**: the trigger options menu (`...`) has a Toast Notifications toggle in both the iOS app and the Web UI, on by default. Unchecked, all HUD toasts, action banners and integration notifications from that trigger's actions are suppressed.
- **Per-trigger haptics toggle**: the trigger actions menu (`...`) has a Haptic Feedback toggle in both the iOS app and the Web UI, with sensible defaults (tactile buttons, screen gestures and NFC tags enabled; background event and app triggers disabled) and opt-in vibration on event triggers.
- **Auto-Lock (Display Sleep)**: renamed Auto-Lock to "Auto-Lock (Display Sleep)" with search keywords (`display`, `sleep`, `timeout`, `time off`, `screen`), added "Never (Off)" to the duration selector, and added `rc display sleep [duration]` and `rc display time off`.
- **Saved passcode in the Keychain**: Unlock Device and Lock Toggle can keep their passcode in the device-only Keychain instead of the action itself, so it no longer sits in the config file, backups or exports. The action just says `unlock saved`, one passcode serves both, and the editor offers Use Saved Passcode, Ask for Passcode and Forget. A passcode saved in an old config is moved over on the next app launch when every action shares it; different passcodes are left alone. A wrong saved passcode is forgotten after one try, and the passcode never appears in the log or any reply.
- **CLI help**: `rc help`, `rc -h` and `rc --help` print the full command reference grouped by area, and `rc help <word>` narrows it to matching commands. Running `rc` with no arguments now points at it instead of the old partial list.

### Changed
- **Stop Trigger picks from a list**: adding or editing a Stop Trigger action now opens a list styled like the Triggers screen, with each trigger's icon, the same sections and order, a search field, and the current trigger ticked, instead of one long action sheet (#106).
- **Action reordering rebuilt**: the action list now uses its own drag, with a floating copy of the row or whole block, a landing line indented to the depth it will sit at, edge scrolling, and only drop points that keep blocks whole. This fixes the empty dragged row on iOS 14, the missing drag handles, and the drop position depending on where the finger was on the row (#104).

### Security
- **Hardened `ssh-run`**: the remote command, user@host and key path are now POSIX single-quoted, so `$(...)` and backticks are evaluated only on the remote host and never on the phone. Passwords are passed through `sshpass -e` (the `SSHPASS` environment variable) instead of `-p`, so they no longer appear in `ps`. Host and username starting with `-` or containing spaces are rejected to block ssh option injection.
- **Single-quoted SSH action variables**: variable replacements in `ssh-run` commands are now safely POSIX single-quoted alongside shell actions, preventing command injection on remote targets when expanding dynamic trigger variables.
- **`rc-root` caller check**: the setuid helper now runs shell commands and touch injection only when its parent process is SpringBoard (where RemoteCommand spawns it). Other apps, tweaks, or scripts running as `mobile` that call `rc-root <command>` directly are refused instead of getting root. Root actions, `rc -r`, and touch injection (`rc-root iohid …`) work as before. Settings > Advanced Settings > Security > Allow Direct Root Helper Calls switches the check off for scripts, terminals and other tools; it is off by default. Note: the toggle lives in the shared config file, so treat it as convenience, not a boundary against other local mobile processes.
- **Test Kit unlocks only from the phone**: `POST /api/testkit/unlock` now refuses requests from the network, so someone on the same Wi-Fi can no longer unlock the phone while a Test Kit passcode is set; `rc-client "testkit unlock"` on the phone still works. The passcode also survives a respring (still forgotten after 30 minutes, a failed unlock, or a restart) and is kept in the device-only Keychain (#124).
- **Privileged trigger gating**: triggers containing privileged actions (`root`, `sudo`, `exec`, or TestKit actions) invoked via `/api/trigger/<key>` now require an API token when called from the network, preventing unauthenticated remote execution of sensitive actions via pre-configured triggers.
- **Web UI access from other devices**: unlocking with a passcode or the saved passcode (`unlock`, `lock-toggle` with a passcode, `unlock-passcode`) now needs the API token from another device, like `root` and `exec`. A Web UI save from another device can no longer add or change a trigger holding such a command without the token, so a trigger cannot run one later on its own. With no token set, protected settings and those actions change only on the iPhone, so nobody on the network can set a token of their own. The same goes for `trigger NAME` when that trigger, or one it runs, holds such a command, including commands inside If and Repeat blocks. Passcodes in Unlock Device and Lock Toggle actions are hidden from other devices without the token and from run records, and come back unchanged when the Web UI saves the config. `var` commands also need the token from another device, and a variable in a Terminal command is quoted for where it sits, so a value inside "..." or $(...) can no longer run as a command.
- **Secret masking in config API**: `GET /api/config` masks `webUIApiToken`, `haToken`, `mqttPassword`, and SSH host passwords as `••••••••` for unauthenticated remote callers. `POST /api/config` requires a valid API token when configured, and preserves masked credentials so existing secrets are not overwritten on save.
- **Origin-based CORS validation**: cross-origin requests from public websites to the Web UI API are rejected with 403 Forbidden. Permitted origins are restricted to localhost, loopback addresses (`127.0.0.1`, `::1`), `.local` mDNS domains, and RFC 1918 private IPv4 subnets (`10.0.0.0/8`, `172.16.0.0/12`, `192.168.0.0/16`).
- **Configuration file permissions**: `save_trigger_config()` now creates and updates `/var/mobile/Documents/rc_triggers.plist` with `0600` permissions (read/write by owner only), preventing unprivileged local mobile processes from inspecting stored tokens and secrets.

### Fixed
- **Two-finger slides kept pulling the panels**: with Two-Finger Top Slide Down set up, the slide also opened Notification Center or Control Center and a pull that had already started stayed half open; both now stay shut, a pull in progress closes again, and the fingers may start at different heights. With Two-Finger Bottom Slide Up set up, the one-finger swipe up to go home or open the App Switcher works again and only two fingers are held back.
- **Long trigger names cut off in compact tiles**: compact tiles now use up to three lines for the name and shrink slightly less, so long trigger and action names show in full.
- **Web UI switched off**: the variable names and status answers the Web UI's editors read are no longer served once the Web UI is off, like the rest of its pages. Another device without the API token gets only the variable names, not their values.
- **Else without End If**: a true If whose Else had lost its End If ran the Else's actions too. The run now stops there, as a false If without an End If already did.
- **Gesture export**: `gesture export` writes only into /tmp, /var/tmp or /var/mobile/tmp, following links in the path before checking it, so a link placed there can't send the file elsewhere.
- **Web UI escaping**: the Web UI uses one HTML escaping function everywhere; the second one did not escape quotes and showed 0 as nothing.
- **Web UI asked for the token on every edit**: creating a trigger or adding an action no longer asks for the API token on every save. The token is still required when a save changes protected settings such as the token itself, Web UI access and trusted networks, the root helper, or saved credentials.
- **Control Center on iOS 18**: later iOS 18 releases dropped the single Control Center controller RC used, so the action and `rc control-center` did nothing. They now open it through `SBControlCenterCoordinator` (#148).
- **App Switcher on iOS 18 and 26**: the old toggle method is gone on iOS 18, so the action and `rc switcher` failed. They now use the main screen's switcher controller, and iOS 17 keeps the old call (#149).
- **Quick Shortcuts and Camera modes on iOS 26**: a Quick Shortcut now runs through the class iOS 26 moved it to, and a Camera action with a mode or lens applies it now that the mode method has a new name. The two fallbacks behind it were also wrong and are fixed (#150).
- **Lua objc_call with arguments**: arguments are kept alive until the call finishes, so a string, number or boolean argument no longer crashes SpringBoard. Float arguments arrive at their real size, and float, double and unsigned returns come back correctly (#144).
- **Center Bottom Swipe Up blocked Control Center**: with only the center zone set up, swiping up from the bottom-right corner no longer opens Control Center because the touch was counted as a bottom gesture for every zone. A touch now counts only when its own zone has actions.
- **SSH banner toggle never fired**: ticking SSH in Settings > Banners saved the picker's internal id as the match pattern, so no real `ssh-run` command could match it. It now matches the `ssh-run ` prefix, so enabled SSH actions banner like everything else (re-tick SSH once to pick up the fix).
- **SSH action editor stranded on Save**: creating an SSH action via + left you on the picker instead of returning to the actions list like other editors. Save now dismisses both and lands back on the actions sequence.
- **Top-button Touch ID triggers died after lock**: on Touch ID power-button devices (iPad mini 6, iPad Air) the sensor sleeps with the screen, so triggers only worked while Settings was open. The tweak now holds a finger-detection assertion so the sensor stays awake (#99).
- **Terminal command hangs while waiting for a response**: `rc wifi off` (and toggle-to-off) now returns `WiFi Disabled` immediately and performs the actual shutoff 0.5s later, so a remote call over WiFi SSH gets its reply before the transport drops; redundant `wifi on`/`off` calls short-circuit with `Already ON/OFF` without touching the radio. Remote `rc` ssh also has a dead-connection bound so killing WiFi mid-session can't hang automations.
- **Lock tweaks only locked once per respring**: DoubleTapToLock, GetDown and similar tweaks that lock the phone in software stopped working after the first lock while a multi-click Power trigger was set up. Presses the hardware listener has not seen now go straight to iOS instead of being held back as a possible multi-click (#119).
- **Run strip and banner narrower than the action cards**: the green run strip and the "If triggered again while running" banner inset their margins twice and ended up 20pt narrower per side, and long step names were tail-truncated. They now share the cards' edges, and the step name wraps with the header growing as needed (#125).
- **Action list fixes**: a second tap while the action list was closing no longer adds the action twice, and reused rows no longer keep another row's font, such as a Terminal Command's monospace, after scrolling or pasting (#104).
- **Trigger options retrigger mode presentation**: Present "When Triggered Again" as a clean row with current mode subtitle in the trigger options menu (`...`) that opens a native action sheet dropdown on tap, eliminating iOS nested submenu bleed-through.
- **App pickers listed non-app bundles**: hidden system services that declare no icons, such as `AAUIViewService`, no longer appear in any select-app window. Hidden bundles that do have icons, like Apple TV Remote and Apple Media Services, are still listed.
- **Find My Sound missing from the Web UI**: the Keep Default Action toggle now appears for it, defaulting to On like the app.

### Upgrade Notes
- Root commands from scripts and terminals now need **Settings > Advanced Settings > Security > Allow Direct Root Helper Calls** turned on. Everything else works as before.
- SSH actions now send commands exactly as typed, and passwords no longer show up in the process list.
- Network clients that unlock with a passcode, set variables, or save triggers holding a privileged command now need the API token. Set one in Settings > Web UI > Access (`rc webui token`) and add it to those callers. Without a token, those changes can still be made on the iPhone itself.

## [4.1.0] - 2026-10-31

### Added
- **Web UI access control**: Settings > General > Access limits where the Web UI can be reached from — Any Network (default, as before), Trusted Networks (only while on listed Wi-Fi networks), or This iPhone Only. The check runs per-connection before any endpoint, so it covers `/api/*` too, and the phone itself can always connect. Also `rc webui access any|networks|local` and `rc webui wifi` (#105).
- **CarPlay triggers and condition**: new CarPlay Connected / Disconnected triggers plus a CarPlay connection condition; device/media triggers flattened in the New Trigger screen, Home Button section hidden on button-less phones (#67).
- **On-device test kit**: Settings > Diagnostics > Test Kit self-tests conditions, toggles, gestures, and button presses and produces a shareable report; also fixed a SpringBoard crash when saving config from the Web UI (#68).
- **Focus modes**: new Set Focus action (on/toggle/off) and Focus If condition on iOS 15+; Do Not Disturb actions/conditions now only affect the Do Not Disturb Focus (#80).
- **Shortcuts without SpringCuts**: shortcuts run in the background and appear in the picker with no SpringCuts install required; failures and unknown names are logged, and each shortcut action can optionally Run Silently (#94).
- **Retrigger options and Stop Trigger**: each trigger has a "When Triggered Again" option (Run Alongside / Restart / Ignore) so retriggering a delayed sequence restarts or skips it, plus a new Stop Trigger action to cancel another trigger's running sequence (#95).
- **Experimental NFC mode**: opt-in mode (iPhone XS+) using iOS's own background tag reader so Apple Pay, Express Transit, and car keys keep working; new NFC Scanner pause/resume/toggle action and dedicated NFC settings section (#98).
- **Ping iPhone triggers**: Ping iPhone and Ping iPhone (Hold) triggers so tapping or holding Ping on a paired Apple Watch runs custom actions (no Watch app or Wi-Fi needed); with no actions assigned the normal ping sound/flash still plays (#100).
- **Keep Default Action**: per-trigger option so button actions run alongside stock behavior (Siri, screenshot, Wallet, App Switcher, Accessibility Shortcut). Power Double-Tap with actions now blocks Wallet unless this is on (#101).
- **Home Button (Hold) and Home + Power triggers** on Home-button iPhones; replace Siri / screenshot-and-sleep by default or run alongside with Keep Default Action (#102).
- **Button Triggers action**: pause button triggers for 15 min / 1 hour / until resumed (event triggers like NFC and schedules keep working), with a pause banner and Resume button on the Triggers screen; plus an API so other tweaks can hook button events (#103).
- **Accessibility Shortcut action**: run the Accessibility Shortcut from any trigger; fixed triple-click firing both the shortcut and Power Double-Tap, and a bound Power/Home Triple Click now takes over the shortcut from iOS (#92).
- **Lock Toggle passcode support**: added optional passcode argument to lock toggle (`lock-toggle <pin>` / `lock toggle <pin>`), enabling automatic passcode unlocking when the device is locked, with dedicated configuration dialogs in the iOS action picker, action editor, and Web UI (#99).
- **Kill Current App action**: new `kill current` command (aliases `kill front`, `kill foreground`, `kill current app`, `kill front app`) force-closes the currently focused app, available in the iOS action picker, Web UI, and `rc` shell commands (#93).
- **Web UI Settings parity with iOS**: Settings root now mirrors iOS (General / Buttons / Integrations / Advanced Settings / Backup & Diagnostics) with dedicated sub-panels for Button Timing, Integrations (HA/KM/MQTT), Advanced (Banners/NFC/Logging), and Backup & Diagnostics.
- **Web UI Advanced Settings parity with iOS**: added the missing Experimental NFC toggle, NFC With Screen Off picker (with long-window confirmation), Wrap Long Names display preference, Lock Scrolling During Gestures toggle, and Banners/NFC footers to match `RCAdvancedSettingsViewController`.
- **Deep Linking URL Scheme & CLI Navigation**: added `remotecompanion://` URL scheme support and `rc nav <panel>` CLI command to jump directly into Settings, Integrations (Home Assistant, Keyboard Maestro, MQTT), New Trigger picker, or Triggers list from Siri Shortcuts, automation scripts, or terminal.

### Changed
- **Apple Watch triggers hidden until configured**: Ping iPhone / Ping iPhone (Hold) no longer sit empty in the main list. The Apple Watch section only appears once a Watch trigger has actions, and both triggers are now addable from the + menu (Device section) with swipe-to-delete.
- **Banners screen groups enabled first**: ticked actions show in an "Enabled" section at the top, moving instantly when toggled (#89).
- **Toast dialog simplified**: Web UI Toast editor now has labeled Title / Message (optional) / Icon (optional) fields, plain-word icon presets, and a slimmer live preview pill.
- **Settings reorganization**: slim root (General, Buttons, Integrations, Advanced Settings, Backup & Diagnostics) with button timing in Buttons, NFC/Banners/Wrap Long Names/Web UI/Logging in Advanced Settings, and Export/Import/Test Kit in Backup & Diagnostics.
- **Backup & Diagnostics dissolved into Settings root**: the sub-panel is gone on iOS and Web UI. Diagnostics (Test Kit on iOS, Device Diagnostics & Health on Web) is its own section, and Backup (Export/Import Configuration) sits at the bottom of the main Settings screen.
- **iOS 14 architecture docs clarified**: Clarified that RemoteCompanion ships fat `arm64 + arm64e` binaries with native `arm64e` (ABI v2) support on A12+ devices across iOS 14+, and `arm64` for A11 and older devices. `build.sh` enforces that packaged dylibs and helper tools retain both architectures so both modern and legacy devices remain supported.

### Fixed
- **Power Long Press put device to sleep on release**: releasing the side button after a Power Long Press trigger fired iOS's native single-press handler and slept the phone on non-Face ID devices (iPhone 8 / iOS 14). Suppressed the native sleep action when Power Long Press has executed (#109).
- **Long commands cut at 1KB**: the tweak read its local socket in one 1KB read, truncating long commands. It now keeps reading while more arrives (up to 256KB); `rc` piped input is also sent in full (#107).
- **Apple Pay/Wallet with NFC scanning on**: fixed Wallet showing "Updating Cards" for up to a minute by stepping the tag scan aside while Apple Pay or Wallet is on screen (#97).
- **Toast editor preview clipped message**: the live preview pill stayed at the stale single-line row height when a message was typed, squeezing the message's bottom padding unlike the fired toast. The preview row is now re-measured when the pill height changes (40pt / 50pt).
- **Toast action editor reuse**: creating a Toast from the Web UI picker now opens the same title/message/icon dialog with live preview as editing (previously a single-field prompt that dropped subtitle/icon), and editing a Toast in the iOS action list now reopens the same 3-field editor used at creation instead of a generic single-field alert.
- **Bottom swipe-up left/right zones mirrored in landscape**: `RC_ProgressAlongEdge` returned `y/L` for LandscapeLeft and `1-y/L` for LandscapeRight, which is backwards (west is device-bottom in LandscapeLeft, device-top in LandscapeRight). Swapped so left/center/right triggers fire on the correct side in both landscape orientations; also fixes the mirrored top status-bar hold zones which share the helper.
- **Orientation central for bar/edge triggers**: top bar, bottom bar, bottom swipe-up zones, edge sides, and swipe direction now share one orientation mapping (single helpers + orientation latched at touch Began). Field logs proved touch coordinates are device-fixed portrait coords (window stays 414x736 in landscape), so landscape top/bottom zones were corrected to the device-left/device-right strips with progress along the long axis, and edge zones to short-axis thresholds; `[RCOrient]` began log also reports the resolved edge progress.
- **Landscape orientation for edge and bar triggers**: top bar, bottom bar, bottom swipe-up zones, and left/right edge swipes now rotate as one logical block using SpringBoard active orientation, with corrected landscape left/right mapping, thresholds, and swipe direction.
- **Control Center from Bottom Swipe Up triggers**: the `open control center` action no longer gets swallowed when fired from a Bottom Swipe Up zone. Intentional opens now bypass the bottom-swipe suppression window in `SBControlCenterController`, and the post-fire gesture-cancel that interfered with the programmatic open on iOS 16+ was removed (native swipe-up is still suppressed by the gesture hooks) (#57).
- **Settings footer**: RemoteCompanion version label now scrolls with Settings content (table footer) instead of floating over it.
- **Settings Web UI URL**: Open Web UI row now shows the device IP address instead of localhost.
- **Unlock Device security**: Removed hardcoded fallback PIN, redacted passcodes from command logs, hex dumps, and HTTP API responses, masked passcodes in iOS action list and edit dialogs (`RCActionsViewController`), masked passcodes in the Web UI trigger lists and action sequences (`rc_webui.html`), added secure passcode configuration with wake fallback, and prevented lockout attempts when no passcode is configured (#41).
- **Web UI Diagnostics buttons fixed**: added the missing `showConfirm` dialog (Respring/Safe Mode/Clear Log were throwing `ReferenceError`), hardened `triggerActionApi`/command fetches with status checks and failure toasts, and fixed Web UI URL Copy on plain HTTP with a textarea fallback.

## [4.0.0]

### Added
- **Button Timing Engine & Settings**:
  - New dedicated **Settings > Button Timing** menu allowing granular control of sequence and click windows.
  - Configurable timing for **Volume Sequence** (default 0.38s), **Power Clicks** (default 0.4s), **Home Clicks** (default 0.35s on Home-button devices), **Volume Hold** (default 0.35s), and **Power Hold** (default 0.5s).
  - Fast-path native passthrough: single volume button taps reach iOS immediately with zero sequence delay unless a hold or combo trigger requires suppression.
  - Multi-click power press detection on dark/sleeping screen: waking press is counted as click 1 without replaying an extra press that turns the screen back off.
  - Unclaimed Power press handling: re-sleeps the screen via SpringBoard's native sleep routine (`SBSleepWakeHardwareButtonInteraction`) on iOS 14+ rather than delaying 1.3s for synthetic replay.
  - Power Long Press on sleeping screen: holds device in sleep mode (no wake, no Siri prompt, no power-off slider) while executing the bound trigger.
- **Sound & Haptics Category**:
  - New dedicated **Sound** category in the action picker with custom icons for every action.
  - **Silent Mode**: discrete commands for `ringer silent`, `ringer ring`, and `ringer toggle`.
  - **Ringer Volume**: configurable percentage level via `ringer volume <0-100>`.
  - **Haptics Control**: switch haptics behavior between `always`, `silent-only`, `ring-only`, and `never`.
  - **Unified Noise Control (ANC)**: consolidated active noise cancellation actions (`anc on`, `anc transparency`, `anc off`).
  - Relative volume steps: fine-tuned volume adjustments using `volume up N` and `volume down N`.
- **UI & Navigation Overhaul**:
  - Dedicated **New Trigger** picker screen replacing the legacy action sheet.
  - Category navigation bar on both Triggers and Action Picker screens with auto-hide on downward scroll and reveal on upward scroll.
  - Interactive **Device Picker** modal list for quickly selecting discovered AirPlay and Bluetooth audio routes.
  - Configurable action banners (**Settings > Banners**): customize which actions display banner alerts and optionally mute default notifications.
  - Performance Logging setting (**Settings > Logging**): choose between `Off`, `Minimal`, and `Full` verbosity for faster event dispatch.
- **Expanded Automation & Conditions**:
  - 13 new If Conditions including Auto-Lock timeout state, Haptics mode, Silent/Ring vibration states, and more.
  - **Auto-Lock** system action and condition support (`autolock toggle`, `never`, `30s`, `1m`, etc.).
  - Bottom Bar Swipe Left/Right gesture support on bezel-less Face ID devices.
- App Exit trigger: fires when a chosen app is switched away from (the inverse of App Launch).
- App Launch and App Exit triggers can cover several apps: tick as many as needed in the app picker and one trigger runs its actions for any of them.
- Audio Output triggers fire when an AirPlay, Bluetooth, or iPhone output device is set or unset.
- Auto-Lock action and condition support.
- Configurable banners for action triggers.
- Smaller relative volume steps with `volume up N` and `volume down N`.

### Fixed
- **iOS 15+ & 17 Compatibility & Shortcuts**:
  - Fixed Power and Volume hardware button hooks and synthetic HID event dispatch.
  - Resolved Camera Shutter action crashing the native Camera app on iOS 17.
  - Fixed Camera zoom levels, Time-Lapse mode selection, and flashlight state for video actions.
  - Fixed Siri activation, App Switcher toggle, and Ringer Switch triggers on iOS 17.
  - Fixed Low Power Mode toggle commands on iOS 15+.
  - Shortcuts now run reliably on iOS 17 without silent loss when `siriactionsd` stops, removing the dependency on SpringCuts (#78).
- **Hardware Button & Gesture Reliability**:
  - Resolved race condition where two rapid Power presses dropped the second event as a phantom press.
  - Fast Home multi-clicks are now counted accurately so three or four rapid presses fire Double, Triple, or Quadruple clicks consistently (#73).
  - Home Double Click replaces the native App Switcher, and Triple or Quadruple clicks no longer open the App Switcher or send the user home (#74).
  - Power + Volume Up/Down triggers now fire on the Lock Screen on iOS 14 instead of putting the device to sleep (#71).
  - Edge swipe gestures continue working properly after being toggled off and back on without requiring a respring (#66).
  - Bottom Swipe Up gesture zones no longer block Lock Screen interactions (Face ID unlock or Control Center pull-down) (#72).
  - Moved foreground app identification off SpringBoard's main thread with a 25ms timeout to prevent button event lag during device wake.
  - Fixed Volume Both Press firing twice on overlapping button presses.
  - Fixed screenshot combo (`Volume Up + Power` and `Home + Power`) sleeping the device after capturing.
- **System States & Conditions**:
  - Pulling down Notification Center no longer falsely triggers Device Locked/Unlocked events, and the Locked condition no longer evaluates as `Locked` while CoverSheet is pulled down (#75).
  - Fixed Media Player condition reading `Stopped` properly when no media is playing.
  - Corrected `End If` conditional block nesting and parsing.
- **UI & Layout**:
  - Fixed Trigger cards not updating width dynamically when rotating screen orientation (#76).
  - Fixed missing checkmark indicator for Bluetooth "Connected to Device" trigger state (#77).
- **Web UI & Performance**:
  - Fixed empty Web UI app picker by adding dedicated `/api/apps` endpoint serving installed application names and bundle IDs (#88).
  - Optimized config lookup on fresh installs by throttling app folder searches and suppressing repetitive "No trigger config found" log spam (#79).


## [3.7.0] - 2026-10-01

### Added
- Screen recording controls.
- Snapper 2 and Snapper 3 actions.
- Three bottom-edge swipe-up triggers.
- Volume button sequence triggers.
- AudioStream auto-connect.

### Fixed
- **iOS 15+ & 17 Compatibility & Shortcuts**:
  - Fixed Power and Volume hardware button hooks and synthetic HID event dispatch.
  - Resolved Camera Shutter action crashing the native Camera app on iOS 17.
  - Fixed Camera zoom levels, Time-Lapse mode selection, and flashlight state for video actions.
  - Fixed Siri activation, App Switcher toggle, and Ringer Switch triggers on iOS 17.
  - Fixed Low Power Mode toggle commands on iOS 15+.
  - Shortcuts now run reliably on iOS 17 without silent loss when `siriactionsd` stops, removing the dependency on SpringCuts (#78).
- **Hardware Button & Gesture Reliability**:
  - Resolved race condition where two rapid Power presses dropped the second event as a phantom press.
  - Fast Home multi-clicks are now counted accurately so three or four rapid presses fire Double, Triple, or Quadruple clicks consistently (#73).
  - Home Double Click replaces the native App Switcher, and Triple or Quadruple clicks no longer open the App Switcher or send the user home (#74).
  - Power + Volume Up/Down triggers now fire on the Lock Screen on iOS 14 instead of putting the device to sleep (#71).
  - Edge swipe gestures continue working properly after being toggled off and back on without requiring a respring (#66).
  - Bottom Swipe Up gesture zones no longer block Lock Screen interactions (Face ID unlock or Control Center pull-down) (#72).
  - Moved foreground app identification off SpringBoard's main thread with a 25ms timeout to prevent button event lag during device wake.
  - Fixed Volume Both Press firing twice on overlapping button presses.
  - Fixed screenshot combo (`Volume Up + Power` and `Home + Power`) sleeping the device after capturing.
- **System States & Conditions**:
  - Pulling down Notification Center no longer falsely triggers Device Locked/Unlocked events, and the Locked condition no longer evaluates as `Locked` while CoverSheet is pulled down (#75).
  - Fixed Media Player condition reading `Stopped` properly when no media is playing.
  - Corrected `End If` conditional block nesting and parsing.
- **UI & Layout**:
  - Fixed Trigger cards not updating width dynamically when rotating screen orientation (#76).
  - Fixed missing checkmark indicator for Bluetooth "Connected to Device" trigger state (#77).
- **Web UI & Performance**:
  - Fixed empty Web UI app picker by adding dedicated `/api/apps` endpoint serving installed application names and bundle IDs (#88).
  - Optimized config lookup on fresh installs by throttling app folder searches and suppressing repetitive "No trigger config found" log spam (#79).

- **iOS 17 Compatibility & Shortcuts**:
  - Fixed Power and Volume hardware button hooks and synthetic HID event dispatch.
  - Resolved Camera Shutter action crashing the native Camera app on iOS 17.
  - Fixed Camera zoom levels, Time-Lapse mode selection, and flashlight state for video actions.
  - Fixed Siri activation, App Switcher toggle, and Ringer Switch triggers on iOS 17.
  - Fixed Low Power Mode toggle commands on iOS 15+.
  - Shortcuts now run reliably on iOS 17 without silent loss when `siriactionsd` stops, removing the dependency on SpringCuts (#78).
- **Hardware Button & Gesture Reliability**:
  - Resolved race condition where two rapid Power presses dropped the second event as a phantom press.
  - Fast Home multi-clicks are now counted accurately so three or four rapid presses fire Double, Triple, or Quadruple clicks consistently (#73).
  - Home Double Click replaces the native App Switcher, and Triple or Quadruple clicks no longer open the App Switcher or send the user home (#74).
  - Power + Volume Up/Down triggers now fire on the Lock Screen on iOS 14 instead of putting the device to sleep (#71).
  - Edge swipe gestures continue working properly after being toggled off and back on without requiring a respring (#66).
  - Bottom Swipe Up gesture zones no longer block Lock Screen interactions (Face ID unlock or Control Center pull-down) (#72).
  - Moved foreground app identification off SpringBoard's main thread with a 25ms timeout to prevent button event lag during device wake.
  - Fixed Volume Both Press firing twice on overlapping button presses.
  - Fixed screenshot combo (`Volume Up + Power` and `Home + Power`) sleeping the device after capturing.
- **System States & Conditions**:
  - Pulling down Notification Center no longer falsely triggers Device Locked/Unlocked events, and the Locked condition no longer evaluates as `Locked` while CoverSheet is pulled down (#75).
  - Fixed Media Player condition reading `Stopped` properly when no media is playing.
  - Corrected `End If` conditional block nesting and parsing.
- **UI & Layout**:
  - Fixed Trigger cards not updating width dynamically when rotating screen orientation (#76).
  - Fixed missing checkmark indicator for Bluetooth "Connected to Device" trigger state (#77).
- **Web UI & Performance**:
  - Fixed empty Web UI app picker by adding dedicated `/api/apps` endpoint serving installed application names and bundle IDs (#88).
  - Optimized config lookup on fresh installs by throttling app folder searches and suppressing repetitive "No trigger config found" log spam (#79).


## [3.6.4] - 2026-09-10

### Added
- **Sequential Volume Button Triggers (#35)**:
  - Added Activator-style one-handed pocket gestures: **Volume Up then Down** (`volume_up_then_down`) and **Volume Down then Up** (`volume_down_then_up`).
  - Integrated sequence detection window (380ms) in SpringBoard's `SBVolumeHardwareButtonActions`.
  - Intelligently suppresses volume changes and triggers haptic feedback when the sequence is completed, while seamlessly replaying normal volume step adjustments if the second button is not pressed.
  - Multi-tap volume adjustments immediately cancel pending sequence windows to ensure fast, continuous volume stepping with zero dropped presses or responsiveness degradation.
  - Added configuration support, display names, and `arrow.up.and.down.circle.fill` SF Symbol mapping across the iOS Companion App (`Volume Buttons` section) and Web UI.
- **Dedicated Screen Recording Action**:
  - Added native SpringBoard ReplayKit integration via `rc screenrecord [toggle|start|stop|status]`.
  - Added **Screen Recording** to the Companion App action picker under System controls with interactive toggle cycle support (`RCConfigManager`).
  - Added action picker builder item, styling, and icon mappings (`record_circle_fill` / `stop_circle_fill`) in Web UI.
- **Dedicated Snapper Integration**:
  - Added dedicated Snapper actions (`rc snapper [open|freeze|instant|close|last|history]`) separate from the standard screenshot action.
  - Directly triggers Snapper 2 and Snapper 3 overlay functions via system Distributed Notification Center and Darwin notifications (`com.jontelang.snapper3.force.open`, `forcefreeze.open`, `forceinstant.open`, `close.all`, `closecrop`, `openlast`, `history`) on SpringBoard's main queue.
  - Added strict installation detection filtering (ignoring stale leftover preferences plists) so Snapper only shows in the action picker when actively installed, reported dynamically via `/api/capabilities` in Web UI and verified on disk in iOS Companion App.
- **3-Zone Bottom Screen Swipe-Up Gestures**:
  - Added 3 distinct horizontal zones for swipe-up gestures along the bottom screen edge: **Bottom Swipe Up (Left)** (`trigger_bottom_swipe_up_left`), **Bottom Swipe Up (Center)** (`trigger_bottom_swipe_up_center`), and **Bottom Swipe Up (Right)** (`trigger_bottom_swipe_up_right`).
  - Integrated into `%hook UIApplication sendEvent:` with orientation awareness, responsive in-flight trigger execution upon reaching upward vertical displacement threshold, and haptic feedback.
  - Fully backwards-compatible with existing horizontal bottom bar swipes (`trigger_bottombar_swipe_left`, `trigger_bottombar_swipe_right`).
  - Configurable across iOS Companion App (`Bottom Bar Gestures` section) and Web UI with custom icon and title mappings.

## [3.6.3] - 2026-09-03

### Fixed
- **Location Services Action Editor**: Added `location` to `toggleInfoForCommand:` so Location Services actions in action sequences can be tapped to interactively cycle or select between **On**, **Off**, and **Toggle**.

## [3.6.2] - 2026-09-03

### Added
- **Location Services in iOS Companion App**:
  - Added **Location Services** (`location toggle`) directly to the **Connectivity** actions list in the action picker (`RCActionPickerViewController`).
  - Added full display name mappings and SF Symbol icon definitions for `location on`, `location off`, `location toggle`, and `location status` (`RCConfigManager`).
  - Added **Location Services** condition target (`ON` / `OFF`) to the `If Condition...` picker (`RCActionsViewController`).

## [3.6.1] - 2026-09-03

### Added
- **Native MQTT 3.1.1 Integration (Actions & Inbound Triggers)**: Complete native MQTT 3.1.1 implementation across the entire RemoteCompanion stack with zero third-party dependencies and near-zero battery consumption.
  - **Publish Actions**: Trigger MQTT publish events from any hardware button, physical gesture, or automation sequence with customizable topics and text/JSON payloads.
  - **Inbound Subscription Triggers (`RCMQTTTriggerViewController`)**: Added **MQTT Topic** to the `+` (New Trigger) menu to subscribe to broker topics (with optional payload matching) and trigger local iOS actions (alarms, haptics, flashlight, TTS, app launching, etc.) when MQTT messages arrive.
  - **Background SpringBoard Listener**: Embedded lightweight TCP client with auto-reconnect and 60s keep-alive pings that only runs when active MQTT triggers exist.
  - **CLI & Web UI**: Added `rc mqtt pub <topic> [payload]`, `/api/mqtt/test`, and `/api/mqtt/publish` endpoints with full Web UI sequence builder and trigger support.
- **Nested Integrations Hub Architecture**:
  - Refactored Settings with a dedicated **Integrations** disclosure menu (`RCIntegrationsViewController`) cleanly organizing external services into modular sub-menus.
  - Dedicated sub-screens for **Home Assistant** (`RCHASettingsViewController`), **Keyboard Maestro** (`RCKMSettingsViewController`), and **MQTT** (`RCMQTTSettingsViewController`).
- **Visual Keyboard Maestro Macro Selector & Discovery**: Added visual macro selector across Web UI and native iOS companion app (`RCKMMacroPickerViewController`).
  - Automatically fetches and parses all macros grouped by category from `/authenticated.html`.
  - Supports live search across macro names, groups, and UUIDs.
  - Background automatic macro name-to-UUID resolution with dual-tier fallback (`/authenticatedaction.html` & `/action.html`) ensuring seamless execution even for private/protected macros.
  - Tap / long-press parameter management: directly configure, update, or remove `%TriggerValue%` parameter values on any KM action within action sequences.
  - Restored dedicated `command` SF symbol toast HUD notifications and exact case-sensitive macro title preservation.
- **Time of Day Condition Target (`time_between`)**: Added native conditional time evaluation (`If Time is Between ...` / `Else If Time is Between ...`) allowing automation sequences to branch based on the current time of day.
  - **Web UI & iOS App**: Configurable time range selector supporting 12-hour AM/PM and 24-hour time ranges, live preview hints, and overnight ranges crossing midnight (e.g. `22:00` to `06:00`).
  - **Backend**: Optimized `rc_is_current_time_in_range` evaluator handling all standard time formats in live action sequence executions.
- **Lock Screen Camera Launch Trigger**: Added inter-process notification bridging between `com.apple.camera`'s `CAMViewfinderViewController` and `SpringBoard` so that `app_launch_com.apple.camera` triggers execute reliably even when the camera is opened directly from the Lock Screen / CoverSheet while the device is locked.
- **Disable/Enable Actions**: Added the ability to disable and enable individual actions within action sequences without deleting them.
  - **iOS App**: Long-press any action to select **Disable Action** / **Enable Action**; disabled actions are automatically dimmed/greyed out.
  - **Web UI**: Right-click (or touch-and-hold) any action in the sequence builder to toggle disable/enable state.
  - **Execution Engine**: `rc_execute_action_sequence` automatically skips disabled actions in live and simulation modes.
- **Location Services Toggle (GPS)**: Added native Location Services toggle and status queries across CLI (`rc location on|off|toggle|status`), Web UI (Action Picker, Quick Toggles, and Conditional Evaluator), Lua scripting (`setLocationServices(bool)` / `getLocationServices()`), and hardware/Bluetooth trigger sequences (e.g. automatically enable Location Services when connected to a vehicle Bluetooth device).
- **Safe Mode**: Added native Safe Mode support across the CLI (`rc safemode`), Web UI (Action Picker & Quick Maintenance panel in System Info), and native iOS Companion App (Action Picker & Config Manager). Safely restarts SpringBoard into Safe Mode with tweaks disabled using Substrate/ElleKit exception triggering and marker flags.
- **Home Assistant Entity Picker**: Integrated full-screen entity browser in the iOS app with live states, domain icons, search, quick action sheets (Toggle, Turn On, Turn Off), and manual command fallback.

### Changed
- **Streamlined Camera Action Picker**: Simplified camera options in the iOS and Web UI action pickers to clean, minimal **Open Camera** and **Open Video Camera** items while preserving specialized parameter variations when manually configured or imported.
- **Wider Web UI Modals**: Increased the modal dialog widths for App Launch and Time Range trigger selectors for better readability on desktop and mobile browsers.

### Fixed
- **Power Button Lock & Proximity Sensor Suppression (#34)**:
  - Resolved an issue where pressing the power button to lock the screen was unresponsive or delayed while the proximity sensor was covered (e.g. holding or handling the top of the device).
  - Multi-click power button suppression logic now only intercepts events when multi-click power triggers (`power_double_tap`, `power_triple_click`, `power_quadruple_click`) are actively enabled in configuration, restoring immediate native `%orig` handling when unassigned.
  - Power long press handling now checks whether `power_long_press` is actively enabled before intercepting `performLongPressActions`, allowing standard lock and system behavior to proceed without latency or sensor blocking.

## [3.5.2] - 2026-08-29

### Fixed
- **Siri Shortcuts Execution & Discovery**:
  - Modernized native shortcut invocation using `VoiceShortcutClient` (`WFSiriWorkflowRunRequest` / `WFSiriWorkflowRunnerClient`) and `WorkflowKit` (`WFWorkflowRunnerClient`).
  - Added robust fallback via `springcuts` `posix_spawn` with a background watchdog process to prevent hanging.
  - Added URL scheme fallback (`shortcuts://run-shortcut?name=...`) for background execution on iOS 15+.
  - Added `popen` fallback to the companion app shortcut picker to guarantee shortcut discovery even when `NSTask` fails.
- **SpringBoard Respring Fallback**:
  - Improved respring reliability across jailbreaks by chaining `sbreload` -> `_relaunchSpringBoardNow` -> `FBSystemService` -> `exit(0)`.
- **Volume Button Dual-Press & Combo Detection**:
  - Fixed race conditions and accidental single-press execution when performing simultaneous Volume Up + Volume Down or Power + Volume button combos.
- **Web UI & Server Reliability**:
  - Set `FD_CLOEXEC` on server listening sockets and child process spawns to prevent socket leaks and port locking.
  - Added IPv6/IPv4 dual-stack binding with quick 8080 retry and graceful sequential port fallback.

## [3.5.1] - 2026-08-13

### Fixed
- **Dynamic Config Path Resolution (`find_config_path`)**: Fixed trigger resolution in rootless, NathanLR, and Sileo environments by checking file modification timestamps (`NSFileModificationDate`) across shared (`/var/mobile/Documents/`), rootless (`/var/jb/var/mobile/Documents/`), and app container (`/var/mobile/Containers/Data/Application/*/Documents/`) paths to ensure trigger updates saved in the companion app are immediately picked up by SpringBoard.
- **Notification Trigger Observer**: Moved `%hook BBServer` before `%ctor` so that `%init(_ungrouped)` correctly registers notification hooks.
- **Immediate Tweak Observer Registration**: Config loading and Darwin notification listeners now initialize synchronously on tweak load instead of waiting on a delayed 5-second timer.

## [3.5.0] - 2026-08-09

### Added
- **SneakyCam Integration**: Added native `sneakycam photo` and `sneakycam video` triggers across CLI, iOS Companion App, and Web UI using system Darwin notifications (`com.spark.SneakyCam.takephoto` and `com.spark.SneakyCam.startstopvideo`).
- **Web UI Modal Action Editors**: Dedicated popup modals for editing **Terminal Actions** (with root privilege toggle) and **HUD Toast Notifications** (with title/subtitle/icon inputs, SF Symbol preset chips, and a live HUD toast preview).
- **Web UI Action Copy & Paste**: Added **Copy** and **Paste** options to the right-click context menu for action sequence items.
- **Web UI Live System Log Viewer**: Real-time streaming log viewer console panel in the Web UI backed by a new `/api/logs` HTTP endpoint in the tweak web server.
- **Power Event Triggers**:
  - Added **Power Connected** (`trigger_power_connect`) and **Power Disconnected** (`trigger_power_disconnect`) system event triggers.
  - Automatically listens to Cocoa Touch `UIDeviceBatteryStateDidChangeNotification`, `UIDeviceBatteryLevelDidChangeNotification`, Darwin power source notifications (`com.apple.system.powersources.*`), and hooks `SBUIController` in SpringBoard for instant trigger execution when connecting or disconnecting AC power/chargers.
  - Fully integrated across the native iOS Companion App (System Event picker, Device State table section, and trigger list icons) and Web UI (`rc_webui.html`).

## [3.5.0] - 2026-07-09

### Added
- **Shuffle All Songs Action**: Added a first-class `shuffleall` action to trigger the AudioStream/AudioReceiver app to shuffle the entire device music library and start playback.
- **AudioStream/AudioReceiver Integration**:
  - Implemented the Darwin notification listener for `com.saihgupr.audiostream.shuffleall` inside `AudioPlayerService`.
  - Added native iOS Companion App action picker and config manager support for the "Shuffle All Songs" command.
  - Exposed **Queue Current Album**, **Queue Artist (Shuffle)**, and **Shuffle All Songs** actions directly inside the Web UI dashboard (`rc_webui.html`).

## [3.4.0] - 2026-06-22

### Added
- **Cellular Data Control**: Added native toggle and status query support for Cellular Data (`cellular on`, `cellular off`, `cellular toggle`, `cellular status`) via the CLI, Web UI, and Action conditions, utilizing private CoreTelephony server connection APIs.
- **Dynamic Web UI Port Selection**: The Web UI server now scans ports sequentially starting from `8080` (up to `8099`) and binds to the first available port. This prevents binding failures and conflicts when other web servers (such as AutoTouch) are already listening on port `8080`.
- **HUD Toast Action Picker Option**: Exposed the HUD Toast action (`toast`) under the "Scripting & Logic" section in both the native iOS Companion App and Web UI action pickers. The companion app now offers a native 3-field input controller (Title, Subtitle, SF Symbol name), and both list views render the action with the text bubble icon and highlight parameters dynamically.
- **Action Sequence Play Button**: Added a play icon in the iOS companion app's action sequence view to instantly run/simulate the current sequence. The play icon is positioned to the left of the edit settings button.
- **Proximity Sensor & Pocket Detection**:
  - Implemented the `proximity` CLI command (`rc proximity`, `rc proximity on`, `rc proximity off`, `rc proximity debug`).
  - Added a first-class **Proximity Sensor** condition to the iOS companion app's visual rule builder, supporting evaluations for `Near` and `Far`.
  - Added support for `proximity`, `pocket`, and `device_in_pocket` condition keys in action sequence IF/ELSE blocks.
- **Forced Proximity State Override**:
  - Automatically activates the proximity sensor during the power button down hold sequence.
  - Implemented a forced state override (`g_forceProximityDetection`) to prevent SpringBoard's backlight policy or lockscreen lifecycle from turning off the sensor while the button is held, ensuring 100% consistent detection.
  - Automatically deactivates the sensor on button release to ensure zero standby battery drain.
- **Lock State Queries**:
  - Implemented the `rc is-locked` and `rc lock status` CLI commands (previously documented but missing in the SpringBoard tweak daemon), returning `locked` or `unlocked`.
- **Appearance Action**: Added `appearance dark/light/toggle` commands to control the device's Light/Dark mode via CLI, Web UI, and iOS App.
- **Status Bar Double Tap Trigger**: Added a new gesture trigger to bind actions to double-tapping the status bar.
- **AudioMix Integration**: Added first-class control actions (`audiomix`, `audiomix on`, `audiomix off`, `audiomix toggle`, `audiomix status`) to control KingPuffdaddi's AudioMix tweak settings.
- **Heads-Up Display (HUD) Toast**: Implemented a system-wide dropdown glassmorphism HUD toast notification that animates with spring physics to confirm toggling states.
- **Consolidated Toggle Actions**: Consolidated redundant toggle options (On/Off/Toggle) into single entries in the Action Picker for both the iOS app and Web UI, displaying states as interactive links that open slide-up sheets to edit them.
- **Native iOS Alert Styling in Web UI**: Redesigned the Web UI edit action dialog to mirror the native iOS `UIAlertController` style, featuring a translucent dark-mode card, centered text input field, and hairline-separated blue buttons.
- **Auto-Sync & Pull-to-Refresh**: Integrated background configuration reloading when returning to the iOS app, and implemented a manual pull-to-refresh control on the main screen.
- **Sequential Else If Conditional Blocks**: Added first-class support for sequential `Else If` (`else_if`) blocks in the execution engine, iOS App, and Web UI. Sibling conditions are evaluated sequentially if preceding branches are false.
- **Action Sequence Import/Export Sharing Enhancements**:
  - Separated action creation (direct `+` button) from action sharing/importing (moved to a new ellipsis `...` menu).
  - Added option to **Append** vs **Replace** when importing sequences on both the iOS app and the Web UI.
  - Fixed a bug to support importing full dictionary block structures (like `if` / `else_if`) rather than discarding them.
  - Enlarged the import text container in the Web UI to twice its original height and simplified clipboard confirmation messages.
  - Integrated the dropdown glassmorphism HUD toast for iOS companion app copy/paste actions to reduce notification clutter.
- **Improved UI Navigation & Settings**:
  - Fixed a bug where selecting a Front App condition dismissed the entire view stack, returning the user to the main menu.
  - Hid the non-functional settings edit icon for non-configurable triggers in the action view navigation bar.
- **Kill App Action & Picker Autocomplete Enhancements**:
  - Implemented a first-class **Kill App** action in the action sequence builders for both the native iOS App and the Web UI.
  - Resolved bundle ID names to friendly application names (e.g. "Kill YouTube") in action displays.
  - Linked applications to their real springboard icons (using `USER_APP:<bundleId>`) for both open and kill app list items.
  - Re-implemented the Web UI app selection picker with a custom, high-fidelity iOS-style autocomplete search overlay (replacing the native browser `<datalist>`) for both Open App and Kill App configurations.
  - Fixed a selection dismissal bug in the native app picker that caused duplicate action insertions.
  - Removed outdated helper text ("Swipe left on an action to delete it") from the Web UI.


## [3.3.1] - 2026-06-19

### Fixed
- **Light Mode Support**: Fixed settings and action picker views rendering with incorrect background colors in Light Mode. All view controllers now dynamically adapt to system appearance changes via `traitCollectionDidChange:`.

## [3.3.0] - 2026-06-13

### Added
- **Previous App**: Added the `rc previous app` (or `rc last app`) command to instantly return to the previously active application. Accessible via the Web UI and iOS App Action Pickers.
- **Device Lock/Unlock Triggers**: Added new automation triggers for device lock and unlock events, allowing for complex routines when the device state changes.
- **Media Playback Triggers**: Added new automation triggers for media events (`Media Playing`, `Media Paused`, and `Media Track Changed`) utilizing private `MediaRemote` observers.
- **Web UI & Companion App Integration**: Integrated the new media triggers with custom iconography and control flows across both the iOS companion app and the web configuration interface.

## [3.2.0] - 2026-05-16

### Added
- **Roothide Support**: Native compatibility for the Roothide bootstrap. The build system has been unified to support rootless, rootful, and roothide environments in a single project.
- **AirPlay Connect (Web UI)**: Added a dedicated 'Connect AirPlay' action to the browser interface with automatic device discovery.
- **Right-Click Context Menus**: Added intuitive right-click options for action items in the Web UI for faster management.

### Improved
- **Web UI Layout**: Refined spacing, footer placement, and mobile responsiveness for the browser interface.
- **Icon Refresh**: Updated branding and iconography across the application and tweak.
- **CLI Robustness**: Improved `rc url` and `rc unlock` commands with better error handling and state detection.

## [3.1.0] - 2026-05-12

### Improved
- **Stable Unlock Sequence**: Fixed a potential 10-second hang when using `rc unlock` or `rc url`. The tweak now intelligently checks the screen state and only sends a wake signal if the screen is actually off, with optimized delays for reliable passcode entry.
- **Robust URL Handling**: The `rc url` command now automatically strips surrounding quotes and prepends `http://` if a scheme is missing, making it much more resilient to user input errors.

## [3.0.1] - 2026-04-17

### Added
- **Connect AirPlay Action**: Added a functional 'Connect AirPlay' action to the Web UI.
- **AirPlay Device Discovery**: The action picker now automatically discovers and lists available AirPlay speakers and TVs from the iPhone, providing a native-like experience.

## [3.0.0] - 2026-04-14

### Added
- **Full Automation Management**: Creating, renaming, and deleting dynamic triggers is now fully supported from the browser.
- **Automations API**: Introduced structured discovery endpoints at `GET /api/triggers` and `GET /api/commands`. These return clean JSON.
- **Scheduled Triggers**: Run action sequences at specific times of the day and on specific days of the week. Perfect for daily cleanups, automated system checks, or time-based alerts.
- **Notification Triggers**: Bind actions to incoming notifications from any app. Filter by bundle ID or specific text within the notification (title/subtitle/message).
- **Flashlight Intensity Control**: The `rc flashlight` command now supports values from 1-100 for fine-tuned intensity of the device torch (e.g., `rc flashlight 50`).
- **Web UI CLI Control**: Manage the Web UI server status remotely via the new `rc webui [on|off|status]` command.
- **UI Refinement**: Removed the "Edit" button from the main Triggers view for a cleaner, favorites-focused interface.



## [2.4.0~beta1] - 2026-03-23

### Added
- **Shake Trigger**: New "Motion Gestures" section with "Shake Device" trigger support. Assign any action sequence to fire when the device is physically shaken.
- **Action Copy-Paste**: You can now long-press any action entry to copy it to a global clipboard. Once copied, long-press any row to "Paste Above" or "Paste Below", or long-press empty space to paste at the end of the sequence.
- **App Launch Trigger**: Added a new trigger type that fires when a specific application is opened. Features a built-in search-enabled app picker.
- **Conditional Actions ("Else" Branch)**: "If" actions now support an optional "Else" branch. Long-press any "If" action in the sequence list to toggle the Else branch on or off.
- **Conditional Actions ("Front Application")**: Added a new condition type to check the currently active foreground application. Integrated the native app picker for easy configuration.
- **Edit Condition**: Added a native "Edit Condition" option to the long-press menu for "If" actions, allowing you to swap conditions or values without deleting the entire block.

### Improved
- **Trigger Workflow**: Creating a new trigger (App Launch, NFC, etc.) now automatically redirects you to the action sequence configuration immediately for a faster setup process.

### Fixed
- **App Launch Reliability**: Re-engineered the launch detection hook using `SpringBoard frontDisplayDidChange:` with a micro-delay, ensuring the active app is correctly identified on modern iOS versions.
- **Action UI**: Improved readability of the action sequence list. Terminal commands and Lua scripts now show their actual code in the main label for faster identification.
- **Truncation Logic**: Switched to tail truncation for long commands, ensuring the most relevant code is visible at a glance.
- **Visual Polish**: "Else" and "End If" markers now use consistent secondary styling to clearly demarcate control flow blocks.

## [2.3.0] - 2026-03-04

### Changed
- **Conditional Actions ("If" Blocks)**: Introduced a powerful new "If" action type. Create smart sequences that only fire if certain conditions are met. Nested actions now move together perfectly when reordering.
- **NFC, WiFi & Bluetooth Triggers**: Bind actions to physical NFC tags, specific WiFi network connections, or Bluetooth device states.
- **App Blacklist System**: Managed via CLI, this system prevents triggers from firing while specific apps (like banking or camera apps) are in the foreground.
- **Refined Design**: A polished monochromatic UI with custom-tuned separators and borders.
- **Improved Action Sequences**: Redesigned the drag-and-drop logic for action chains, ensuring that "If" blocks and their nested children move together seamlessly as a single unit during reordering.

### Added
- **Network & Hardware Triggers**: Tap the "+" button to add new event-based triggers:
  - **NFC Tag**: Scan a physical NFC tag and bind actions to its unique UID.
  - **WiFi Network**: Fire actions when connecting to or disconnecting from a specific SSID.
  - **Bluetooth Device**: Fire actions when a specific Bluetooth device connects or disconnects.
- **Additional Features**: Added native **Unlock Device** and **Control Center** actions, plus a new **Orientation Status** query (Portrait/Landscape) designed for use from CLI or with the new conditional action.
- **Dynamic Trigger Interface**: The triggers list now automatically hides categories like "NFC Tags" or "WiFi Network" if they contain no configured triggers, keeping your overview focused.
- **UI "Tweaker" System**: Added a centralized design engine to live-preview color adjustments. Refined the app to use a sleek monochrome aesthetic with high-saturation gold accents (RGB 242, 195, 80) for favorite triggers.

### Fixed
- **UI Consistency**: Standardized background and separator colors across all trigger creation and picker views.
- **Shadow Clean-up**: Removed obsolete shadow logic and UI controls to prioritize a clean, flat design.
- **CLI Robustness**: Refined the `rc` script to handle rootless and rootful paths more reliably, and optimized command delivery across all jailbreak environments.
- **Networking Stability**: Fixed intermittent connection failures caused by "TCP Server" port exhaustion or conflicts.

## [2.2.5] - 2026-02-26

- Refactored project structure for better rootless and rootful compatibility.
- Isolated `rc-root` tool into its own subproject.
- Integrated the `RemoteCompanion` app as a subproject for a unified build process.
- Optimized architectures: `arm64` for app/tool, `arm64 arm64e` for tweak.

## [2.2.4] - 2026-02-25

### Fixed
- **arm64e Crash (iOS 14)**: Resolved a critical launch crash on A12+ devices running iOS 14.4.1. This was achieved by unifying architecture support across all build schemes and ensuring correct PAC signing for rootful environments.
- **Architecture Synchronization**: Real-time detection of jailbreak environment (rootless vs. rootful) in `deploy.sh` to ensure the correct binary and signing are used.
- **Native arm64e Slices**: Both rootless and rootful packages now natively include `arm64e` slices for maximum compatibility and performance.

## [2.2.3] - 2026-02-25

### Added
- Root Access Control setting (guards root commands).
### Removed
- ntfy integration for improved privacy.
### Changed
- Minor version bump.

## [2.2.2] - 2026-02-24

### Fixed
- **POSIX Compliance**: Corrected the `postinst` script to use POSIX-compliant syntax (replacing Bash arrays with string iteration). This ensures the script runs correctly on Procursus-based rootless jailbreaks (e.g., Dopamine, Palera1n) where `dpkg` uses `dash`.

## [2.2.1] - 2026-02-22

### Added
- **Shortcuts Integration Methods**: Expanded documentation for iOS Shortcuts. Added instructions for running commands via native **SSH to Localhost** (recommended for reliability) and **Powercuts** (shell).

### Fixed
- Improved `rc` CLI with automatic on-device detection (defaults to `127.0.0.1` when run on iPhone, fixing connection issues for local users).
- **Universal Root Permissions**: Fixed `rc-root` permission handling to support both **Rootful** and **Rootless** jailbreak environments in the post-install script.

## [2.2.0] - 2026-02-14

### Added
- **Root Execution Toggle**: Terminal commands now feature a native "Execute as Root" toggle directly in the editor. No more separate menu items; just toggle it on for system-level actions.
- **Trigger Favorites**: You can now mark any trigger as a "Favorite" for lightning-fast access at the top of the picker for instant access to edit or long-press to run.
- **Enhanced Status Queries**: Added a suite of new status commands to query device state without toggling. Use `rc dnd status`, `rc lpm status`, `rc wifi status`, `rc bt status`, and the restored `rc player status` command to get instant feedback.
- **CLI Root Support**: The `rc` command-line tool now supports `-r` and `--root` flags to quickly fire off root commands from your Mac (e.g., `rc -r ldrestart`).
- **New System Actions**: Added `ldrestart`, `userspace-reboot`, and `uicache` as first-class selectable actions in the app for quick system maintenance.
- **Bottom Bar Gestures**: Added new "Bottom Bar Swipe Left" and "Bottom Bar Swipe Right" triggers, allowing you to run actions by swiping horizontally along the home bar area.
- **System Vibration Control**: New `rc vibration` command to **Turn On/Off** or Toggle the system-wide "Vibrate on Silent" and "Vibrate on Ring" settings directly from the CLI or Action Picker. Added status commands for financial usage.
- **Lua Dynamic Bridge**: Lua scripts now support `dlopen` and `objc_call`, allowing for full dynamic invocation of Objective-C methods and loading of private frameworks directly from your scripts.
- **Debug Logging**: Added `rc log` to stream live logs from the device, making it easier to debug custom scripts and system actions.

### Improved
- **Always-Editable Sequences**: Removed the "Edit" button in favor of permanent reorder handles and intuitive swipe-to-delete functionality. Manage your actions faster without extra taps.
- **Modern Terminal UI**: Redesigned the terminal input screen with a "pro" console aesthetic. Features a charcoal-grey, high-contrast text area with rounded corners and monospaced typography.
- **Consolidated Actions**: Merged "Terminal Command" and "Terminal Command (Root)" into a single, intuitive entry.
- **Smart Editing**: When editing an existing terminal command, the editor now correctly remembers and displays the root toggle state.
- **Haptic Intelligence**: Haptic feedback now only fires when a trigger is actually enabled and assigned an action, eliminating phantom vibrations for unconfigured gestures (Status Bar, Bottom Bar, and Edge gestures).
- **UI Polish**: Removed placeholder text from volume and brightness inputs for a cleaner look, and reordered the Action Picker to place "Volume Up" logically above "Volume Down".

### Changed
- **Unified Action Picker**: Streamlined the action selection menu by removing redundant "Root" variants in favor of the new editor-integrated toggles.
- **Gesture Organization**: The Triggers menu now correctly separates "Bottom Bar Gestures" and "Edge Gestures" into their own dedicated sections.

## [2.1.2] - 2026-02-06

### Fixed
- **RC Tool Output**: Fixed an issue where the `rc` tool would not display the server's response (e.g., for `status` commands).
- **RC Tool Compatibility**: Removed `-4` flag from `nc` calls and prioritized bash `/dev/tcp` for wider compatibility.
- **Installation Failures**: Fixed a critical bug where the package would fail to install on rootless/Roothide jailbreaks due to an incorrect architecture and nested file paths.

## [2.1.0] - 2026-02-05

### Improved
- **Export Configuration**: Replaced the document picker with a native iOS Share Sheet. This fixes the cut-off spinning indicator and provides more flexible export options (AirDrop, Messages, etc.).
- **Action Labels**: Refined all system labels for clarity. "set-vol" is now "Set Volume", "brightness" is now "Set Brightness", and abbreviations like LPM, DND, and ANC have been expanded to their full names.
- **Label Readability**: Increased truncation limit to 40 characters for better visibility of long device and shortcut names.
- **Instant Commands**: Optimized `rc` command execution to be virtually instant (~0.25s) by fixing TCP probe timeouts that were causing unnecessary SSH fallbacks.
- **Server Stability**: Rewrote the internal server to handle multiple connections concurrently, preventing freezes/crashes when a connection hangs.
- **Port Reliability**: Moved server ports to 12340-12344 to avoid conflicts with system services like `debugserver`.

### Added
- **Action Editing**: You can now edit any existing action in your sequence just by tapping it. This re-opens the picker (for apps, shortcuts, devices) or an alert (for delay, volume, brightness) to quickly swap values.
- **Unified Device Pickers**: Implemented a consistent, discovery-based picker for both AirPlay and Bluetooth devices. The app now fetches a live list of available devices (using `airplay list` and `bluetooth list`) to ensure you're always selecting from active nearby hardware.
- **Home Button Action**: Added a new action to simulate a physical Home Button press with robust support across all device models (physical buttons and gesture-based), useful for returning home or closing apps within a sequence.
- **Modern Code Editor**: Completely redesigned the Terminal and Lua editor pages with a modernized, edge-to-edge iOS 17 style. Removed unnecessary buttons for a cleaner, more focused editing experience.
- **Refined Labels**: Simplified "Lua" and "Terminal" labels in the main panel for a cleaner look, and updated "Wait" labels to show the duration (e.g., "Wait 5s").
- **Auto-Launch on Deploy**: The `deploy.sh` script now automatically opens the RemoteCompanion app on your device after a successful install, using a more robust launch method.
- **iOS 14 & Rootful Compatibility**: Added support for iOS 14 and traditional rootful jailbreak environments. This includes dynamic path resolution for binaries like `springcuts` and `killall` (supporting both `/var/jb/usr/bin` and `/usr/bin`), SF Symbol fallbacks for older firmware, and iOS 14 specific DND fallback research.
- **iPad Experience**: Added official support for iPads with full landscape orientation support and optimized layouts.
- **Dependency-Free Client**: The `rc` command-line tool now uses native bash networking (`/dev/tcp`) instead of relying on `netcat`, ensuring higher reliability and performance on all jailbreak types.

### Fixed
- **Connectivity**: Fixed an issue where `rc lock` would execute but report failure due to a missing response from the server.


## [2.0.0] - 2026-02-02

### Fixed
- **Safe Mode Crash**: Resolved a race condition and main-thread violation when re-enabling triggers from Settings.

## [2.0.0~beta5] - 2026-01-31

### UI Overhaul (Visual Refresh)
- **Modern Header**: Updated the main navigation bar to use Large Titles with a native translucent blur effect (frosted glass), moving away from the "web-view" look.
- **Improved Readability**: Command strings (like `curl`) now use a Monospace font and are middle-truncated (e.g., `curl -X...7DB5fjv`) to keep the UI clean.
- **Visual Contrast**: Added SF Symbols (icons) to every trigger row for faster scanning.
- **Section Polish**: Refined section headers with smaller, all-caps styling and better spacing.
- **Action Sequence**: Overhauled the action list with Large Titles, subtitle-style rows for commands (showing code neatly), and a proper Edit button.
- **Action Selection**: Updated the "Add Action" screen with Large Titles, larger touch targets (60pt), and visual cues (chevrons) for actions that require input.
- **Settings**: Polished the Settings page with Large Titles, consistent headers, and a **sticky footer** for version info.
- **App Icon**: Updated with a new modern design and flattened assets to resolve system rendering artifacts.
- **NFC Scanning Toggle**: Added a toggle in Settings to enable/disable NFC scanning, preventing conflicts with Apple Pay.

## [2.0.0~beta4] - 2026-01-30

### Removed
- **Volume Combo Trigger**: Removed "Volume Up + Down" trigger due to conflicts with NFC scanning logic.
    - **Home Button (Double Tap)**: Removed this trigger to prevent conflicts with native Reachability and improve system stability. Since Double Click exists, Double Tap (Touch) was redundant and problematic.

### Added
- **Siri Activation**: Added the `button siri` command and a native "Activate Siri" action in the Action Picker. Uses a robust multi-stage activation sequence (HID + Programmatic Fallbacks) for maximum reliability on iOS 15+.
- **Power + Volume Triggers**: Added support for **Power + Volume Up** and **Power + Volume Down** combos.
- **Touch ID Triggers**: Added support for **Single Tap** and **Hold** triggers on Touch ID devices.
- **Shortcuts Picker Search**: Added a search bar to the "Select Shortcut" screen, making it easier to find specific shortcuts in your library.
- **UI Polish**: Shortcuts picker icons now match the system accent color (grey).

### Fixed
- **Touch ID Stability**: Fixed a crash related to background thread event access in the biometric handler.
- **Rootless Injection (iOS 15)**: Fixed a critical architecture mismatch in the Tweak control file (`iphoneos-arm` -> `iphoneos-arm64`) that prevented the tweak from loading on rootless jailbreaks.
- **Shortcuts Menu Regression**: Fixed an issue where selecting "Run Shortcut..." would immediately close the menu without showing the picker.
- **Search Selection Bug**: Fixed a bug where selecting an action from search results in the Action Picker would fail to correctly dismiss the view.

## [2.0.0~beta3] - 2026-01-29

### Added
- **Search in Action Picker**: Added a search bar to the Action Selection menu, allowing users to quickly find actions by name or command. 
- **UI Polish**: Reduced the header gap in the Action Selection menu for a cleaner look. 

### Fixed
- **Ringer Trigger**: Fixed an issue where ringer actions would fire on respring/reboot based on the current switch position. Actions now only fire when the state actually changes.

## [2.0.0~beta2] - 2026-01-29

### Added
- **Ringer Switch Automation**: Triggers for muting, unmuting, and toggling the ringer switch (works with hardware switch and Control Center).
- **Respring Action**: Added a native "Respring Device" action to the UI and improved the `respring` command reliability by using `killall backboardd`.

## [1.1.2] - 2026-01-30

### Fixed
- **Volume Button Responsiveness**: Improved reliability of native volume buttons when custom triggers are disabled.

## [1.1.1] - 2026-01-29

### Fixed
- **Open App Action**: Fixed "Open App" action failing by restoring the missing `uiopen` command handler in the Tweak.
- **Custom Command Repair**: Fixed "Custom Command" actions failing when using `rc <command>` by intercepting the `rc` prefix and executing it internally.

## [1.1.0] - 2026-01-29

### Added
- **Volume Combo Trigger**: Added support for **Volume Up + Down** simultaneous press.

### Fixed
- **NFC Scanning Regression**: Resolved an issue where NFC scanning would fail to start after waking the device by reverting conflicting HID listener changes in `Tweak.x`.
- **System Resource Unavailable**: Fixed error when adding tags in the App by restoring IPC callbacks to properly release NFC hardware.

## [1.0.4] - 2026-01-28

### Added
- **Home Button Triggers**: Added support for **Double Click**, **Triple Click**, and **Quadruple Click**.
- **Improved Multi-Click Detection**: Re-engineered logic to handle rapid multi-clicks reliably without interference.
- **Open App Action**: New application picker to launch any installed app directly from a trigger.
- **Native RC Commands**: Run `rc` commands directly from the terminal or the Custom Command action.
- **Connectivity Toggles**: Wi-Fi and Bluetooth toggle commands (`wifi toggle`, `bluetooth toggle`).

### Fixed
- **Apple Pay Conflict**: Fixed "System Failure" when using Apple Pay by moving logging to an asynchronous background queue, eliminating main-thread blocking.
- **UI Consistency**: Fixed missing labels and sections for new triggers in the app.

## [1.0.3] - 2026-01-22

### Added
- - Shortcuts (via Powercuts)
- **Custom Command**: You can now use `rc haptic` / `rc screenshot` / `rc siri` (or any other `rc` command) directly in the Custom Command action to open apps or trigger any system action.
- **Settings UI**: Added version label (e.g., `v1.0.3`) to the bottom of the Settings menu.
- **Improved Layout**: Refactored Settings screen to pin the version label to the bottom of the view, ensuring consistent positioning regardless of screen size.
- **UI Details**: Matched version label styling to native table view footers (font, color).

### Fixed
- **Home Button Interference**: Fixed an issue where the Double Click trigger would fire before you could complete a Triple Click. Double Click now waits briefly if Triple Click is enabled.

## [1.0.2] - 2026-01-22

### Added
- **Toggle Support**: Added `toggle` command for various system features:
  - Low Power Mode (`rc lpm toggle`)
  - Do Not Disturb (`rc dnd toggle`)
  - Orientation Lock (`rc orientation toggle`)
  - Mute (`rc mute toggle`)
- **Better SpringCuts Error Handling**: Added user-friendly notifications and UI alerts if SpringCuts is missing instead of silent failure.

### Fixed
- **UI Consistency**: Fixed missing icons for new toggle commands in the action sequence list.
- **Custom Command Flexibility**: Supported `rc` and `sudo` prefixes in custom commands, allowing commands like `rc open Music` to work directly from the app.
- **Improved Labels**: Renamed "Vol Up/Down" to "Volume Up/Down" in the main panel for better clarity.
- **Edge Gesture Interference**: Fixed issue where edge gestures would interfere with native iOS gestures (Back gesture, swipe-to-type, etc.) even when disabled.

### Changed
- Bumped version to 1.0.2.
