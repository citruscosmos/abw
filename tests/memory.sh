#!/usr/bin/env bash
# The tests of the memory of an environment (scripts/ws memory, roles/common/plugins/memory).
# Run by tests/run.sh, or alone. Works on a temp copy with a stand-in for the tool: it keeps the
# arguments it was given and writes one record per import; no network, no models.
set -u
SRC=$(cd -P "$(dirname "$0")/.." && pwd -P)
TMP=$(cd -P "$(mktemp -d)" && pwd -P)
trap 'rm -rf "$TMP"' EXIT
PASS=0; FAIL=0
t() { if eval "$2"; then PASS=$((PASS + 1)); echo "  ok   $1"; else FAIL=$((FAIL + 1)); echo "  FAIL $1"; fi; }
has() { printf '%s\n' "$o" | grep -q -- "$1"; }

printf '[user]\n\tname = test\n\temail = test@example.com\n[init]\n\tdefaultBranch = main\n' > "$TMP/gitconfig"
export GIT_CONFIG_GLOBAL=$TMP/gitconfig GIT_CONFIG_NOSYSTEM=1 HOME=$TMP/home WS_DATE=2026-01-15
unset TMUX TMUX_PANE WS_HOME WS_PROJECT_DIR CLAUDE_PROJECT_DIR
export TMUX_TMPDIR=$TMP/tmux; mkdir -p "$TMUX_TMPDIR" "$HOME" "$TMP/bin" "$TMP/abw-home"
R=$TMP/abw-home; M=$TMP/abw-memory-home; WS=$R/scripts/ws
(cd "$SRC" && tar --exclude=.git --exclude='workspaces/*' --exclude='retro/[0-9]*' --exclude='knowledge/[a-z0-9]*' --exclude=./workspaces.txt -cf - .) | (cd "$R" && tar -xf -)
grep '^#' "$SRC/workspaces.txt" > "$R/workspaces.txt"; mkdir -p "$R/workspaces"
{ grep '^#' "$SRC/ws.conf"; echo language=日本語; } > "$R/ws.conf"

# uv tool run ... --from <package> amem <argument>...
cat > "$TMP/bin/uv" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$UV_LOG"
while [ $# -gt 0 ] && [ "$1" != amem ] && [ "$1" != amem-mcp ]; do shift; done
echo "$1 root=$AMEM_ROOT ns=${AMEM_NAMESPACE:-} write=${AMEM_MCP_WRITE:-}" >> "$UV_LOG"
shift
case "${1:-} ${2:-}" in
  "init "*) mkdir -p "$AMEM_ROOT"/records "$AMEM_ROOT"/entities "$AMEM_ROOT"/journal; echo '.index/' > "$AMEM_ROOT/.gitignore"; echo '# [abw]' > "$AMEM_ROOT/sources.toml" ;;
  "import abw")
    [ -z "${STUB_FAIL:-}" ] || { echo "error: [bad_sources] broken"; exit 2; }
    case "$*" in *family-trip*) echo "abw: 2026-01-15_family-trip is not among the works in sources.toml, so nothing was brought in"; exit 0 ;; esac
    echo run >> "$AMEM_ROOT/journal/imports.jsonl"
    [ -z "${STUB_NEW:-}" ] || printf '%s\n' "$STUB_NEW" > "$AMEM_ROOT/records/r-$$.md"
    echo "abw: 3 units, added ${STUB_NEW:+1}${STUB_NEW:-0} (superseding 0), unchanged 2, duplicate 0, error 0" | sed 's/added 1.* (super/added 1 (super/' ;;
  *) echo "said: $*" ;;
esac
STUB
cat > "$TMP/bin/gitleaks" <<'STUB'
#!/usr/bin/env bash
git diff --cached | grep -q SECRETVALUE && { echo "File: records/x.md"; exit 1; }
exit 0
STUB
printf '#!/usr/bin/env bash\nexit 0\n' > "$TMP/bin/pre-commit"
printf '#!/usr/bin/env bash\necho "${STUB_VISIBILITY:-PRIVATE}"\n' > "$TMP/bin/gh"
chmod +x "$TMP/bin/"*
export PATH=$TMP/bin:$PATH UV_LOG=$TMP/uv.log AMEM_NAMESPACE=someone/else AMEM_MCP_WRITE=1; : > "$UV_LOG"

echo "== memory: off unless asked for"
"$WS" new shop example >/dev/null 2>&1; "$WS" new family-trip example >/dev/null 2>&1
P=$R/workspaces/2026-01-15_shop; Q=$R/workspaces/2026-01-15_family-trip
for p in "$P" "$Q"; do git init -q --bare "$TMP/$(basename "$p").git"; git -C "$p" remote add origin "$TMP/$(basename "$p").git"; git -C "$p" push -q -u origin main 2>/dev/null; done
LOOK=$P/.roles/common/plugins/memory
o=$("$WS" memory); t "ws memory says that it is not used" 'has "使っていない"'
t "a session is told nothing about it" '[ -z "$("$LOOK" note)" ] && ! "$R/roles/common/plugins/session-context" "$P" | grep -q "plugins/memory"'
o=$("$LOOK" search x 2>&1); rc=$?; t "looking up says how to use it" '[ $rc -eq 1 ] && has "ws memory on"'
o=$("$WS" memory import 2>&1); rc=$?; t "nothing is imported" '[ $rc -ne 0 ] && has "使っていません"'
t "the tool is not run" '[ ! -s "$UV_LOG" ]'

