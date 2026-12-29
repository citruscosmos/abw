#!/usr/bin/env bash
# Save a redacted copy of a conversation in the work (.ai/sessions/). Always exits 0 (but for
# --pending).
#   save-transcript.sh <session_id> <transcript_path>
#   save-transcript.sh --pending   save again the conversations of this work whose original on
#                                  this PC is not what was saved last (a save that was cut off, a
#                                  session that is still open); exits 1 when one could not be saved
#   save-transcript.sh --note <session_id> <transcript_path>
#                                  only note where the original is, so that --pending knows of the
#                                  conversation before its first save has got anywhere
# One save of a conversation runs at a time; another one waits for it (with WS_SAVE_TRY=1, it is
# left out). What was saved is noted beside git's own files, outside what the work tracks:
# ws-save/<session_id> has the path of the original and, once the save is complete, its size.
# WS_SAVE_COPY=1: the path is a copy that will be gone, so nothing is noted.
# The work folder is WS_PROJECT_DIR (the current directory when it is not set). A harness's
# own side (roles/common/harness/<name>/hook) calls this with what the harness told it; the
# session-end skill calls it by hand.
# Without arguments it is the hook that works made before the harness layer name in their
# .claude/settings.json: the call goes on to roles/common/harness/claude/hook.
[ $# -ge 2 ] || [ "${1:-}" = --pending ] || exec "$(dirname "$0")/../../harness/claude/hook" save
sid=$1
tp=${2:-}
proj=${WS_PROJECT_DIR:-${CLAUDE_PROJECT_DIR:-$(pwd)}}

warn() { echo "save-transcript: $*" >&2; }
size() { wc -c < "$1" 2>/dev/null | tr -d ' '; }

# where the notes are; a work that is a folder of a larger repository has its own
gd=$(git -C "$proj" rev-parse --absolute-git-dir 2>/dev/null)
in=$(git -C "$proj" rev-parse --show-prefix 2>/dev/null | sed 's|/$||' | tr '/' '_')
notes=${gd:+$gd/ws-save${in:+.in_$in}}

saved_whole() { # note -> 0 when the original was saved as it is now
  [ "$(sed -n 2p "$1" 2>/dev/null)" = "$(size "$(sed -n 1p "$1" 2>/dev/null)")" ]
}
if [ "$sid" = --note ]; then
  sid=$tp; tp=${3:-}
  case $sid in ''|*[!A-Za-z0-9_-]*) exit 0 ;; esac
  [ -n "$notes" ] && [ -n "$tp" ] && [ "$(sed -n 1p "$notes/$sid" 2>/dev/null)" != "$tp" ] &&
    mkdir -p "$notes" 2>/dev/null && printf '%s\n' "$tp" > "$notes/$sid" 2>/dev/null
  exit 0
fi
if [ "$sid" = --pending ]; then
  rc=0
  for f in "$notes"/*; do
    [ -n "$notes" ] && [ -f "$f" ] || continue
    case $f in *.lock) continue ;; esac
    sid=${f##*/}; tp=$(sed -n 1p "$f")
    [ -f "$tp" ] || continue   # the original is not there any more: nothing to compare with
    grep -qxF -- "$sid" "$proj/.ai/sessions/.skip" 2>/dev/null && continue
    saved_whole "$f" && continue
    WS_PROJECT_DIR=$proj WS_SAVE_UNLESS_WHOLE=1 "$0" "$sid" "$tp"
    # complete when it is what a save finished with (an open session may have grown since)
    [ -n "$(sed -n 2p "$f")" ] || rc=1
  done
  exit $rc
fi

case $sid in
  ''|*[!A-Za-z0-9_-]*) warn "invalid or missing session_id; skipped"; exit 0 ;;
esac
[ -n "$tp" ] && [ -f "$tp" ] || { warn "transcript not found; skipped"; exit 0; }
# a conversation the user decided not to keep: its id is a line of .ai/sessions/.skip
if grep -qxF -- "$sid" "$proj/.ai/sessions/.skip" 2>/dev/null; then
  echo "not saved: $sid is in .ai/sessions/.skip"; exit 0
fi

