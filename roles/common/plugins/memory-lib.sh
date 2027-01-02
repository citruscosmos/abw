# Sourced by scripts/ws and roles/common/plugins/memory: where this environment's memory is and
# the tool that reads and writes it. A memory is a folder (a private repository of its own) made
# with abw-memory (https://github.com/citruscosmos/abw-memory); it is used only when ws.conf says
# memory=on. MEM_ROOT, the environment's folder, is set by the one who sources this.

# The version of the tool: one commit, and its dependencies as they were on that day, so that a
# memory works the same on every PC until abw moves both.
MEM_TOOL=git+https://github.com/citruscosmos/abw-memory@5a83e7c348f43ded937f541a51fff600d03c5fb9
MEM_TOOL_DATE=2026-12-31T00:00:00Z

mem_conf() { # key
  [ -f "$MEM_ROOT/ws.conf" ] || return 0
  awk -v k="$1" 'index($0, k "=") == 1 { v = substr($0, length(k) + 2) } END { sub(/[ \t\r]+$/, "", v); print v }' "$MEM_ROOT/ws.conf"
}

mem_on() { [ "$(mem_conf memory)" = on ]; }

# Where the memory is: memory.dir, seen from the environment's folder. Without it, next to the
# environment and named after it (abw-home -> ../abw-memory-home).
mem_dir() {
  local d
  d=$(mem_conf memory.dir)
  [ -n "$d" ] || { d=$(basename "$MEM_ROOT"); d=../abw-memory-${d#abw-}; }
  case $d in "~/"*) d=$HOME/${d#"~/"} ;; /*) ;; *) d=$MEM_ROOT/$d ;; esac
  if [ -d "$d" ]; then (cd -P "$d" && pwd -P); else printf '%s\n' "$d"; fi
}

# A memory: by the file every one has. (Its folders may be missing in a clone, git keeps no empty ones.)
mem_there() { [ -f "$1/sources.toml" ]; } # dir

mem_uv() { # the uv command; a hook or a cron job may not have its folder in PATH
  local u
  for u in "$(command -v uv 2>/dev/null)" "$HOME/.local/bin/uv" /opt/homebrew/bin/uv /usr/local/bin/uv; do
    [ -n "$u" ] && [ -x "$u" ] && { printf '%s\n' "$u"; return 0; }
  done
  return 1
}

# Runs the tool on a memory. The settings a user may have for another memory (AMEM_*) do not reach it.
mem_tool() ( # amem|amem-mcp dir argument...
  cmd=$1 dir=$2
  shift 2
  uv=$(mem_uv) || { echo "エラー: メモリの道具を動かす uv がありません（https://docs.astral.sh/uv/ の手順で入れる）" >&2; exit 127; }
  for v in ${!AMEM_@}; do unset "$v"; done
  ! mem_there "$dir" || mkdir -p "$dir/records" "$dir/entities" "$dir/journal" || exit 1
  AMEM_ROOT=$dir exec "$uv" tool run -q --python '>=3.12' --exclude-newer "$MEM_TOOL_DATE" \
    --from "abw-memory[mcp,vector] @ $MEM_TOOL" "$cmd" "$@"
)