echo "== memory: on"
o=$("$WS" memory on 2>&1); rc=$?
t "a memory is made next to the environment, named after it" '[ $rc -eq 0 ] && [ -d "$M/records" ] && grep -qx "memory=on" "$R/ws.conf" && grep -qx "memory.dir=../abw-memory-home" "$R/ws.conf"'
t "it is a repository of its own, with the check for secrets, and says what to do next" '[ -z "$(git -C "$M" status --porcelain)" ] && grep -q gitleaks "$M/.pre-commit-config.yaml" && grep -q "merge=union" "$M/.gitattributes" && has "sources.toml" && has "--private"'
t "the comments and the other settings of ws.conf stay" 'grep -qx "language=日本語" "$R/ws.conf" && [ "$(grep -c "^#" "$R/ws.conf")" = "$(grep -c "^#" "$SRC/ws.conf")" ]'
"$WS" memory on >/dev/null 2>&1; t "again changes nothing" '[ "$(grep -c "^memory" "$R/ws.conf")" = 2 ] && [ "$(git -C "$M" rev-list --count HEAD)" = 1 ]'
mkdir "$TMP/other"; echo x > "$TMP/other/f"
o=$("$WS" memory on "$TMP/other" 2>&1); rc=$?; t "a folder of something else is refused" '[ $rc -ne 0 ] && has "メモリではないフォルダ" && grep -qx "memory.dir=../abw-memory-home" "$R/ws.conf"'
git init -q --bare "$TMP/mem.git"; git -C "$M" remote add origin "$TMP/mem.git"; git -C "$M" push -q -u origin main 2>/dev/null
o=$(STUB_VISIBILITY=PUBLIC "$WS" memory on 2>&1); rc=$?; t "a public repository is refused" '[ $rc -ne 0 ] && has "公開のリポジトリ"'
t "the tool is one version, with its dependencies of one day" 'grep -q "exclude-newer 20[0-9-]*T.* abw-memory\[mcp,vector\] @ git+https://github.com/citruscosmos/abw-memory@[0-9a-f]\{40\} amem" "$UV_LOG"'

echo "== memory: looking up in a work"
o=$("$R/roles/common/plugins/session-context" "$P"); t "a session is told how, once" '[ "$(printf "%s\n" "$o" | grep -c "plugins/memory search")" = 1 ]'
: > "$UV_LOG"
o=$("$LOOK" search "豆 の仕入れ先" --limit 2); t "the question reaches the tool as it is, on this memory" 'has "said: search 豆 の仕入れ先 --limit 2" && grep -q "^amem root=$M ns= write=$" "$UV_LOG"'
"$LOOK" mcp >/dev/null; t "the MCP server is started for reading only" 'grep -q "^amem-mcp root=$M ns= write=$" "$UV_LOG"'
: > "$UV_LOG"; t "nothing that writes is run" '! "$LOOK" add x >/dev/null 2>&1 && ! "$LOOK" import abw . >/dev/null 2>&1 && ! "$LOOK" --root /x search y >/dev/null 2>&1 && ! "$LOOK" entity add >/dev/null 2>&1 && [ ! -s "$UV_LOG" ]'

