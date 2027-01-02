#!/bin/bash
# Offline checks for the rc chat terminal UI, lifted straight out of `rc`.
#
# The TUI is part of the `rc` script, so the checks read the block between its
# markers and source that: what runs here is the code that ships, byte for byte.
# Nothing here talks to a phone: rc_send_command is replaced by a stub.
#
# Run it with:  ./tools/test_rc_chat_tui.sh
# or:           bash tools/test_rc_chat_tui.sh
# It needs bash 3.2 or newer and no other tools.

cd "$(dirname "$0")/.." || exit 1
rc_file="./rc"

if [ ! -f "$rc_file" ]; then
    echo "no rc script at $rc_file"
    exit 1
fi

tmp="$(mktemp "${TMPDIR:-/tmp}/rc-chat-test.XXXXXX")" || exit 1
trap 'rm -f "$tmp" "$tmp.body"' EXIT

sed -n '/# >>> rc chat tui: text measures/,/# <<< rc chat tui: loop/p' "$rc_file" > "$tmp"
if ! grep -q "rc_tui_vis_width()" "$tmp"; then
    echo "no TUI block found in $rc_file: nothing to check"
    exit 1
fi

passed=0
failed=0

# ok <name> <actual> <expected>
ok() {
    if [ "$2" = "$3" ]; then
        passed=$((passed + 1))
    else
        failed=$((failed + 1))
        printf 'FAIL %s\n     got  [%s]\n     want [%s]\n' "$1" "$2" "$3"
    fi
}

# ok_contains <name> <text> <part>
ok_contains() {
    case "$2" in
        *"$3"*) passed=$((passed + 1)) ;;
        *)
            failed=$((failed + 1))
            printf 'FAIL %s\n     missing [%s] in [%s]\n' "$1" "$3" "$2"
            ;;
    esac
}

# ok_lacks <name> <text> <part>
ok_lacks() {
    case "$2" in
        *"$3"*)
            failed=$((failed + 1))
            printf 'FAIL %s\n     unexpected [%s]\n' "$1" "$3"
            ;;
        *) passed=$((passed + 1)) ;;
    esac
}

# Strip every escape sequence: what a reader sees.
plain() {
    printf '%s' "$1" | sed $'s/\033\\[[0-9;?]*[A-Za-z]//g'
}

# Source the block, with a fixed width and no connection to any phone.
load() {
    # rc_tui_main pins the locale to C so slices are byte offsets, as the
    # cursor is. The checks need the same locale.
    LC_ALL=C
    ASK_TUI=1
    IP=127.0.0.1
    ASK_STARTED_AT=$(date +%s)
    ASK_TURNS=0
    ASK_DRY_RUN=0
    ASK_JSON=0
    RC_TUI_HIST=()
    RC_TUI_TURNS=()
    TUI_INT=0
    TUI_RESIZED=0
    RC_TUI_HIST_FILE=""
    # shellcheck disable=SC1090
    . "$tmp"
    rc_tui_style_init
    rc_tui_cols() { printf '%s' "$TEST_COLS"; }
    TEST_COLS=100
}

load

# --- visible width --------------------------------------------------------

ok "width plain" "$(rc_tui_vis_width "abc")" 3
ok "width empty" "$(rc_tui_vis_width "")" 0
ok "width colour ignored" "$(rc_tui_vis_width $'\033[31mred\033[0m')" 3
ok "width bold muted ignored" "$(rc_tui_vis_width $'\033[1;90m muted \033[0m')" 7
ok "width box drawing" "$(rc_tui_vis_width "──────")" 6
ok "width dot and chevron" "$(rc_tui_vis_width "› ● ✕ ▲")" 7
ok "width accented latin" "$(rc_tui_vis_width "café")" 4
ok "width wide cjk counts two" "$(rc_tui_vis_width "日本語")" 6
ok "width braille spinner" "$(rc_tui_vis_width "⠋⠙⠹")" 3
ok "width powerline arrow" "$(rc_tui_vis_width "→")" 1
ok "width control zero" "$(rc_tui_vis_width $'a\tb')" 2

# --- truncation and columns -----------------------------------------------

