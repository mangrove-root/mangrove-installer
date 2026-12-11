#!/bin/bash
# The installer's screens, in plain bash so they run on the bare Arch live ISO with nothing installed.
# Sourced, not run. On a text console it sets the palette and a larger font; in a terminal it uses
# that terminal's own colours. Only 16-colour codes, because the console can't draw anything else.
#
# tui_pick and tui_input leave the answer in REPLY_VALUE and return 2 when you press Esc to go back.

TUI_STEP=
TUI_BODY=()
# the top of every screen: the wordmark, then the rest of the title quieter beside it
TUI_TITLE=${TUI_TITLE:-MANGROVE}
TUI_ERROR=
TUI_WORDMARK=(
    '█▀▄▀█ ▄▀▀▀▄ █▄  █ ▄▀▀▀▀ █▀▀▀▄ ▄▀▀▀▄ █   █ █▀▀▀▀'
    '█   █ █▀▀▀█ █ ▀▄█ █ ▀▀█ █▀▀▀▄ █   █  █ █  █▀▀'
    '▀   ▀ ▀   ▀ ▀   ▀  ▀▀▀  ▀   ▀  ▀▀▀    ▀   ▀▀▀▀▀'
)
TUI_CONSOLE=0
[[ ${TERM:-} = linux ]] && TUI_CONSOLE=1
# The console's fonts have full blocks but no half blocks (▀▄), so there each line of the
# wordmark becomes two rows of full blocks: the same shape at twice the height.
TUI_LOGO=("${TUI_WORDMARK[@]}")
if ((TUI_CONSOLE)); then
    TUI_LOGO=()
    for _line in "${TUI_WORDMARK[@]}"; do
        _top=${_line//▀/█}
        _bottom=${_line//▄/█}
        TUI_LOGO+=("${_top//▄/ }" "${_bottom//▀/ }")
    done
    # the last line is all ▀, so its lower row is empty
    [[ -n ${TUI_LOGO[-1]// /} ]] || unset 'TUI_LOGO[-1]'
    unset _line _top _bottom
fi

tui_open() {
    if ((TUI_CONSOLE)); then
        # Rosé Pine Moon, the default theme; grey (slot 8) lifted to 4.8:1 on the card so it reads
        local i colours=(232136 eb6f92 9ccfd8 f6c177 2a273f c4a7e7 ea9a97 e0def4 9693ad eb6f92 9ccfd8 f6c177 3e8fb0 c4a7e7 ea9a97 e0def4)
        for i in "${!colours[@]}"; do
            printf '\033]P%X%s' "$i" "${colours[$i]}"
        done
        # a larger font on a large screen; if it isn't there, the current one stays
        local columns=$(stty size </dev/tty 2>/dev/null | cut -d' ' -f2)
        if [[ -n $columns ]] && command -v setfont >/dev/null; then
            if ((columns >= 180)); then
                setfont ter-v32b 2>/dev/null || true
            elif ((columns >= 120)); then
                setfont ter-v22b 2>/dev/null || true
            fi
        fi
    else
        printf '\033[?1049h'
    fi
    printf '\033[?25l'
    TUI_OPEN=1
}

tui_close() {
    [[ ${TUI_OPEN:-0} = 1 ]] || return 0
    printf '\033[0m\033[?25h'
    if ((TUI_CONSOLE)); then
        printf '\033]R\033[2J\033[H'
    else
        printf '\033[?1049l'
    fi
    TUI_OPEN=0
}

tui_size() {
    local size
    size=$(stty size </dev/tty 2>/dev/null) || size="24 80"
    TUI_ROWS=${size% *}
    TUI_COLS=${size#* }
    # the text column; the card around it adds 3 on each side
    TUI_W=$((TUI_COLS - 10 < 70 ? TUI_COLS - 10 : 70))
    TUI_X=$(((TUI_COLS - TUI_W) / 2 + 1))
    # the wordmark ends on TUI_Y's line, with the card's border just above it
    local logo=${#TUI_LOGO[@]}
    TUI_Y=$(((TUI_ROWS - 25 - logo) / 2 + logo + 1))
    ((TUI_Y >= logo + 1)) || TUI_Y=$((logo + 1))
    # how many rows of a list fit between the heading and the footer
    TUI_H=$((TUI_ROWS - TUI_Y - 10))
    ((TUI_H <= 12)) || TUI_H=12
}

# colours
# On the console the card is its own shade (palette slot 4); in a terminal it's only a border.
_bg() { ((TUI_CONSOLE)) && printf '\033[44m'; return 0; }
_reset() { printf '\033[0m'; _bg; printf '\033[37m'; }
_muted() { printf '\033[90m'; }
_accent() { printf '\033[35m'; }
_good() { printf '\033[32m'; }
_bad() { printf '\033[31m'; }
_warn() { printf '\033[33m'; }
_bold() { printf '\033[1m'; }

_at() { printf '\033[%d;%dH' "$1" "$2"; }

# text cut to fit, so a long line never wraps and breaks the layout
_fit() { # text width
    local text=$1
    ((${#text} <= $2)) || text=${text:0:$(($2 - 1))}…
    printf '%s' "$text"
}

_line() { # row text
    _at "$1" "$TUI_X"
    _fit "$2" "$TUI_W"
}

# the top of every screen: name, step, rule, title and one or more lines under it
# The card every screen sits on: a border, filled on the console. Square corners: the console font has no rounded ones.
_card() {
    local top=$((TUI_Y - ${#TUI_LOGO[@]})) bottom=$((TUI_Y + 10 + TUI_H)) left=$((TUI_X - 3)) inner=$((TUI_W + 4)) row fill
    printf -v fill '%*s' "$inner" ''
    # the border's own cells stay the screen's colour, or their unlit half shows as a band outside it
    local edge='' inside=''
    ((TUI_CONSOLE)) && edge=$'\033[40m' inside=$'\033[44m'
    _reset
    _muted
    _at "$top" "$left"
    printf '%s┌%s┐' "$edge" "${fill// /─}"
    for ((row = top + 1; row < bottom; row++)); do
        _at "$row" "$left"
        printf '%s│%s%s%s│' "$edge" "$inside" "$fill" "$edge"
    done
    _at "$bottom" "$left"
    printf '%s└%s┘' "$edge" "${fill// /─}"
    _reset
}

# The top of every screen: name, step, a rule that fills with the accent as the steps go by, title and subtitle.
tui_head() { # title [subtitle]
    TUI_SHOWN=1
    tui_size
    printf '\033[0m'
    ((TUI_CONSOLE)) && printf '\033[40m'
    printf '\033[2J'
    _card
    local y=$TUI_Y rule done=0 i
    local rest=''
    [[ $TUI_TITLE != *' '* ]] || rest=${TUI_TITLE#* }
    # the wordmark, the kompaktblk figlet font, as on the login screen and the website
    _accent
    for i in "${!TUI_LOGO[@]}"; do
        _at "$((y - ${#TUI_LOGO[@]} + 1 + i))" "$TUI_X"
        printf '%s' "${TUI_LOGO[$i]}"
    done
    _reset
    if [[ -n $rest ]] && ((TUI_W >= ${#TUI_WORDMARK[0]} + 3 + ${#rest})); then
        _muted
        _at "$y" "$((TUI_X + ${#TUI_WORDMARK[0]} + 3))"
        printf '%s' "$rest"
        _reset
    fi
    if [[ -n $TUI_STEP ]]; then
        _muted
        _at "$((y - ${#TUI_LOGO[@]} + 1))" "$((TUI_X + TUI_W - ${#TUI_STEP}))"
        printf '%s' "$TUI_STEP"
        _reset
    fi
    if [[ $TUI_STEP =~ ^([0-9]+)\ of\ ([0-9]+)$ ]]; then
        done=$((TUI_W * BASH_REMATCH[1] / BASH_REMATCH[2]))
    fi
    _at "$((y + 1))" "$TUI_X"
    printf -v rule '%*s' "$done" ''
    _accent
    printf '%s' "${rule// /─}"
    printf -v rule '%*s' "$((TUI_W - done))" ''
    _muted
    printf '%s' "${rule// /─}"
    _reset
    _bold
    _line "$((y + 3))" "$1"
    _reset
    _muted
    _line "$((y + 4))" "${2:-}"
    _reset
    TUI_ROW=$((y + 6))
    local line
    for line in "${TUI_BODY[@]}"; do
        _line "$TUI_ROW" "$line"
        ((TUI_ROW += 1))
    done
    ((${#TUI_BODY[@]} == 0)) || ((TUI_ROW += 1))
}

# Keys at the bottom, given as "key what   key what": each key stands out from what it does.
tui_foot() { # keys
    local rest=$1 part
    _at "$((TUI_Y + 7 + TUI_H + 2))" "$TUI_X"
    while [[ -n $rest ]]; do
        part=${rest%%   *}
        [[ $rest = *'   '* ]] && rest=${rest#*   } || rest=''
        _accent
        _bold
        printf '%s' "${part%% *}"
        _reset
        _muted
        [[ $part != *' '* ]] || printf ' %s' "${part#* }"
        [[ -z $rest ]] || printf '    '
        _reset
    done
}

tui_key() {
    local key='' rest=''
    IFS= read -rsn1 -d '' key </dev/tty || { TUI_KEY=eof; return; }
    case $key in
        $'\033')
            IFS= read -rsn2 -t 0.03 rest </dev/tty || true
            case $rest in
                '[A') TUI_KEY=up ;;
                '[B') TUI_KEY=down ;;
                '') TUI_KEY=esc ;;
                # Delete, Page Up and the like end in ~: read up to it, or it gets typed
                '['[0-9])
                    IFS= read -rs -t 0.03 -d '~' rest </dev/tty || true
                    TUI_KEY=other
                    ;;
                *) TUI_KEY=other ;;
            esac
            ;;
        $'\n' | $'\r') TUI_KEY=enter ;;
        $'\177' | $'\b') TUI_KEY=backspace ;;
        $'\t') TUI_KEY=down ;;
        *) TUI_KEY=char; TUI_CHAR=$key ;;
    esac
}

# A list: arrows or j/k and Enter. With filter=1, typing narrows the list instead.
# items are "value<TAB>label<TAB>detail"
tui_pick() { # title subtitle default filter item...
    local title=$1 subtitle=$2 default=$3 filter=$4 query='' at=0 top=0 i item value label detail
    shift 4
    local all=("$@") shown=()
    for i in "${!all[@]}"; do
        [[ ${all[$i]%%$'\t'*} = "$default" ]] && at=$i
    done
    local first=1
    while :; do
        shown=()
        for item in "${all[@]}"; do
            if [[ -z $query || ${item,,} = *"${query,,}"* ]]; then
                shown+=("$item")
            fi
        done
        ((first)) || ((${#shown[@]} == 0 || at < ${#shown[@]})) || at=$((${#shown[@]} - 1))
        first=0
        tui_head "$title" "$subtitle"
        local rows=$TUI_H
        ((rows -= (TUI_ROW - TUI_Y - 6)))
        ((filter)) && ((rows -= 2))
        ((rows >= 3)) || rows=3
        if ((filter)); then
            _at "$TUI_ROW" "$TUI_X"
            _accent
            printf '› '
            _reset
            printf '%s' "$query"
            _muted
            [[ -n $query ]] || printf 'type to search'
            _reset
            ((TUI_ROW += 2))
        fi
        ((at >= top)) || top=$at
        ((at < top + rows)) || top=$((at - rows + 1))
        ((${#shown[@]} >= rows + top)) || { top=$((${#shown[@]} - rows)); ((top >= 0)) || top=0; }
        for ((i = top; i < top + rows && i < ${#shown[@]}; i++)); do
            IFS=$'\t' read -r value label detail <<<"${shown[$i]}"
            _at "$((TUI_ROW + i - top))" "$TUI_X"
            local room=$((TUI_W - 2))
            if ((i == at)); then
                # not bold: on the console that turns black into grey
                printf '\033[45;30m'
                printf ' %-*s ' "$room" "$(_fit "$(printf '%-24s %s' "$label" "$detail")" "$room")"
                _reset
            else
                printf ' '
                _fit "$label" 24
                printf '%*s' "$((25 - ${#label} > 1 ? 25 - ${#label} : 1))" ''
                _muted
                _fit "$detail" "$((room - 26))"
                _reset
            fi
        done
        ((${#shown[@]})) || { _at "$TUI_ROW" "$TUI_X"; _muted; printf ' nothing matches'; _reset; }
        tui_foot "↑↓ move   enter pick   esc back"
        tui_key
        case $TUI_KEY in
            up) ((at == 0)) || ((at -= 1)) ;;
            down) ((at + 1 >= ${#shown[@]})) || ((at += 1)) ;;
            enter)
                if ((${#shown[@]})); then
                    REPLY_VALUE=${shown[$at]%%$'\t'*}
                    TUI_BODY=()
                    return 0
                fi
                ;;
            esc) TUI_BODY=(); return 2 ;;
            backspace) ((filter)) && query=${query%?} ;;
            char)
                if ((filter)); then
                    query+=$TUI_CHAR
                    at=0
                    top=0
                elif [[ $TUI_CHAR = j ]]; then
                    ((at + 1 >= ${#shown[@]})) || ((at += 1))
                elif [[ $TUI_CHAR = k ]]; then
                    ((at == 0)) || ((at -= 1))
                fi
                ;;
            eof) return 2 ;;
        esac
    done
}

# A line of text. A checker function, if given, gets the text and prints what's wrong with it.
tui_input() { # title subtitle default secret [checker]
    local title=$1 subtitle=$2 text=$3 secret=$4 checker=${5:-} complaint=''
    printf '\033[?25h'
    while :; do
        tui_head "$title" "$subtitle"
        local shown=$text
        if ((secret)); then
            printf -v shown '%*s' "${#text}" ''
            shown=${shown// /•}
        fi
        ((${#shown} < TUI_W - 3)) || shown=…${shown: -$((TUI_W - 4))}
        if [[ -n $complaint ]]; then
            _bad
            _line "$((TUI_ROW + 2))" "$complaint"
            _reset
        fi
        tui_foot "enter continue   esc back"
        _at "$TUI_ROW" "$TUI_X"
        _accent
        printf '› '
        _reset
        printf '%s' "$shown"
        tui_key
        case $TUI_KEY in
            enter)
                complaint=''
                [[ -z $checker ]] || complaint=$("$checker" "$text")
                if [[ -z $complaint ]]; then
                    REPLY_VALUE=$text
                    TUI_BODY=()
                    printf '\033[?25l'
                    return 0
                fi
                ;;
            esc | eof)
                TUI_BODY=()
                printf '\033[?25l'
                return 2
                ;;
            backspace) text=${text%?} ;;
            char) text+=$TUI_CHAR; complaint='' ;;
        esac
    done
}

# Waits for Enter or Esc, showing what's in TUI_BODY.
tui_note() { # title subtitle keys
    tui_head "$1" "$2"
    tui_foot "$3"
    TUI_BODY=()
    while :; do
        tui_key
        case $TUI_KEY in
            enter) return 0 ;;
            esc | eof) return 2 ;;
        esac
    done
}

# The list of steps while it all runs: each command's output goes to a log, with its last line shown.
TUI_TASKS=()
TUI_LOG=/dev/null
TUI_STARTED=$SECONDS

_tui_task_row() { # index mark colour
    _at "$((TUI_Y + 6 + $1))" "$TUI_X"
    "$3"
    printf '%s ' "$2"
    _reset
    if [[ $2 = '·' ]]; then
        _muted
    fi
    printf '%s' "${TUI_TASKS[$1]}"
    _reset
}

tui_tasks_draw() {
    tui_head "$1" "$2"
    local i
    for i in "${!TUI_TASKS[@]}"; do
        _tui_task_row "$i" '·' _muted
    done
}

_tui_detail() { # index text
    local row=$((TUI_Y + 7 + ${#TUI_TASKS[@]} + 1))
    _at "$row" "$TUI_X"
    printf '%*s' "$TUI_W" ''
    _at "$row" "$TUI_X"
    _muted
    _fit "$2" "$TUI_W"
    _reset
}

_tui_bar() { # done total
    local row=$((TUI_Y + 7 + ${#TUI_TASKS[@]} + 3)) width=$((TUI_W - 8)) fill bar rest
    _at "$row" "$TUI_X"
    printf '%*s' "$TUI_W" ''
    _at "$row" "$TUI_X"
    if (($2 > 0)); then
        fill=$(($1 * width / $2))
        printf -v bar '%*s' "$fill" ''
        printf -v rest '%*s' "$((width - fill))" ''
        _accent
        printf '%s' "${bar// /█}"
        _muted
        printf '%s' "${rest// /░}"
        _reset
        printf ' %3d%%' "$(($1 * 100 / $2))"
    fi
}

# The newest line of a log, without colour codes or anything else that would break the layout.
_tui_last_line() {
    tail -c 400 "$TUI_LOG" 2>/dev/null | tr '\r' '\n' | grep -v '^[[:space:]]*$' | tail -n 1 | sed 's/\x1b\[[0-9;]*[a-zA-Z]//g' | tr -cd '[:print:]'
}

# Runs a function or command in the background, showing a spinner and its last line.
tui_task() { # index command...
    local index=$1 i=0 frames='-\|/' line elapsed status
    shift
    ("$@") >>"$TUI_LOG" 2>&1 &
    local pid=$!
    while kill -0 "$pid" 2>/dev/null; do
        _tui_task_row "$index" "${frames:$((i % 4)):1}" _accent
        line=$(_tui_last_line)
        _tui_detail "$index" "$line"
        # pacman's "(12/345) installing foo" drives the bar
        if [[ $line =~ \(\ *([0-9]+)/([0-9]+)\)\ (installing|upgrading|reinstalling) ]]; then
            _tui_bar "${BASH_REMATCH[1]}" "${BASH_REMATCH[2]}"
        else
            _tui_bar 0 0
        fi
        elapsed=$((SECONDS - TUI_STARTED))
        _muted
        _at "$((TUI_Y + 4))" "$((TUI_X + TUI_W - 6))"
        printf '%2d:%02d ' "$((elapsed / 60))" "$((elapsed % 60))"
        _reset
        ((i += 1))
        sleep 0.12
    done
    wait "$pid"
    status=$?
    if ((status == 0)); then
        _tui_task_row "$index" '+' _good
    else
        _tui_task_row "$index" 'x' _bad
    fi
    _tui_detail "$index" ""
    _tui_bar 0 0
    return "$status"
}
