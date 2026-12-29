# Shared by the hook scripts of the harnesses (roles/common/harness/<name>/hook), which source
# it after reading the harness's input into $input. Nothing here knows a harness.

plug=$(cd -P "$(dirname "${BASH_SOURCE[0]}")/../plugins" 2>/dev/null && pwd)

# Starts a command that goes on when the hook, and the harness, have ended.
detach() { # command [arg...]
  python3 -I -c '
import os, sys
if os.fork():
    os._exit(0)
os.setsid()
os.execvp(sys.argv[1], sys.argv[1:])' "$@" </dev/null >/dev/null 2>&1
}

jget() { # key [key...] -> the first of these keys of the input that has a value (a.b reads b in a, a.0 the first of a list)
  if command -v jq >/dev/null 2>&1; then
    local e="" k
    for k in "$@"; do e="${e:+$e // }(getpath(\"$k\" | split(\".\") | map(tonumber? // .))? // null)"; done
    printf '%s' "$input" | jq -r "($e) // empty" 2>/dev/null
  elif command -v python3 >/dev/null 2>&1; then
    printf '%s' "$input" | python3 -I -c 'import json,sys
try:
    d = json.load(sys.stdin)
    for k in sys.argv[1:]:
        v = d
        for p in k.split("."):
            if isinstance(v, list) and p.isdigit():
                v = v[int(p)] if int(p) < len(v) else None
            else:
                v = v.get(p) if isinstance(v, dict) else None
        if v is not None and v is not False:
            print("true" if v is True else v)
            break
except Exception: pass' "$@" 2>/dev/null
  fi
}

json_of() { # key value [key value...] -> {"key": "value", ...}; "a.b" puts b inside a, "a.0" makes a a list
  # (a python3 that is there but does not run, as on a Mac without its tools, leaves it to jq)
  if command -v python3 >/dev/null 2>&1; then
    python3 -I -c 'import json,sys
a = sys.argv[1:]
o = {}
for i in range(0, len(a) - 1, 2):
    d = o
    ks = [int(k) if k.isdigit() else k for k in a[i].split(".")]
    for k, nxt in zip(ks[:-1], ks[1:]):
        new = [] if isinstance(nxt, int) else {}
        if isinstance(k, int):
            while len(d) <= k:
                d.append(None)
            if d[k] is None:
                d[k] = new
            d = d[k]
        else:
            d = d.setdefault(k, new)
    d[ks[-1]] = a[i + 1]
print(json.dumps(o, ensure_ascii=False))' "$@" 2>/dev/null && return 0
  fi
  if command -v jq >/dev/null 2>&1; then
    local f='{}' n=0
    local -a v=()
    while [ $# -ge 2 ]; do
      f="$f | setpath(\$ARGS.positional[$n] | split(\".\") | map(tonumber? // .); \$ARGS.positional[$((n + 1))])"
      v+=("$1" "$2"); n=$((n + 2)); shift 2
    done
    jq -cn "$f" --args "${v[@]}"
  fi
}

# The work folder a directory is in: the folder above (or the directory itself) that has the
# links of a work. Empty when there is none.
work_of() { # dir
  local d=$1
  while [ -n "$d" ] && [ "$d" != / ] && ! { [ -d "$d/.ai" ] && [ -e "$d/.roles/common" ]; }; do d=$(dirname "$d"); done
  [ "$d" != / ] && printf '%s\n' "$d"
}

# --- for harness/<name>/session: what a running process is doing ---

# The folder a process runs in.
proc_folder() { # pid
  if [ -d /proc/self ]; then readlink "/proc/$1/cwd" 2>/dev/null
  else lsof -a -d cwd -p "$1" -Fn 2>/dev/null | sed -n 's/^n//p' | head -n 1; fi
}

# The files a process has open, one per line. Fails where this cannot be known.
proc_files() { # pid
  if [ -d "/proc/$1/fd" ]; then find "/proc/$1/fd" -type l -exec readlink {} \; 2>/dev/null; return 0; fi
  command -v lsof >/dev/null 2>&1 || return 1
  lsof -p "$1" -Fn 2>/dev/null | sed -n 's/^n//p'
}

# The first argument that is neither an option nor the value of one: a subcommand, if any.
first_word() { # "<options that take a value>" [arg...]
  local v=" $1 "; shift
  while [ $# -gt 0 ]; do
    case $1 in
      -*) case $v in *" $1 "*) [ $# -gt 1 ] && shift ;; esac ;;
      *) printf '%s\n' "$1"; return 0 ;;
    esac
    shift
  done
}

# The conversation a process was told to go on with, for the time it has not opened it yet (it
# waits at a question on its start screen): the id after one of the words, - when it was to take
# the last one, empty when it was told neither.
told_conversation() { # "<words before an id>" "<words for the last one>" [arg...]
  local i=" $1 " l=" $2 "; shift 2
  while [ $# -gt 0 ]; do
    case $l in *" $1 "*) echo -; return 0 ;; esac
    case $i in *" $1 "*)
      if printf '%s' "${2:-}" | grep -qE '^[0-9a-f]{8}-[0-9a-f-]{27}$'; then printf '%s\n' "$2"; return 0; fi ;;
    esac
    shift
  done
}

# --- for harness/<name>/model: the model a work's sessions start with ---

# The "model" of a JSON settings file: printed, or with a name set (the rest is kept).
json_model() { # file [name]
  python3 -I - "$@" <<'PY'
import json, os, sys
path = sys.argv[1]
data = {}
if os.path.exists(path):
    try:
        data = json.load(open(path, encoding="utf-8"))
    except ValueError:
        sys.exit("%s が JSON として読めません" % path)
if len(sys.argv) < 3:
    print(data.get("model") or "")
else:
    data["model"] = sys.argv[2]
    os.makedirs(os.path.dirname(path) or ".", exist_ok=True)
    text = json.dumps(data, ensure_ascii=False, indent=2) + "\n"
    open(path, "w", encoding="utf-8").write(text)
PY
}

# Whether the arguments for a harness name a model already.
names_model() { # [arg...]
  local a
  for a in "$@"; do case $a in -m|--model|--model=*) return 0 ;; esac; done
  return 1
}