echo "== memory: importing"
: > "$UV_LOG"
o=$(cd "$P" && STUB_NEW=one .roles/common/../../scripts/ws memory import . 2>&1); rc=$?
t "the work at hand is imported, committed and pushed" '[ $rc -eq 0 ] && has "新しい記録 1 件" && grep -q "import abw $R --folder 2026-01-15_shop$" "$UV_LOG" && [ "$(git -C "$M" log -1 --format=%s)" = "Import 2026-01-15_shop: 1 records" ] && [ "$(git -C "$M" rev-parse HEAD)" = "$(git -C "$TMP/mem.git" rev-parse main)" ]'
n=$(git -C "$M" rev-list --count HEAD); o=$("$WS" memory import 2>&1)
t "nothing new, no commit; all works without a folder" 'has "新しい記録 0 件" && [ -z "$(git -C "$M" status --porcelain)" ] && [ "$(git -C "$M" rev-list --count HEAD)" = "$n" ] && grep -q "import abw $R$" "$UV_LOG"'
o=$("$WS" memory import 2026-01-15_family-trip 2>&1); rc=$?; t "a work that is not named says so" '[ $rc -eq 0 ] && has "取り込む作業に入っていません"'
t "--status needs a work, and the work has to be there" '! "$WS" memory import --status >/dev/null 2>&1 && ! "$WS" memory import 2026-01-15_nothere >/dev/null 2>&1'
o=$(STUB_FAIL=1 "$WS" memory import 2>&1); rc=$?; t "a failure is told with its reason" '[ $rc -ne 0 ] && has "bad_sources"'
o=$(STUB_NEW=SECRETVALUE "$WS" memory import 2>&1); rc=$?
t "what looks like a secret is not committed, and its value not shown" '[ $rc -ne 0 ] && has "秘密情報らしいもの" && has "File: records" && ! has SECRETVALUE && [ "$(git -C "$M" rev-list --count HEAD)" = "$n" ] && [ -z "$(git -C "$M" diff --cached --name-only)" ]'
o=$(STUB_NEW=two "$WS" memory import 2>&1); rc=$?
t "changes that were there before are not committed along" '[ $rc -ne 0 ] && has "前からの未コミットの変更" && [ "$(git -C "$M" rev-list --count HEAD)" = "$n" ]'
git -C "$M" clean -qfd records; git -C "$M" checkout -q -- .
git clone -q "$TMP/mem.git" "$TMP/pc2"; echo other > "$TMP/pc2/records/pc2.md"; git -C "$TMP/pc2" add -A; git -C "$TMP/pc2" commit -qm "from another PC"; git -C "$TMP/pc2" push -q 2>/dev/null
o=$(STUB_NEW=three "$WS" memory import 2>&1); t "what another PC added is taken in first" '[ -f "$M/records/pc2.md" ] && [ "$(git -C "$M" rev-parse HEAD)" = "$(git -C "$TMP/mem.git" rev-parse main)" ]'
mkdir -p "$M/.index/ws-import.lock"; echo $$ > "$M/.index/ws-import.lock/pid"
o=$(WS_MEMORY_WAIT=1 "$WS" memory import 2>&1); rc=$?; t "one import at a time" '[ $rc -ne 0 ] && has "ほかの取り込みが終わらない"'
(exit 0) & d=$!; wait $d; echo $d > "$M/.index/ws-import.lock/pid"
o=$(WS_MEMORY_WAIT=1 "$WS" memory import 2>&1); rc=$?; t "the mark of an import that died is not waited for" '[ $rc -eq 0 ] && [ ! -d "$M/.index/ws-import.lock" ]'
mkdir "$TMP/hook"; printf '#!/usr/bin/env bash\necho "the hook says no"; exit 1\n' > "$M/.git/hooks/pre-commit"; chmod +x "$M/.git/hooks/pre-commit"
o=$(STUB_NEW=four "$WS" memory import 2>&1); rc=$?; t "a refused commit is told with its reason" '[ $rc -ne 0 ] && has "the hook says no" && has "コミットできませんでした"'
rm "$M/.git/hooks/pre-commit"; git -C "$M" clean -qfd records; git -C "$M" checkout -q -- .

echo "== memory: when a work ends"
o=$("$WS" rename 2026-01-15_shop shop-two 2>&1); t "rename tells what it means for the memory" 'has "メモリでは、名前の変わった作業は別の作業"'
S=2026-01-15_shop-two; P=$R/workspaces/$S
(cd "$P" && git add -A && git commit -qm x && git push -q) >/dev/null 2>&1
: > "$UV_LOG"; o=$(STUB_NEW=five "$WS" close "$S" --force 2>&1); rc=$?
t "close imports the work with its state" '[ $rc -eq 0 ] && grep -q "import abw $R --folder $S --status$" "$UV_LOG" && has "閉じました"'
"$WS" reopen "$S" >/dev/null 2>&1; o=$(STUB_FAIL=1 "$WS" close "$S" --force 2>&1); rc=$?
t "a failure there is told, and the work closes" '[ $rc -eq 0 ] && has "メモリに入りきっていません" && has "閉じました"'
: > "$UV_LOG"; o=$("$WS" remove "$S" --force 2>&1); t "remove imports before the folder goes" 'grep -q "import abw $R --folder $S --status$" "$UV_LOG" && [ ! -d "$P" ]'

echo "== memory: missing on this PC, and off again"
mv "$M" "$M.away"; o=$("$WS" memory 2>&1); rc=$?; t "says how to get it" '[ $rc -ne 0 ] && has "git clone"'
o=$("$WS" check 2>&1); rc=$?; t "check warns" '[ $rc -eq 0 ] && has "メモリがこの PC にありません"'
t "a session is told, in one line" '[ "$("$Q/.roles/common/plugins/memory" note | wc -l | tr -d " ")" = 1 ]'
o=$("$WS" close 2026-01-15_family-trip --force 2>&1); rc=$?; t "a work closes without it" '[ $rc -eq 0 ] && has "閉じました"'
mv "$M.away" "$M"; "$WS" memory off >/dev/null; o=$("$WS" memory); t "off keeps the folder" 'has "使っていない" && [ -d "$M/records" ] && grep -qx "memory=off" "$R/ws.conf"'
for f in roles/common/plugins/memory roles/common/plugins/memory-lib.sh tests/memory.sh; do t "bash -n $f" 'bash -n "$SRC/$f"'; done

echo "passed: $PASS  failed: $FAIL"
[ $FAIL -eq 0 ]