# The lock is held by the open file, so it goes with the process however that ends.
if [ -n "$notes" ] && [ "${WS_SAVE_LOCKED:-}" != "$sid" ] && command -v python3 >/dev/null 2>&1 && mkdir -p "$notes" 2>/dev/null; then
  WS_SAVE_LOCKED=$sid exec python3 -I -c '
import fcntl, os, sys
try:
    f = os.open(sys.argv[1], os.O_CREAT | os.O_RDWR, 0o600)
    fcntl.flock(f, fcntl.LOCK_EX | (fcntl.LOCK_NB if os.environ.get("WS_SAVE_TRY") == "1" else 0))
    os.set_inheritable(f, True)
except BlockingIOError:
    sys.exit(0)
except OSError:
    pass  # no lock to be had here: save without it
os.execvp("bash", ["bash"] + sys.argv[2:])' "$notes/$sid.lock" "$0" "$sid" "$tp"
fi
note=""
if [ -n "$notes" ] && [ -d "$notes" ] && [ "${WS_SAVE_COPY:-}" != 1 ]; then
  note=$notes/$sid
  # the one waited for may have saved all of it
  [ "${WS_SAVE_UNLESS_WHOLE:-}" = 1 ] && saved_whole "$note" && exit 0
  tp=$(cd "$(dirname "$tp")" && pwd)/$(basename "$tp")
  printf '%s\n' "$tp" > "$note" 2>/dev/null || note=""
fi
bytes=$(size "$tp")   # before it is read: what is added meanwhile is not taken for saved

here=$(cd -P "$(dirname "$0")" && pwd)
redact=$here/../redact
[ -x "$redact" ] || { warn "redact not found; skipped"; exit 0; }
strip=$here/../strip-attachments
[ -x "$strip" ] || { warn "strip-attachments not found; skipped"; exit 0; }

dir=$proj/.ai/sessions
mkdir -p "$dir" 2>/dev/null || { warn "cannot create $dir"; exit 0; }

# one save per session: reuse the date prefix of an earlier save (single file or parts)
base=""
for f in "$dir"/*_"$sid".jsonl "$dir"/*_"$sid".part[0-9][0-9]*.jsonl \
         "$dir"/*_"$sid".jsonl.gz "$dir"/*_"$sid".part[0-9][0-9]*.jsonl.gz; do
  [ -f "$f" ] && { base=${f%.gz}; base=${base%.jsonl}; base=${base%.part[0-9][0-9]*}; break; }
done
[ -n "$base" ] || base=$dir/$(date +%Y-%m-%d)_$sid

splitter=$here/../split-save
[ -x "$splitter" ] || { warn "split-save not found; skipped"; exit 0; }

tmp=$(mktemp -d) || exit 0
trap 'rm -rf "$tmp"' EXIT
trap 'exit 1' TERM INT HUP
# Images, PDFs and other embedded attachments are removed first (they are most of the size and
# may be confidential material from input/), then secrets are masked.
if ! "$strip" "$tp" "$tmp/in.jsonl" 2>"$tmp/err"; then
  warn "strip-attachments failed (transcript NOT saved): $(head -c 300 "$tmp/err")"
  exit 0
fi
if "$redact" "$tmp/in.jsonl" "$tmp/out.jsonl" 2>"$tmp/err"; then
  # what was masked in the earlier save (by hand, too) stays masked
  if ! "$here/../keep-masks" "$tmp/out.jsonl" "$base" 2>"$tmp/err"; then
    warn "keep-masks failed (transcript NOT saved): $(head -c 300 "$tmp/err")"
    exit 0
  fi
  # saved gzip-compressed, in parts of 20 MiB of text (.partNN.jsonl.gz) when larger
  if saved=$("$splitter" "$tmp/out.jsonl" "$base" jsonl 2>"$tmp/err"); then
    printf '%s\n' "$saved" | sed 's/^/saved: /'
    [ -z "$note" ] || printf '%s\n%s\n' "$tp" "$bytes" > "$note"
  else
    warn "split-save failed: $(head -c 300 "$tmp/err")"
  fi
else
  warn "redact failed (transcript NOT saved): $(head -c 300 "$tmp/err")"
fi
exit 0