ok "truncate keeps short" "$(rc_tui_truncate "short" 10)" "short"
ok "truncate fits exactly" "$(rc_tui_truncate "12345" 5)" "12345"
ok "truncate marks the cut" "$(rc_tui_truncate "a very long sentence here" 10)" "a very lo…"
ok "truncate counts the ellipsis" "$(rc_tui_vis_width "$(rc_tui_truncate "a very long sentence here" 10)")" 10
ok "truncate wide chars" "$(rc_tui_truncate "日本語日本語" 7)" "日本語…"
ok "truncate zero width" "$(rc_tui_truncate "abc" 0)" ""
ok "split columns fits" "$(rc_tui_split_cols "hello" 10)" "hello"
ok "split columns rest" "$(rc_tui_split_cols "hello world" 5)" "hello"

# --- wrapping -------------------------------------------------------------

rows_of() {
    rc_tui_wrap_text "$1" "$2" | wc -l | tr -d ' '
}
ok "wrap words" "$(rc_tui_wrap_text "decrease volume five percent and then check the battery" 20 | tr '\n' '|')" \
    "decrease volume five|percent and then|check the battery|"
ok "wrap long word cut" "$(rc_tui_wrap_text "aaaaaaaaaaaaaaaaaaaaaaa bb" 10 | tr '\n' '|')" \
    "aaaaaaaaaa|aaaaaaaaaa|aaa bb|"
ok "wrap wide word cut" "$(rc_tui_wrap_text "日本語日本語日本語 x" 8 | tr '\n' '|')" \
    "日本語日|本語日本|語 x|"
ok "wrap keeps every word" "$(rc_tui_wrap_text "one two three four five six" 7 | tr '\n' ' ' | tr -s ' ')" "one two three four five six "
ok "wrap empty line kept" "$(rc_tui_wrap_text $'a\n\nb' 10 | tr '\n' '|')" "a||b|"

# --- footers --------------------------------------------------------------

rc_tui_style_init
ok "duration seconds" "$(rc_tui_duration 42)" "42s"
ok "duration minutes" "$(rc_tui_duration 754)" "12m 34s"
ok "duration hours" "$(rc_tui_duration 3700)" "1h 01m"
ok "duration zero" "$(rc_tui_duration 0)" "0s"
ok "duration bad input" "$(rc_tui_duration "")" "0s"
ok "sub second" "$(rc_tui_duration_sub 600)" "0.6s"
ok "sub second long" "$(rc_tui_duration_sub 1100)" "1.1s"
ok "sub second zero" "$(rc_tui_duration_sub 0)" "0.0s"
ok "footer right full" "$(rc_tui_footer_right 60)" "Tab complete · ↑↓ history · ^R · /help"
ok "footer right shorter" "$(rc_tui_footer_right 30)" "Tab · ↑↓ · /help"
ok "footer right 20 cols" "$(rc_tui_footer_right 20)" "Tab · ↑↓ · /help"
ok "footer right minimal" "$(rc_tui_footer_right 5)" "/help"
ok "footer right dropped" "$(rc_tui_footer_right 2)" ""
ok "footer right wide fits all" "$(rc_tui_footer_right 70)" "Tab complete · ↑↓ history · ^R · /help"
ASK_TURNS=3
ASK_STARTED_AT=$(( $(date +%s) - 90 ))
ok "footer left" "$(rc_tui_footer_left)" "3 done · 1m 30s"
ok "footer fits width" "$(rc_tui_vis_width "$(rc_tui_justify "$(rc_tui_footer_left)" "$(rc_tui_footer_right 60)" 60)")" 60

# --- justification and the rule ------------------------------------------

TEST_COLS=60
ok "justify fills exactly" "$(rc_tui_vis_width "$(rc_tui_justify "open Music  open com.apple.Music" "1.1s" 60)")" 60
ok_contains "justify keeps right and cuts left" "$(plain "$(rc_tui_justify "a fairly long description of something" "12.4s" 30)")" "… 12.4s"
ok "justify keeps right within width" "$(rc_tui_vis_width "$(rc_tui_justify "a fairly long description of something" "12.4s" 30)")" 30
ok "justify drops right when it would take half" "$(plain "$(rc_tui_justify "left" "a very long right side" 20)")" "left"
ok "justify no right pads nothing" "$(rc_tui_justify "x" "" 20)" "x"
ok "rule width" "$(rc_tui_vis_width "$(rc_tui_rule)")" 60
ok "rule repeated" "$(rc_tui_repeat "─" 5)" "─────"
ok "repeat zero" "$(rc_tui_repeat "x" 0)" ""

