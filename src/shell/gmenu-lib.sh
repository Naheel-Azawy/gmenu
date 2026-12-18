# gmenu shell library: drive a gmenu --server window from a POSIX shell script.
#
#   eval "$(gmenu shell-lib)"
#   gm_start --title Demo
#   printf 'one\ntwo\nthree\n' | gm_show --set prompt="Pick" --bind "ctrl-c emit"
#   gm_wait_view
#   echo "$ev_kind $ev_key: $ev_vals"
#   gm_stop
#
# The window stays open between views. File descriptor 3 carries commands to
# gmenu and 4 the events from it, so any function here can be used in a
# subshell, but variables set in a subshell are lost with it (gm_wait_view
# sets ev_* in the shell that runs it). The syntax of the commands and events is
# in PROTOCOL.org.
#
# Session
#   gm_start [GMENU OPTIONS]    start the window (gmenu --server ...). Sets
#                               GM_DIR, GM_AUX (a fifo other processes may
#                               write commands to) and GM_PID
#   gm_stop                     close the window
#   GM_BIN                      the gmenu program to run
#
# Commands
#   gm_cmd NAME [KEY=VALUE]...  send ":: cmd=NAME KEY="VALUE" ..."
#   gm_fmt NAME [KEY=VALUE]...  the same, printed instead of sent
#   gm_quote TEXT               TEXT escaped for the inside of "..."
#   gm_unescape TEXT            undo the %XX escapes of an event argument
#
# Views
#   gm_show [OPTIONS] < ITEMS   show the lines of stdin as a view. Options:
#     --layout list|grid|detail     force a layout
#     --keep query|items            keep the query or the items of the last view
#     --set KEY=VALUE               a view setting (prompt, header, query,
#                                   multi, preview, base, columns, path, ...)
#     --bind 'KEY ACTION [WHEN]'    a key; ACTION is a gmenu action or "emit"
#     --line TEXT                   any protocol line(s), sent as they are
#     --marks VALUES                values to mark (one per line)
#     --watch DIR                   send the event "watch" when DIR changes
#     --skip-empty                  ignore empty lines on stdin
#   gm_wait_view                wait for the user's event on the view shown last
#                               (sets ev_*). Returns 1 when the window is gone
#   gm_view [OPTIONS] < ITEMS   gm_show and gm_wait_view. A pipeline runs its
#                               last command in a subshell in many shells, which
#                               loses ev_*: feed it a here-document or a file, or
#                               use  items | gm_show ...  and then  gm_wait_view
#   gm_wait VIEW                events until the one of VIEW (sets ev_*)
#   gm_read_event               one event, whatever view (sets ev_*)
#   gm_text_follow FILE         a text view that follows FILE (sets GM_TV)
#
# Events: ev_kind (accept, abort or key), ev_key, ev_view, ev_focus (index of
# the item under the cursor, -1 for none), ev_query and ev_vals (the marked
# items, else the one under the cursor, one per line, each ending in a
# newline). When a function gm_on_event is defined, gm_wait calls it for every
# event of the view: returning success means the event is handled and the wait
# goes on.
#
# Window parts
#   gm_dialog ID [KEY=VALUE]... a dialog; sets dlg_key (ok, cancel, bN) and dlg_val
#   gm_toast TEXT [MS [ID [ACTION]]]  a short message
#   gm_pick [--title T] [--free] [--wide] < LINES   a list to choose from; prints
#                               the chosen line (with --free the typed text)
#   gm_wait_menu                wait for the answer of a popup or choose card
#   gm_clip_set copy|cut|clear < PATHS   files on the system clipboard
#   gm_clip_get                 sets clip_mode (copy, cut or empty) and clip_list

GM_NL='
'
GM_BIN=${GM_BIN:-gmenu}

gm_quote() {
    printf '%s' "$1" | sed -e 's/\\/\\\\/g' -e 's/"/\\"/g' |
        awk 'NR > 1 { printf "\\n" } { printf "%s", $0 }'
}

gm_unescape() {
    printf '%s' "$1" | awk 'BEGIN { h = "0123456789abcdef" }
        {
            s = $0; o = ""
            while (match(s, /%[0-9a-fA-F][0-9a-fA-F]/)) {
                x = tolower(substr(s, RSTART + 1, 2))
                v = (index(h, substr(x, 1, 1)) - 1) * 16 + index(h, substr(x, 2, 1)) - 1
                o = o substr(s, 1, RSTART - 1) sprintf("%c", v)
                s = substr(s, RSTART + RLENGTH)
            }
            printf "%s", o s
        }'
}

