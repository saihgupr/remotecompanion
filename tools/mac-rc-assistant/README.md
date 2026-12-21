# RC Assistant for macOS

A standalone, lightweight native Swift + AppKit companion window for the RemoteCompanion Assistant. No Electron, no `WKWebView`, no background daemon, and no menu bar item.

Built with modern macOS 26/27 AppKit styling (floating Liquid Glass sidebar via `NSSplitViewItem`, `NSGlassEffectView` floating composer, `NSButton.BezelStyle.glass` controls, continuous corners, and soft scroll edges) with an adaptive monochrome graphite light and dark palette and `NSVisualEffectView` fallback on macOS 14–15.

## Features

- **Normal Dock / window app** (`LSUIElement = false`, `NSApplication.ActivationPolicy.regular`), autosaved window frame (default `920×720`, min `740×540`, max `1240×1100`), hidden title, unified compact toolbar, movable background.
- **Sidebar**: New Chat (`⌘N`), brand mark, live conversation filter with clear button, recent chats table with hover/selection pill, click-to-open, right-click delete, live count, connection status dot / active device label, and Settings gear (`⌘,`).
- **Rich native transcript**: `NSTextView` + custom `NSLayoutManager` (`RCTranscriptLayoutManager`) rendering user turns, Assistant replies, per-step `✓` / `✕` checklist, rounded monospaced command pills, quoted output cards with left accent bars, alternatives, humanized player JSON (`humanizePlayerOutput`), and transport error guidance — all 100% selectable and copyable.
- **Floating glass composer**: growing multiline input (`Return` sends, `⇧Return` inserts newline, `↑`/`↓` walks prompt history across chats with draft stash), device switcher pill (`rc`, `rc-ipad`, and `PATH` wrappers), circular send button, and phase status strip.
- **Single-instance CLI & URL scheme**: registers `rcassistant://ask?q=...` and includes `cli/rc-assistant` so running `rc-assistant` focuses or opens the window and `rc-assistant "what's playing"` opens it and submits the prompt immediately.
- **Zero idle CPU**: strictly event-driven. A lightweight progress/elapsed timer runs only while an `rc ask --json` subprocess is active and stops immediately on completion or timeout (`55s` subprocess timeout, `75s` stale-pending recovery).
- **Settings sheet**: choose whether a fresh launch starts on a new chat, edit the `rc` command path (with Browse…), inspect/reveal the data folder, open `rc-assistant.log`, view history counts, and clear saved conversations.

## Shortcuts

| Shortcut | Action |
| --- | --- |
| `⌘N` | New chat |
| `⌘,` | Settings |
| `⌘⇧C` | Copy current transcript as Markdown |
| `⌃⌘S` | Toggle sidebar |
| `Return` | Send prompt |
| `⇧Return` | Insert newline |
| `↑` / `↓` | Browse prompt history (with draft stash) |

## CLI Usage

```bash
rc-assistant                          # open or focus the window
rc-assistant "what's playing"         # open/focus and send immediately
rc-assistant --ask "turn on focus"    # explicit flag form
rc-assistant --print-url "hi there"   # print the rcassistant:// URL without launching
```

Set `RC_ASSISTANT_APP` to target a non-default `.app` bundle location (otherwise checks `/Applications/RC Assistant.app`, `~/Applications/RC Assistant.app`, then `tools/mac-rc-assistant/build/RC Assistant.app`).

Inline trailing device routing works automatically when local wrappers are present (for example, `what's playing on ipad?` or `pause on the iphone`).

## Build, Test, and Install

```bash
# Build standalone app bundle (does not install system-wide)
./tools/mac-rc-assistant/build.sh

# Run offline tests against a mock rc binary (no phone required)
./tools/mac-rc-assistant/test.sh

# Optional: preview or perform install into /Applications and /usr/local/bin
./tools/mac-rc-assistant/install.sh --dry-run
./tools/mac-rc-assistant/install.sh
```

`install.sh` accepts `--app-dir <dir>`, `--bin-dir <dir>`, `--no-cli`, and `--dry-run`.

## Data and Logs

- Conversations & config: `~/Library/Application Support/com.saihgupr.rcassistant/state.json` (locked with `flock`, written atomically via temp file + `rename`)
- Log file: `~/Library/Logs/rc-assistant.log`
- Environment overrides (useful for tests): `RC_ASSISTANT_STATE_DIR`, `RC_ASSISTANT_BIN`, `RC_ASSISTANT_LOG_PATH`, `RC_ASSISTANT_APP`

## Structure

```text
tools/mac-rc-assistant/
├── Info.plist
├── build.sh
├── install.sh
├── test.sh
├── cli/rc-assistant
├── Sources/
│   ├── Core/     # Pure Foundation backend, storage, runner, formatting, launch parser
│   └── App/      # Native Swift + AppKit UI (macOS 26/27 Liquid Glass + 14/15 fallback)
└── Tests/
    └── RCAssistantTests.swift
```

Icons (`AppIcon.icns`) and the sidebar/welcome brand mark (`rc-mark.png`) are generated/copied at build time from `tools/mac-rc-assistant/Resources/icon.png` and `tools/mac-rc-assistant/Resources/rc-mark.png`.