# --- the composer ---------------------------------------------------------

TEST_COLS=80
TUI_BUF="open safari"; TUI_CUR=11; TUI_DONE=0; RC_TUI_MATCHES=()
ok "prompt rows one" "$(rc_tui_prompt_rows)" "1"
ok "composer rows" "$(rc_tui_composer_rows)" "4"
TUI_BUF="$(printf 'x%.0s' $(seq 1 90))"
ok "prompt wraps to two rows" "$(rc_tui_prompt_rows)" "2"
ok "composer grows with the prompt" "$(rc_tui_composer_rows)" "5"
TUI_BUF="/hi"; TUI_CUR=3
rc_tui_command_matches "$TUI_BUF"
ok "slash match" "${RC_TUI_MATCHES[*]}" "/history"
ok "suggestion adds a row" "$(rc_tui_composer_rows)" "5"
TUI_BUF=""; TUI_CUR=0
rc_tui_command_matches "$TUI_BUF"
ok "no match without slash" "${#RC_TUI_MATCHES[@]}" "0"

# --- slash-command dispatch ----------------------------------------------

# A stub phone: records the command and returns a canned reply.
STUB_LOG="$tmp.body"
: > "$STUB_LOG"
rc_send_command() {
    printf '%s\n' "$1" >> "$STUB_LOG"
    case "$1" in
        *bad*) printf 'Error: Could not understand the request\n' ;;
        *safari*) printf 'Open Safari  [open com.apple.mobilesafari]\nSafari opened\n' ;;
        *status*) printf 'RC Assistant\n  allowUnlock: off\n' ;;
        *) printf 'Done\n' ;;
    esac
}
rc_ask_build_flags() { printf ''; }

asked=0
rc_tui_exec() { asked=$((asked + 1)); RC_SEND_RESPONSE="Done"; RC_SEND_STATUS=0; RC_SEND_MS=100; TUI_CANCEL=0; }

# /repeat with nothing to repeat says so and asks nothing.
TUI_LAST_PROMPT=""
: > "$STUB_LOG"
out=$(rc_tui_slash "/repeat" 2>&1)
ok "repeat with nothing" "$asked" "0"
ok_contains "repeat says nothing to repeat" "$(plain "$out")" "nothing to repeat"

# /repeat runs the previous prompt again.
TUI_LAST_PROMPT="open safari"
rc_tui_slash "/repeat" >/dev/null 2>&1
ok "repeat asks once" "$asked" "1"

# /quit leaves, /clear clears, /status asks the phone.
TUI_EXIT=0; rc_tui_slash "/quit" >/dev/null 2>&1
ok "quit sets exit" "$TUI_EXIT" "1"
TUI_EXIT=0
rc_tui_slash "/exit" >/dev/null 2>&1
ok "exit sets exit" "$TUI_EXIT" "1"
TUI_EXIT=0
out=$(rc_tui_slash "/nope" 2>&1)
ok_contains "unknown slash command is named" "$(plain "$out")" "no such command"
ok "unknown command does not exit" "$TUI_EXIT" "0"

# --- history --------------------------------------------------------------

