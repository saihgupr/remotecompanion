# RC Assistant — Alfred UI

A native Alfred 6 UI chat for the RemoteCompanion Assistant. It is an `.alfredui`
workflow: no web view, no browser tab, just an app-style window built with Alfred UI.

![RC Assistant icon](icon.png)

## Use

- Keyword: **`rcchat`** — opens an empty chat, or type `rcchat turn on flashlight`
  to open and send straight away.
- External trigger: `rc-chat` (accepts an optional argument), e.g.
  `alfred://runtrigger/com.saihgupr.rcchat/rc-chat/?argument=what%27s%20playing`.
- Shortcuts: `⌘N` new chat, `⌘,` settings, `⌘⇧C` copy transcript, `⌘R` reload UI.

Every request runs through `rc ask --json`, so it uses the same SSH/socket
configuration and Assistant allowlist as the terminal `rc chat`. The rc command
defaults to `/usr/local/bin/rc`; Settings can point it at `/usr/local/bin/rc-ipad`
or another wrapper.

## What is in the UI

- **App-style window** — monochrome graphite dark window, compact unified titlebar,
  hidden title, full-size content, movable background, autosaved frame, sidebar
  with conversation history and a main chat column.
- **Sidebar** — brand mark, New Chat, recent chats as a native `dataview` with
  active dot and click-to-open, context menu to delete, and chat count.
- **Chat** — a native `markdownarea` renders the full transcript with the user
  prompt, Assistant reply, per-step checklist, command labels, step output,
  alternatives and failure messages. Messages are escaped so a prompt cannot break
  the Markdown layout.
- **Composer** — a flex row with an SF Symbol, multiline text field (`Return` sends,
  `⇧Return` starts a new line), and a circular glass arrow-only Send button.
- **Live state** — a linear `progress` activity bar and a pulse-driven thinking
  label with animated dots and elapsed time. Idle leaves no status clutter.
- **Settings sheet** — native `sheet` with a `form` layout to edit the rc command,
  storage path, history count and reveal the data folder.
- **Menu** — the ellipsis button opens a `popupmenu` for New Chat, Copy Transcript,
  Reveal Data Folder and Settings.
- **History** — conversations are stored locally as JSON, with a lock and atomic
  writes. A request left pending by a crash or closed window is recovered by the
  pulse after 75 seconds.

## Files

```
tools/alfred-rc-chat/
├── info.plist                   workflow object graph (keyword, trigger, Alfred UI)
├── icon.png                     workflow icon
├── install.sh                   install/update into Alfred
├── test_chat.py                 offline checks
└── rcchat.alfredui/
    ├── ui.json                  the Alfred UI
    └── scripts/chat.py           backend (state, rc calls, JSON actions, pulse)
```

## Install and test

```bash
python3 tools/alfred-rc-chat/test_chat.py   # offline, no phone needed
./tools/alfred-rc-chat/install.sh           # copy into Alfred preferences
```

The install script updates the existing `com.saihgupr.rcchat` workflow folder
if there is one, otherwise installs under a fixed workflow UUID. It asks Alfred to
reload the workflow when possible; if the keyword does not appear, reload **RC Assistant**
in Alfred Preferences > Workflows.

Local history lives in:

```
~/Library/Application Support/Alfred/Workflow Data/com.saihgupr.rcchat/state.json
```

Logs:

```
~/Library/Logs/rc-chat.log       backend errors and rc failures
~/Library/Logs/rc-chat-ui.log    Alfred UI errors
```