gm_fmt() {
    printf ':: cmd=%s' "$1"
    shift
    for _gm_a; do
        printf ' %s="%s"' "${_gm_a%%=*}" "$(gm_quote "${_gm_a#*=}")"
    done
    printf '\n'
}

gm_cmd() {
    gm_fmt "$@" >&3
}

gm_start() {
    GM_OWNDIR=
    if [ -z "$GM_DIR" ]; then
        GM_DIR=$(mktemp -d "${TMPDIR:-/tmp}/gmenu.XXXXXX") || return 1
        GM_OWNDIR=1
    fi
    GM_AUX=$GM_DIR/aux
    mkfifo "$GM_DIR/in" "$GM_DIR/out" "$GM_AUX" || return 1
    echo 0 > "$GM_DIR/view"
    export GM_DIR GM_AUX
    "$GM_BIN" --server --aux "$GM_AUX" "$@" < "$GM_DIR/in" > "$GM_DIR/out" &
    GM_PID=$!
    # in this order: each open waits for the other end
    exec 3> "$GM_DIR/in" 4< "$GM_DIR/out"
    # a window closed under us must not kill the script with SIGPIPE
    trap '' PIPE
}

gm_stop() {
    [ -n "$GM_PID" ] || return 0
    printf ':: cmd=exit\n' >&3 2>/dev/null
    exec 3>&- 4<&-
    _gm_i=0
    while kill -0 "$GM_PID" 2>/dev/null && [ "$_gm_i" -lt 30 ]; do
        sleep 0.1
        _gm_i=$((_gm_i + 1))
    done
    kill "$GM_PID" 2>/dev/null
    GM_PID=
    [ -n "$GM_OWNDIR" ] && rm -rf "$GM_DIR"
    return 0
}

# the number of the next view, kept in a file: views may be made in subshells
gm_next_view() {
    _gm_n=$(cat "$GM_DIR/view" 2>/dev/null)
    _gm_n=$((${_gm_n:-0} + 1))
    echo "$_gm_n" > "$GM_DIR/view"
    echo "$_gm_n"
}

gm_read_event() {
    IFS=' ' read -r _gm_tag ev_kind ev_view ev_key ev_focus _gm_n <&4 || return 1
    IFS= read -r ev_query <&4 || return 1
    ev_vals=
    _gm_i=0
    while [ "$_gm_i" -lt "$_gm_n" ]; do
        IFS= read -r _gm_l <&4 || return 1
        ev_vals="$ev_vals$_gm_l$GM_NL"
        _gm_i=$((_gm_i + 1))
    done
}

# An event of an older view was made before the window caught up: dropped.
gm_wait() {
    while gm_read_event; do
        [ "$ev_view" = "$1" ] || continue
        if type gm_on_event > /dev/null 2>&1 && gm_on_event; then
            continue
        fi
        return 0
    done
    return 1
}

gm_show() {
    _gm_layout= _gm_keep= _gm_head= _gm_marks= _gm_skip= _gm_watch=
    while [ $# -gt 0 ]; do
        case "$1" in
            --layout)     _gm_layout=$2; shift ;;
            --keep)       _gm_keep=$2; shift ;;
            --set)        _gm_head="$_gm_head$(gm_fmt set "$2")$GM_NL"; shift ;;
            --bind)
                _gm_rest=${2#* }
                _gm_when=
                case "$_gm_rest" in
                    *' '*) _gm_when=${_gm_rest#* }; _gm_rest=${_gm_rest%% *} ;;
                esac
                if [ -n "$_gm_when" ]; then
                    _gm_head="$_gm_head$(gm_fmt bind key="${2%% *}" do="$_gm_rest" when="$_gm_when")$GM_NL"
                else
                    _gm_head="$_gm_head$(gm_fmt bind key="${2%% *}" do="$_gm_rest")$GM_NL"
                fi
                shift ;;
            --line)       _gm_head="$_gm_head$2$GM_NL"; shift ;;
            --marks)      _gm_marks=$2; shift ;;
            --watch)      _gm_watch=$2; shift ;;
            --skip-empty) _gm_skip=1 ;;
        esac
        shift
    done

    _gm_view=$(gm_next_view)
    _gm_end="__gm_end_${_gm_view}__"
    {
        printf ':: cmd=begin view=%s' "$_gm_view"
        [ -n "$_gm_layout" ] && printf ' layout=%s' "$_gm_layout"
        [ -n "$_gm_keep" ] && printf ' keep=%s' "$_gm_keep"
        printf '\n:: cmd=unbind-all\n%s' "$_gm_head"
        gm_fmt watch path="$_gm_watch"
        if [ -n "$_gm_marks" ]; then
            printf ':: cmd=marks-begin end=%s-m\n%s\n%s-m\n' "$_gm_end" "$_gm_marks" "$_gm_end"
        fi
        printf ':: cmd=items-begin end=%s\n' "$_gm_end"
    } >&3
    # awk also ends a last line that has no newline, which would swallow
    # the end marker
    if [ -n "$_gm_skip" ]; then
        awk 'length($0) > 0 { print }' >&3
    else
        awk '{ print }' >&3
    fi
    printf '%s\n:: cmd=commit\n' "$_gm_end" >&3
}