RC_TUI_HIST=()
rc_tui_hist_add "open safari"
rc_tui_hist_add "open safari"
ok "consecutive duplicate skipped" "${#RC_TUI_HIST[@]}" "1"
rc_tui_hist_add "decrease volume 5%"
rc_tui_hist_add "open safari"
ok "later repeat kept" "${#RC_TUI_HIST[@]}" "3"
TUI_BUF=""; TUI_CUR=0; TUI_HIST_IDX=${#RC_TUI_HIST[@]}; TUI_HIST_STASH=""
rc_tui_hist_up; ok "up newest" "$TUI_BUF" "open safari"
rc_tui_hist_up; ok "up older" "$TUI_BUF" "decrease volume 5%"
rc_tui_hist_up; ok "up oldest" "$TUI_BUF" "open safari"
rc_tui_hist_up; ok "up clamped" "$TUI_BUF" "open safari"
TUI_BUF="draft in progress"; TUI_CUR=17
TUI_HIST_IDX=${#RC_TUI_HIST[@]}; TUI_HIST_STASH=""
rc_tui_hist_up
ok "up keeps the draft aside" "$TUI_HIST_STASH" "draft in progress"
rc_tui_hist_down
ok "down past the newest restores the draft" "$TUI_BUF" "draft in progress"
ok "history file not written without a path" "$RC_TUI_HIST_FILE" ""

# --- the editor -----------------------------------------------------------

TUI_BUF="open the music app"; TUI_CUR=${#TUI_BUF}
ok "word left from end" "$(rc_tui_word_left "$TUI_BUF" "$TUI_CUR")" 15
ok "word left twice" "$(rc_tui_word_left "$TUI_BUF" 15)" 9
ok "word left from start" "$(rc_tui_word_left "$TUI_BUF" 0)" 0
ok "word right from start" "$(rc_tui_word_right "$TUI_BUF" 0)" 4
ok "word right from end" "$(rc_tui_word_right "$TUI_BUF" "${#TUI_BUF}")" "${#TUI_BUF}"

TUI_BUF="café"; TUI_CUR=${#TUI_BUF}
rc_tui_backspace
ok "backspace removes a whole wide char" "$TUI_BUF" "caf"
TUI_BUF="a→b"; TUI_CUR=1
rc_tui_delete
ok "delete removes a whole wide char" "$TUI_BUF" "ab"

TUI_BUF="open"; TUI_CUR=2
rc_tui_insert "X"
ok "insert at cursor" "$TUI_BUF" "opXen"
ok "insert moves the cursor past it" "$TUI_CUR" 3

# --- key handling ---------------------------------------------------------

rc_tui_hist_add "next watch face"
TUI_BUF=""; TUI_CUR=0; TUI_DONE=0; TUI_CTRL_C_ARMED=0; TUI_HINT=""
TUI_HIST_IDX=${#RC_TUI_HIST[@]}; TUI_HIST_STASH=""; RC_TUI_MATCHES=()
rc_tui_handle_key $'\r'
ok "enter submits" "$TUI_DONE" "1"

TUI_DONE=0
rc_tui_handle_key $'\x03'
ok "ctrl-c on empty asks twice" "$TUI_CTRL_C_ARMED" "1"
ok "ctrl-c does not leave yet" "$TUI_EXIT" "0"
ok_contains "ctrl-c gives a hint" "$TUI_HINT" "Ctrl+C"
rc_tui_handle_key $'\x03'
ok "ctrl-c twice leaves" "$TUI_EXIT" "1"

TUI_BUF="typo"; TUI_CUR=4; TUI_DONE=0; TUI_EXIT=0; TUI_CTRL_C_ARMED=0
rc_tui_handle_key $'\x03'
ok "ctrl-c clears a typed buffer" "$TUI_BUF" ""
ok "ctrl-c with text stays" "$TUI_EXIT" "0"

TUI_BUF="open"; TUI_CUR=4; TUI_EXIT=0; TUI_CTRL_C_ARMED=1
rc_tui_handle_key "x"
ok "typing disarms the hint" "$TUI_CTRL_C_ARMED" "0"
ok "licking a letter appends" "$TUI_BUF" "openx"

TUI_BUF="ab"; TUI_CUR=2; TUI_DONE=0
rc_tui_handle_key $'\x01'
ok "ctrl-a to start" "$TUI_CUR" "0"
rc_tui_handle_key $'\x05'
ok "ctrl-e to end" "$TUI_CUR" 2
TUI_BUF="hello world"; TUI_CUR=11
rc_tui_handle_key $'\x17'
ok "ctrl-w kills a word" "$TUI_BUF" "hello "
TUI_BUF="junk"; TUI_CUR=4
rc_tui_handle_key $'\x15'
ok "ctrl-u kills the line" "$TUI_BUF" ""

# Tab completes a slash command, then a history entry.
TUI_BUF="/his"; TUI_CUR=4; RC_TUI_MATCHES=()
rc_tui_command_matches "$TUI_BUF"
rc_tui_handle_key $'\t'
ok "tab completes a command" "$TUI_BUF" "/history"
TUI_BUF="dec"; TUI_CUR=3; RC_TUI_MATCHES=()
rc_tui_handle_key $'\t'
ok "tab completes from history" "$TUI_BUF" "decrease volume 5%"

# Ghost text: only at the end of the line, and never for an exact match.
TUI_BUF="dec"; TUI_CUR=3
ok "ghost text appended" "$(plain "$(rc_tui_prompt_text 40)")" "decrease volume 5%"
ok_contains "ghost text is coded dim" "$(rc_tui_prompt_text 40)" "$TUI_DIM"
TUI_BUF="open"; TUI_CUR=2
ok "no ghost text mid line" "$(plain "$(rc_tui_prompt_text 40)")" "open"
ok_lacks "mid line has no dim span" "$(rc_tui_prompt_text 40)" "$TUI_DIM"
TUI_BUF="decrease volume 5%"; TUI_CUR=18
ok "no ghost text when exact" "$(plain "$(rc_tui_prompt_text 40)")" "decrease volume 5%"
TUI_BUF="op"; TUI_CUR=2
rc_tui_handle_key $'\t'
ok "tab accepts the ghost text" "$TUI_BUF" "open safari"
TUI_BUF="op"; TUI_CUR=2
rc_tui_right
ok "right arrow at end of line accepts it" "$TUI_BUF" "open safari"
TUI_BUF="dec"; TUI_CUR=1
TUI_HIST_IDX=${#RC_TUI_HIST[@]}
rc_tui_right
ok "right arrow mid line just moves" "$TUI_BUF" "dec"
ok "right arrow mid line moves one char" "$TUI_CUR" "2"

# --- turn formatting ------------------------------------------------------

TEST_COLS=80
show() {
    local f
    f=$(mktemp "$tmp.out.XXXXXX")
    "$@" 2>"$f"
    plain "$(cat "$f")"
    rm -f "$f"
}

out=$(show rc_tui_result_line "$TUI_OK" "$TUI_GREEN" "Open Music" "open com.apple.Music" 1100)
ok_contains "result has the title" "$out" "Open Music"
ok_contains "result has the command" "$out" "open com.apple.Music"
ok_contains "result has the duration" "$out" "1.1s"
ok_lacks "result has no chevrons" "$out" "❯"
ok_lacks "result has no brackets" "$out" "["
ok "result line fits" "$(rc_tui_vis_width "$(show rc_tui_result_line "$TUI_OK" "$TUI_GREEN" "Open Music" "open com.apple.Music" 1100)")" 80

out=$(show rc_tui_result_line "$TUI_FAIL" "$TUI_RED" "Could not understand the request" "" 300)
ok_contains "failure glyph" "$out" "✕"
ok_contains "failure title" "$out" "Could not understand the request"

out=$(show rc_tui_render_reply "$(printf 'Open Safari  [open com.apple.mobilesafari]\nSafari opened')" 900 0)
ok_contains "reply title" "$out" "Open Safari"
ok_contains "reply command" "$out" "open com.apple.mobilesafari"
ok_contains "reply output under the rail" "$out" "│ Safari opened"
ok "one result row per step" "$(printf '%s\n' "$out" | grep -c "●")" "1"

out=$(show rc_tui_render_reply "$(printf 'Turn on DND and set brightness to 20%%  [dnd on]\nSet brightness to 20%%  [brightness 20]')" 2100 0)
ok "two steps become two rows" "$(printf '%s\n' "$out" | grep -c "●")" "2"

out=$(show rc_tui_render_reply "$(printf 'Error: Could not understand the request')" 300 0)
ok_contains "error shown in red" "$out" "✕ Could not understand the request"

out=$(show rc_tui_render_reply "$(printf '[dry-run] Open Safari  [open com.apple.mobilesafari]')" 600 0)
ok_contains "dry-run glyph" "$out" "▲ Open Safari"
ok_lacks "dry-run tag dropped" "$out" "[dry-run]"

out=$(show rc_tui_render_reply "$(printf 'Done')" 100 0)
ok "plain reply is one row" "$(printf '%s\n' "$out" | grep -c "●")" "1"
ok_lacks "plain reply has no rail" "$out" "│"

# Long output folds into a hint that names /last.
LONG=$(printf 'line %s\n' $(seq 1 40))
out=$(show rc_tui_render_reply "Step  [cmd]
$LONG" 400 0)
ok_contains "long output folds" "$out" "more · /last for all"
ok "output stays within the cap" "$(printf '%s\n' "$out" | grep -c "│ line")" "$TUI_OUTPUT_MAX"

# Cancelled turns are amber, not a failure.
out=$(show rc_tui_render_reply "Command cancelled" 200 2)
ok_contains "cancelled glyph" "$out" "▲ Command cancelled"

# --- the composer keeps one block on screen ------------------------------

# The composer's clear is checked by what it emits: one wipe per row it drew,
# and the cursor left on the block's first row.
TEST_COLS=40
TUI_BUF="open safari"; TUI_CUR=11; RC_TUI_MATCHES=()
TUI_DRAWN_ROWS=0; TUI_CUR_ROW=0; ASK_TURNS=2
drawn=$(mktemp "$tmp.out.XXXXXX")
rc_tui_composer_draw > "$drawn" 2>&1
ok "draw sets the row count" "$TUI_DRAWN_ROWS" "4"
ok "draw ends on the prompt row" "$TUI_CUR_ROW" "2"
ok_lacks "no opening box corner" "$(cat "$drawn")" "╭"
ok_lacks "no closing box corner" "$(cat "$drawn")" "╯"
ok_lacks "no bracket glyphs in the composer" "$(plain "$(cat "$drawn")")" "["
# Nothing the draw prints ends with a newline: a newline on the last row of
# the screen would scroll the block out of reach of the next erase.
if tr -d '\000' < "$drawn" | tail -c 1 | od -An -tx1 | grep -q "0a"; then
    failed=$((failed + 1))
    echo "FAIL draw does not end with a newline"
else
    passed=$((passed + 1))
fi
# One erase after a draw clears each of the four rows once.
one=$(mktemp "$tmp.out.XXXXXX")
{
    rc_tui_composer_draw
    rc_tui_composer_erase
} > "$one" 2>&1
ok "erase clears four rows after four were drawn" "$(grep -o $'\033\\[2K' "$one" | wc -l | tr -d ' ')" "8"
ok "erase leaves the row count at zero" "$TUI_DRAWN_ROWS" "0"
rm -f "$one"
# An erase with nothing drawn is a no-op.
TUI_BUF=""; TUI_CUR=0; TUI_DRAWN_ROWS=0; TUI_CUR_ROW=0
quiet=$(mktemp "$tmp.out.XXXXXX")
rc_tui_composer_erase > "$quiet" 2>&1
ok "erase with nothing drawn prints nothing" "$(cat "$quiet")" $'\r'
rm -f "$quiet"
rm -f "$drawn"

# --- the repaint is a single write, and the ghost counts in its rows --------

TEST_COLS=40
TUI_BUF="op"; TUI_CUR=2; RC_TUI_MATCHES=()
TUI_HIST_IDX=${#RC_TUI_HIST[@]}; TUI_HIST_STASH=""
rc_tui_hist_add "open safari and something very long to wrap the prompt"
TUI_BUF="op"; TUI_CUR=2; RC_TUI_MATCHES=()
rep=$(mktemp "$tmp.out.XXXXXX")
rc_tui_repaint > "$rep" 2>&1
ok "repaint hides the cursor while it swaps" "$(head -c 6 "$rep")" $'\033[?25l'
if tail -c 6 "$rep" | grep -q $'\033\[?25h'; then
    passed=$((passed + 1))
else
    failed=$((failed + 1))
    echo "FAIL repaint shows the cursor again at the end"
fi
ok_lacks "repaint never prints between the erase and the draw" "$(cat "$rep")" $'\033[?25h\033[?25l'
rules=$(tr -cd '\n' < "$rep" | wc -c | tr -d ' ')
ok "repaint prints one block (5 rows)" "$rules" "4"
ok "a long ghost wraps the prompt to two rows" "$(rc_tui_prompt_rows)" "2"
test="$(rc_tui_vis_width "$(rc_tui_rule)")"
ok "rule is cached for the width" "$test" "40"
rm -f "$rep"

# --- the header is printed once, and only once ---------------------------

TEST_COLS=80
hdr=$(mktemp "$tmp.out.XXXXXX")
rc_tui_print_header 2>"$hdr"
lines=$(grep -c "rc chat" "$hdr")
ok "header is one line" "$lines" "1"
ok "header fits the width" "$(rc_tui_vis_width "$(cat "$hdr" | head -1)")" "80"
ok_contains "header names the target" "$(plain "$(cat "$hdr")")" "this iPhone"
ok_contains "header points at help" "$(plain "$(cat "$hdr")")" "/help for shortcuts"
rm -f "$hdr"

# --- summary --------------------------------------------------------------

echo "rc chat tui: $passed passed, $failed failed"
[ "$failed" -eq 0 ]