# the view shown last (also by a gm_show in a pipeline, which is a subshell)
gm_wait_view() {
    gm_wait "$(cat "$GM_DIR/view")"
}

gm_view() {
    gm_show "$@" && gm_wait_view
}

gm_text_follow() {
    GM_TV=$(gm_next_view)
    gm_cmd text-follow view="$GM_TV" file="$1" offset="$(wc -c < "$1" | tr -d ' ')"
}

gm_dialog() {
    _gm_id=$1
    shift
    gm_cmd dialog id="$_gm_id" "$@"
    while gm_read_event; do
        case "$ev_key" in
            "dialog:$_gm_id:"*)
                dlg_key=${ev_key##*:}
                dlg_val=${ev_vals%%"$GM_NL"*}
                return 0 ;;
        esac
    done
    return 1
}

gm_toast() {
    set -- "$1" "${2:-4000}" "$3" "$4"
    if [ -n "$4" ]; then
        gm_cmd toast text="$1" timeout="$2" id="$3" action="$4"
    elif [ -n "$3" ]; then
        gm_cmd toast text="$1" timeout="$2" id="$3"
    else
        gm_cmd toast text="$1" timeout="$2"
    fi
}

# menu:ID, menu-cancel:NAME or menu-text:NAME
gm_wait_menu() {
    while gm_read_event; do
        case "$ev_key" in
            menu:*|menu-cancel:*|menu-text:*) return 0 ;;
        esac
    done
    return 1
}

gm_pick() {
    _gm_title= _gm_free= _gm_wide=
    while [ $# -gt 0 ]; do
        case "$1" in
            --title) _gm_title=$2; shift ;;
            --free)  _gm_free=1 ;;
            --wide)  _gm_wide=1 ;;
        esac
        shift
    done
    _gm_all=$(awk 'length($0) > 0 { print }')
    {
        gm_fmt menu-clear menu=gm-pick
        printf '%s\n' "$_gm_all" | {
            _gm_n=0
            while IFS= read -r _gm_l; do
                _gm_n=$((_gm_n + 1))
                gm_fmt menu-item menu=gm-pick id="pick$_gm_n" label="$_gm_l"
            done
        }
        set -- choose menu=gm-pick title="$_gm_title"
        [ -n "$_gm_free" ] && set -- "$@" free=true
        [ -n "$_gm_wide" ] && set -- "$@" wide=true
        gm_fmt "$@"
    } >&3
    gm_wait_menu || return 1
    case "$ev_key" in
        menu:pick*)
            printf '%s\n' "$_gm_all" | sed -n "${ev_key#menu:pick}p" ;;
        menu-text:*)
            printf '%s\n' "${ev_vals%%"$GM_NL"*}" ;;
    esac
}

gm_clip_set() {
    {
        printf ':: cmd=clipboard-set mode=%s end=GM_CLIP_END\n' "$1"
        awk '{ print }'
        printf 'GM_CLIP_END\n'
    } >&3
}

gm_clip_get() {
    clip_mode= clip_list=
    _gm_cid=clip$$_$(date +%s 2> /dev/null || echo 0)
    gm_cmd clipboard-get id="$_gm_cid"
    while gm_read_event; do
        if [ "$ev_key" = "clip:$_gm_cid" ]; then
            clip_mode=${ev_vals%%"$GM_NL"*}
            clip_list=${ev_vals#*"$GM_NL"}
            clip_list=${clip_list%"$GM_NL"}
            [ -n "$clip_list" ] || clip_mode=
            return 0
        fi
    done
    return 1
}
