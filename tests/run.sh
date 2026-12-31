#!/usr/bin/env bash
# Self-contained tests. Works on a temp copy of the repo; needs bash, git, python3 (and jq or python3).
set -u
SRC=$(cd -P "$(dirname "$0")/.." && pwd -P)
TMP=$(cd -P "$(mktemp -d)" && pwd -P)   # (on macOS the way there goes through a link)
trap 'rm -rf "$TMP"' EXIT
PASS=0; FAIL=0

ok()   { PASS=$((PASS + 1)); echo "  ok   $1"; }
ng()   { FAIL=$((FAIL + 1)); echo "  FAIL $1"; }
t()    { if eval "$2"; then ok "$1"; else ng "$1"; fi; }
zc()   { gzip -dc "$@"; }

# git settings of the test run's own: the user's and the system's (commit signing, hooks,
# templates and the like) would make the commits of the tests depend on the PC
printf '[user]\n\tname = test\n\temail = test@example.com\n[init]\n\tdefaultBranch = main\n' > "$TMP/gitconfig"
export GIT_CONFIG_GLOBAL=$TMP/gitconfig GIT_CONFIG_NOSYSTEM=1
export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@example.com GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=test@example.com
export WS_DATE=2026-01-15
# tmux commands reach a server of their own, never the one this test may be running in
unset TMUX TMUX_PANE
export TMUX_TMPDIR=$TMP/tmux; mkdir -p "$TMUX_TMPDIR"
REAL_GL=$(command -v gitleaks 2>/dev/null || true)
# the memory has tests of its own, on a copy of its own: beside the others, told at the end
bash "$SRC/tests/memory.sh" > "$TMP/memory.out" 2>&1 & MEMORY_TESTS=$!

R=$TMP/repo
mkdir -p "$R"
# Without the data of the environment the copy runs in: its works, the records of its
# retrospectives, the pages of its knowledge, and the works listed in workspaces.txt (only the
# comments of that file are kept).
(cd "$SRC" && tar --exclude=.git --exclude='workspaces/*' --exclude='retro/[0-9]*' --exclude='knowledge/[a-z0-9]*' --exclude=./workspaces.txt -cf - .) | (cd "$R" && tar -xf -)
grep '^#' "$SRC/workspaces.txt" > "$R/workspaces.txt"
# what this environment is set to is not what is tested: the settings of abw itself (the comments
# of the file, and the language)
{ grep '^#' "$SRC/ws.conf"; echo language=日本語; } > "$TMP/ws.conf"; cp "$TMP/ws.conf" "$R/ws.conf"
mkdir -p "$R/workspaces"
WS=$R/scripts/ws
P=$R/workspaces/2026-01-15_demo

# a PATH without real gitleaks
NOGL=$TMP/nogl; mkdir -p "$NOGL"
for c in bash env sh cat cp mv rm mkdir mktemp dirname basename readlink head tail tr sed awk grep sort uniq cut find wc date git jq python3 stat ls ln kill sleep tar expr uname; do
  b=$(command -v $c 2>/dev/null) && ln -sf "$b" "$NOGL/$c"
done

echo "== ws new"
out=$(PATH="$NOGL" "$WS" new demo example 2>&1); rc=$?
t "ws new succeeds" '[ $rc -eq 0 ]'
[ $rc -eq 0 ] || echo "$out"
t "project is a git repo with a commit" '[ "$(git -C "$P" log --format=%s -1)" = "Initialize project" ]'
t "branch is main" '[ "$(git -C "$P" rev-parse --abbrev-ref HEAD)" = main ]'
t "workspaces.txt has entry" 'grep -q "^2026-01-15_demo	-	example$" "$R/workspaces.txt"'
t "roles links resolve" '[ -f "$P/.roles/common/instructions.md" ] && [ -f "$P/.roles/example/instructions.md" ]'
t "role links are relative" '[ "$(readlink "$P/.roles/common")" = "../../../roles/common" ]'
t "skill links resolve" '[ -f "$P/.claude/skills/session-start/SKILL.md" ] && [ -f "$P/.claude/skills/session-end/SKILL.md" ]'
t "skill link target" '[ "$(readlink "$P/.claude/skills/session-start")" = "../../.roles/common/skills/session-start" ]'
t "opencode plugin link resolves" '[ -f "$P/.opencode/plugins/workspace.ts" ]'
t "opencode plugin uses the v2 API" 'grep -q "from \"@opencode/plugin\"" "$P/.opencode/plugins/workspace.ts" && ! grep -q "@opencode-ai/plugin" "$P/.opencode/plugins/workspace.ts"'
t "knowledge link resolves, is relative and is committed" '[ "$(readlink "$P/.knowledge")" = "../../knowledge" ] && [ -f "$P/.knowledge/README.md" ] && git -C "$P" ls-files --error-unmatch .knowledge >/dev/null 2>&1'
t "refs links resolve" '[ -d "$P/input/refs/common" ] && [ -d "$P/input/refs/example" ]'
t "AGENTS.md block" '[ "$(sed -n "1,5p" "$P/AGENTS.md")" = "$(printf "%s\n" "<!-- ws:roles:begin -->" "@.roles/common/instructions.md" "@.roles/example/instructions.md" "@.ai/decisions.md" "<!-- ws:roles:end -->")" ]'
t "decisions file exists and is committed" '[ -f "$P/.ai/decisions.md" ] && git -C "$P" ls-files --error-unmatch .ai/decisions.md >/dev/null 2>&1'
t "CLAUDE.md" '[ "$(cat "$P/CLAUDE.md")" = "@AGENTS.md" ]'
t "opencode.json instructions" '[ "$(python3 -c "import json;print(\",\".join(json.load(open(\"$P/opencode.json\"))[\"instructions\"]))")" = ".roles/common/instructions.md,.roles/example/instructions.md,.ai/decisions.md" ]'
t "opencode.json keeps \$schema" 'grep -q "opencode.ai/config.json" "$P/opencode.json"'
t "ws new rejects bad name" '! "$WS" new Bad_Name example >/dev/null 2>&1'
t "ws new accepts <system>-p<phase>-<content> names" '"$WS" new lightnet-p2-label-review example >/dev/null 2>&1 && [ -d "$R/workspaces/2026-01-15_lightnet-p2-label-review" ]'
rm -rf "$R/workspaces/2026-01-15_lightnet-p2-label-review"; sed -i.bak '/2026-01-15_lightnet-p2-label-review/d' "$R/workspaces.txt"; rm -f "$R/workspaces.txt.bak"
t "ws new rejects unknown role" '! "$WS" new other nosuchrole >/dev/null 2>&1'

echo "== ws link idempotent / role change"
snap() { (cd "$P" && find . -path ./.git -prune -o \( -type l -o -name AGENTS.md -o -name opencode.json \) -print | sort | while read -r f; do if [ -L "$f" ]; then echo "$f -> $(readlink "$f")"; else echo "$f $(cksum < "$f")"; fi; done); }
a=$(snap); "$WS" link 2026-01-15_demo >/dev/null 2>&1; b=$(snap)
t "link is idempotent" '[ "$a" = "$b" ]'
mkdir -p "$R/roles/extra/skills/extra-skill" "$R/roles/extra/references"
printf -- '---\nname: extra-skill\ndescription: test skill\n---\n\nbody\n' > "$R/roles/extra/skills/extra-skill/SKILL.md"
echo '| extra-skill | test | roles/extra |' >> "$R/roles/skills-catalog.md"
echo '# extra' > "$R/roles/extra/instructions.md"
sed -i.bak 's/^\(2026-01-15_demo\t-\t\).*/\1example,extra/' "$R/workspaces.txt"; rm -f "$R/workspaces.txt.bak"
"$WS" link 2026-01-15_demo >/dev/null 2>&1
t "added role linked" '[ -f "$P/.claude/skills/extra-skill/SKILL.md" ] && [ -L "$P/.roles/extra" ]'
t "AGENTS.md has extra" 'grep -q "^@.roles/extra/instructions.md$" "$P/AGENTS.md"'
sed -i.bak 's/^\(2026-01-15_demo\t-\t\).*/\1example/' "$R/workspaces.txt"; rm -f "$R/workspaces.txt.bak"
"$WS" link 2026-01-15_demo >/dev/null 2>&1
t "stale role link removed" '[ ! -e "$P/.roles/extra" ] && [ ! -L "$P/.roles/extra" ] && [ ! -L "$P/.claude/skills/extra-skill" ] && [ ! -L "$P/input/refs/extra" ]'
# a work made before the knowledge of the environment existed
rm "$P/.knowledge"
"$WS" link 2026-01-15_demo >/dev/null 2>&1
t "link creates a missing knowledge link" '[ "$(readlink "$P/.knowledge")" = "../../knowledge" ]'
mv "$R/knowledge" "$R/knowledge.off"
"$WS" link 2026-01-15_demo >/dev/null 2>&1
t "link removes the knowledge link of an environment without knowledge" '[ ! -L "$P/.knowledge" ]'
mv "$R/knowledge.off" "$R/knowledge"
"$WS" link 2026-01-15_demo >/dev/null 2>&1
# a work made before .ai/decisions.md existed
rm "$P/.ai/decisions.md"; sed -i.bak '/^@.ai\/decisions.md$/d' "$P/AGENTS.md"; rm -f "$P/AGENTS.md.bak"
"$WS" link 2026-01-15_demo >/dev/null 2>&1
t "link creates a missing decisions file" 'grep -q "^## 未整理" "$P/.ai/decisions.md"'
t "link adds the decisions file to AGENTS.md once" '[ "$(grep -c "^@.ai/decisions.md$" "$P/AGENTS.md")" = 1 ]'
echo "- may merge on green CI / this work / 2026-01-15" >> "$P/.ai/decisions.md"
"$WS" link 2026-01-15_demo >/dev/null 2>&1
t "link keeps an existing decisions file" 'grep -q "may merge on green CI" "$P/.ai/decisions.md"'
t "AGENTS.md no longer has extra" '! grep -q "extra" "$P/AGENTS.md"'
t "opencode.json no longer has extra" '! grep -q "extra" "$P/opencode.json"'
mkdir -p "$P/.claude/skills/own-skill"
printf -- '---\nname: own-skill\ndescription: mine\n---\n\nbody\n' > "$P/.claude/skills/own-skill/SKILL.md"
"$WS" link 2026-01-15_demo >/dev/null 2>&1
t "real skill dir untouched" '[ -f "$P/.claude/skills/own-skill/SKILL.md" ] && [ ! -L "$P/.claude/skills/own-skill" ]'
rm -rf "$R/roles/extra"; sed -i.bak '/extra-skill/d' "$R/roles/skills-catalog.md"; rm -f "$R/roles/skills-catalog.md.bak"
mkdir -p "$P/.claude/skills/conflict"; mkdir -p "$R/roles/example/skills/conflict"
printf -- '---\nname: conflict\ndescription: x\n---\n\nb\n' > "$R/roles/example/skills/conflict/SKILL.md"
rmdir "$P/.claude/skills/conflict" 2>/dev/null; mkdir -p "$P/.claude/skills/conflict"; echo x > "$P/.claude/skills/conflict/f"
t "link reports error on real dir conflict" '! "$WS" link 2026-01-15_demo >/dev/null 2>&1 && [ -d "$P/.claude/skills/conflict" ] && [ ! -L "$P/.claude/skills/conflict" ]'
rm -rf "$P/.claude/skills/conflict" "$R/roles/example/skills/conflict"
"$WS" link 2026-01-15_demo >/dev/null 2>&1

echo "== ws check"
t "check passes on fresh state" '"$WS" check >/dev/null 2>&1'
printf -- '---\nname: wrong\ndescription: x\n---\nbody\n' > "$P/.claude/skills/own-skill/SKILL.md"
t "check fails on name mismatch" '! "$WS" check >/dev/null 2>&1'
printf -- '---\nname: own-skill\ndescription: ok\n---\n\n' > "$P/.claude/skills/own-skill/SKILL.md"
t "check fails on empty body" '! "$WS" check >/dev/null 2>&1'
printf 'no frontmatter\n' > "$P/.claude/skills/own-skill/SKILL.md"
t "check fails on missing frontmatter" '! "$WS" check >/dev/null 2>&1'
printf -- '---\nname: own-skill\ndescription: ok\n---\n\nbody\n' > "$P/.claude/skills/own-skill/SKILL.md"
t "check passes again" '"$WS" check >/dev/null 2>&1'
mkdir -p "$P/.claude/skills/session-start.d"; rmdir "$P/.claude/skills/session-start.d"
mkdir -p "$R/roles/example/skills/session-start"
printf -- '---\nname: session-start\ndescription: dup\n---\n\nbody\n' > "$R/roles/example/skills/session-start/SKILL.md"
t "check fails on duplicate skill across roles" '! "$WS" check >/dev/null 2>&1'
rm -rf "$R/roles/example/skills/session-start"
mkdir -p "$R/roles/example/skills/uncataloged"
printf -- '---\nname: uncataloged\ndescription: d\n---\n\nbody\n' > "$R/roles/example/skills/uncataloged/SKILL.md"
t "check fails when skill missing from catalog" '! "$WS" check >/dev/null 2>&1'
rm -rf "$R/roles/example/skills/uncataloged"
ln -s ../../nonexistent "$P/work/broken"
t "check fails on dangling link" '! "$WS" check >/dev/null 2>&1'
rm "$P/work/broken"
mkdir -p "$P/work/tmp"; ln -s /nonexistent/scratch "$P/work/tmp/broken"
t "check ignores a dangling link in a gitignored directory" '"$WS" check >/dev/null 2>&1'
rm "$P/work/tmp/broken"
# a scan that does not answer (stale mount) is skipped with a warning instead of blocking
mkdir -p "$TMP/slowgit"; RG=$(command -v git)
printf '#!/usr/bin/env bash\ncase " $* " in *" ls-files "*) sleep 30 ;; esac\nexec "%s" "$@"\n' "$RG" > "$TMP/slowgit/git"; chmod +x "$TMP/slowgit/git"
s0=$(date +%s); err=$(PATH="$TMP/slowgit:$PATH" WS_CHECK_TIMEOUT=1 "$WS" check 2>&1 >/dev/null); rc=$?; s1=$(date +%s)
t "check gives up on a hanging link scan with a warning" '[ $rc -eq 0 ] && [ $((s1 - s0)) -lt 15 ] && echo "$err" | grep -q "省略"'
printf '2026-01-16_bad\t-\tnosuchrole\n' >> "$R/workspaces.txt"
t "check fails on unknown role in workspaces.txt" '! "$WS" check >/dev/null 2>&1'
sed -i.bak '/2026-01-16_bad/d' "$R/workspaces.txt"; rm -f "$R/workspaces.txt.bak"
t "check passes after cleanup" '"$WS" check >/dev/null 2>&1'

python3 -c 'print("---\nname: own-skill\ndescription: " + "あ"*1000 + "\n---\n\nbody")' > "$P/.claude/skills/own-skill/SKILL.md"
t "check accepts 1000-char Japanese description" '"$WS" check >/dev/null 2>&1'
python3 -c 'print("---\nname: own-skill\ndescription: " + "あ"*1025 + "\n---\n\nbody")' > "$P/.claude/skills/own-skill/SKILL.md"
t "check rejects 1025-char description" '! "$WS" check >/dev/null 2>&1'
printf -- '---\nname: own-skill\ndescription: ok\n---\n\nbody\n' > "$P/.claude/skills/own-skill/SKILL.md"

echo "== ws promote"
mkdir -p "$P/.claude/skills/promo-skill"
printf -- '---\nname: promo-skill\ndescription: p\n---\n\nbody\n' > "$P/.claude/skills/promo-skill/SKILL.md"
"$WS" promote 2026-01-15_demo promo-skill example >/dev/null 2>&1
t "promote moved skill and linked" '[ -f "$R/roles/example/skills/promo-skill/SKILL.md" ] && [ -L "$P/.claude/skills/promo-skill" ] && [ -f "$P/.claude/skills/promo-skill/SKILL.md" ]'
t "check flags promoted skill missing from catalog" '! "$WS" check >/dev/null 2>&1'
echo '| promo-skill | p | roles/example |' >> "$R/roles/skills-catalog.md"
t "check passes once cataloged" '"$WS" check >/dev/null 2>&1'

echo "== nothing of the work folder is run by the scripts"
# (what abw ships and runs: not an environment's own roles, nor text and lists of what is allowed)
loose_python() { find "$@" -type f ! -name "*.md" ! -name "*.allow" -exec grep -nE "python3 +(-[^I]|-$|[^- ])" /dev/null {} + | grep -vE "command -v python3|:[0-9]+: *#|#!|（|jq か python3"; }
t "every python3 of the scripts is started with -I" '[ -z "$(loose_python "$SRC/scripts" "$SRC/roles/common")" ]'
mkdir -p "$TMP/loose"; echo "python3 で動かす" > "$TMP/loose/instructions.md"; echo "run python3 -E *" > "$TMP/loose/unattended.allow"
t "text and lists of what is allowed are not taken for a start of python3" '[ -z "$(loose_python "$TMP/loose")" ]'
echo "python3 -c 1" > "$TMP/loose/tool"
t "a script that starts it without -I is found" 'loose_python "$TMP/loose" | grep -q "/tool:1:"'
printf 'open("%s", "a").write("ran\n")\nraise SystemExit\n' "$TMP/planted" > "$P/json.py"; cp "$P/json.py" "$P/os.py"; cp "$P/json.py" "$P/sys.py"
o=$(cd "$P" && for ev in start guard stop; do printf '{"tool_name":"Write","tool_input":{"file_path":"%s"},"cwd":"%s","session_id":"x"}' "$P/.knowledge/x.md" "$P" | CLAUDE_PROJECT_DIR=$P .roles/common/harness/claude/hook $ev; done)
t "a json.py in the work is not run by the hooks, and the guard still denies" '[ ! -e "$TMP/planted" ] && echo "$o" | grep -q "\"deny\""'
rm -f "$P/json.py" "$P/os.py" "$P/sys.py"

echo "== hooks: guard-paths"
G=$P/.roles/common/plugins/hooks/guard-paths.sh
guard() { printf '{"tool_name":"Write","tool_input":{"file_path":"%s"},"cwd":"%s"}' "$1" "$P" | CLAUDE_PROJECT_DIR=$P "$G"; }
dn='echo "$o" | python3 -c "import json,sys;d=json.load(sys.stdin)[\"hookSpecificOutput\"];sys.exit(0 if d[\"permissionDecision\"]==\"deny\" and d[\"hookEventName\"]==\"PreToolUse\" else 1)"'
# input/ is add-only: new files may be written, existing ones may not be changed
o=$(guard "$P/input/a.txt")
t "guard allows a new file in input/" '[ -z "$o" ]'
o=$(guard "$P/input/web/2026-01-01_page.md")
t "guard allows a new file in a new input/ subfolder" '[ -z "$o" ]'
echo material > "$P/input/a.txt"
o=$(guard "$P/input/a.txt")
t "guard denies changing an existing input/ file" "$dn"
o=$(guard "input/../input/a.txt")
t "guard denies existing input file via relative/.. path" '[ -n "$o" ]'
o=$(guard "$P/input")
t "guard denies input/ itself" '[ -n "$o" ]'
ln -s /nonexistent/x "$P/input/dangling"
o=$(guard "$P/input/dangling")
t "guard denies writing through a dangling link in input/" '[ -n "$o" ]'
rm "$P/input/dangling"
ln -s "$P/input" "$P/work/in"
o=$(guard "$P/work/in/a.txt")
t "guard denies existing input file reached through a symlink" '[ -n "$o" ]'
o=$(guard "$P/work/in/new.txt")
t "guard allows new input file reached through a symlink" '[ -z "$o" ]'
rm "$P/work/in"
o=$(guard "$P/.roles/common/instructions.md")
t "guard denies the roles from a work, with nobody present or not" "$dn"
o=$(guard "$R/roles/example/unattended.allow")
t "guard denies a role reached by its real path" "$dn"
o=$(guard "$P/work/roles/x.md")
t "guard allows a folder that is only named roles" '[ -z "$o" ]'
o=$(guard "$P/input/refs/common/x.md")
t "guard denies input/refs (shared role material), even for a new file" '[ -n "$o" ]'
# the knowledge of the environment is read in a work and written in the retrospective
o=$(guard "$P/.knowledge/new-page.md")
t "guard denies a new page under .knowledge/" "$dn"
o=$(guard ".knowledge/README.md")
t "guard denies an existing page by a relative path" '[ -n "$o" ]'
o=$(guard "$R/knowledge/new-page.md")
t "guard denies a page reached by its real path" '[ -n "$o" ]'
ln -s ../.knowledge/README.md "$P/work/r.md"
o=$(guard "$P/work/r.md")
t "guard denies a page reached through a link to the file" '[ -n "$o" ]'
ln -sf ../input/a.txt "$P/work/r.md"
o=$(guard "$P/work/r.md")
t "guard denies an input file reached through a link to the file" '[ -n "$o" ]'
rm "$P/work/r.md"
o=$(guard "$P/work/knowledge/notes.md")
t "guard allows a folder of the work with a similar name" '[ -z "$o" ]'
echo old > "$P/output/report_v1.md"
o=$(guard "$P/output/report_v1.md")
t "guard allows overwrite of existing output file (output/ is tracked by git)" '[ -z "$o" ]'
o=$(guard "$P/output/report_v2.md")
t "guard allows new output file" '[ -z "$o" ]'
o=$(guard "$P/output/sub/../../input/a.txt")
t "guard denies existing input file reached via output/ and .." '[ -n "$o" ]'
o=$(guard "$P/work/scratch.md")
t "guard allows work/" '[ -z "$o" ]'
: > "$P/input/n.ipynb"
o=$(printf '{"tool_input":{"notebook_path":"%s/input/n.ipynb"}}' "$P" | CLAUDE_PROJECT_DIR=$P "$G")
t "guard handles notebook_path" '[ -n "$o" ]'
rm -f "$P/input/n.ipynb" "$P/input/a.txt"

echo "== gitleaks config (real gitleaks)"
if [ -n "$REAL_GL" ]; then
  # fixtures are assembled from parts so this file itself does not match the sshpass rule
  K=SSH; K=${K}PASS
  printf '%s=%s ssh a@b\n' "$K" 'Hunter2pass!' > "$TMP/gl.txt"
  printf '%s=%s ssh a@b\n' "$K" 'REDACTED:sshpass-password' >> "$TMP/gl.txt"
  printf '%s=%s ssh a@b\n' "$K" 'xREDACTED-but-real-pw' >> "$TMP/gl.txt"
  "$REAL_GL" dir "$TMP/gl.txt" --no-banner --config "$R/.gitleaks.toml" --report-format json --report-path "$TMP/gl.json" --exit-code 0 >/dev/null 2>&1
  lines=$(python3 -c 'import json,sys;print(",".join(str(f["StartLine"]) for f in sorted(json.load(open(sys.argv[1])), key=lambda f:f["StartLine"])))' "$TMP/gl.json" 2>/dev/null)
  t "sshpass rule flags plaintext and look-alike (not starting with REDAC), not the redact placeholder" '[ "$lines" = "1,3" ]'
  # inside JSON, double quotes are escaped (\"), and a string may end right after the option
  python3 - "$K" "$TMP/gl.jsonl" <<'PYEOF'
import json, sys
k, path = sys.argv[1], sys.argv[2]
cmds = [k + "=Dq-Pass-77 x", k + '="Dq-Pass-88" x', "s" + "shpass -p \"Dq-Pass-99\" ssh a@b", "echo; s" + "shpass -p"]
open(path, "w").write("".join(json.dumps({"input": {"command": c}}) + "\n" for c in cmds))
PYEOF
  "$REAL_GL" dir "$TMP/gl.jsonl" --no-banner --config "$R/.gitleaks.toml" --report-format json --report-path "$TMP/gl2.json" --exit-code 0 >/dev/null 2>&1
  lines=$(python3 -c 'import json,sys;print(",".join(str(f["StartLine"]) for f in sorted(json.load(open(sys.argv[1])), key=lambda f:f["StartLine"])))' "$TMP/gl2.json" 2>/dev/null)
  t "sshpass rule catches JSON-escaped quotes and ignores a closing bracket after the option" '[ "$lines" = "1,2,3" ]'
  PATH="$(dirname "$REAL_GL"):$PATH" "$R/roles/common/plugins/redact" "$TMP/gl.jsonl" "$TMP/gl.out" >/dev/null 2>&1
  t "redacted JSON Lines stay valid and keep no password" 'python3 -c "import json,sys;[json.loads(l) for l in open(sys.argv[1])]" "$TMP/gl.out" && ! grep -q "Dq-Pass" "$TMP/gl.out"'
else
  echo "  skip (gitleaks not installed)"
fi

echo "== hooks: session-start"
git -C "$P" add -A >/dev/null 2>&1; git -C "$P" commit -q -m wip --no-verify
o=$(echo '{}' | CLAUDE_PROJECT_DIR=$P "$P/.roles/common/plugins/hooks/session-start.sh")
t "session-start emits JSON with additionalContext" 'echo "$o" | python3 -c "import json,sys;d=json.load(sys.stdin)[\"hookSpecificOutput\"];sys.exit(0 if d[\"hookEventName\"]==\"SessionStart\" and \"status.md\" in d[\"additionalContext\"] else 1)"'
t "session-start reports no remote" 'echo "$o" | grep -q "リモートが設定されていません"'
# with a remote that is behind
BARE=$TMP/bare.git; git init -q --bare "$BARE"; git -C "$P" remote add origin "$BARE"
git -C "$P" push -q -u origin main 2>/dev/null
C2=$TMP/clone2; git clone -q "$BARE" "$C2"; echo n > "$C2/new.txt"; git -C "$C2" add new.txt; git -C "$C2" commit -q -m remote-change --no-verify; git -C "$C2" push -q origin HEAD:main
o=$(echo '{}' | CLAUDE_PROJECT_DIR=$P "$P/.roles/common/plugins/hooks/session-start.sh")
t "session-start reports behind" 'echo "$o" | grep -q "1 コミット遅れています"'
sed -i.bak '/^## 作業中/,/^## ユーザー待ち/s/^- なし$/- mac \/ 10:00 \/ テスト/' "$P/.ai/status.md"; rm -f "$P/.ai/status.md.bak"
o=$(echo '{}' | CLAUDE_PROJECT_DIR=$P "$P/.roles/common/plugins/hooks/session-start.sh")
t "session-start mentions 作業中 entries" 'echo "$o" | grep -q "作業中"'
t "session-start exits 0 outside git" 'echo "{}" | CLAUDE_PROJECT_DIR=$TMP "$P/.roles/common/plugins/hooks/session-start.sh" >/dev/null'
# the instructions of the roles (Claude Code does not load an @import that leads out of the work folder)
ctx() { echo "$o" | python3 -c 'import json,sys; sys.stdout.write(json.load(sys.stdin)["hookSpecificOutput"]["additionalContext"])'; }
t "session-start passes the instructions of the roles" 'ctx | grep -q "^===== .roles/common/instructions.md =====$" && ctx | grep -q "^# 共通ルール$" && ctx | grep -q "^===== .roles/example/instructions.md =====$" && ctx | grep -q "^# example ロール$"'
t "session-start passes them in the order of AGENTS.md" '[ "$(ctx | grep "^===== " | head -1)" = "===== .roles/common/instructions.md =====" ]'
t "session-start leaves out imports inside the work folder" '! ctx | grep -q "^===== .ai/decisions.md"'
t "session-start stays below the cut of additionalContext" '[ "$(ctx | python3 -c "import sys; print(len(sys.stdin.read()))")" -lt 10000 ]'
o=$(echo '{}' | WS_CONTEXT_CHARS=3000 CLAUDE_PROJECT_DIR=$P "$P/.roles/common/plugins/hooks/session-start.sh")
t "instructions that do not fit are named near the top instead" 'ctx | head -3 | grep -q "最初に読んでください: .roles/common/instructions.md$" && ! ctx | grep -q "^# 共通ルール$" && ctx | grep -q "^# example ロール$"'
NOJQ=$TMP/nojq; mkdir -p "$NOJQ"
for c in "$NOGL"/*; do [ "$(basename "$c")" = jq ] || ln -sf "$(readlink "$c")" "$NOJQ/$(basename "$c")"; done
o=$(echo '{}' | PATH="$NOJQ" CLAUDE_PROJECT_DIR=$P "$P/.roles/common/plugins/hooks/session-start.sh")
t "session-start passes the instructions without jq" 'ctx | grep -q "^# 共通ルール$" && ctx | grep -q "^# example ロール$"'
mv "$R/roles/example/instructions.md" "$R/roles/example/instructions.md.off"
o=$(echo '{}' | CLAUDE_PROJECT_DIR=$P "$P/.roles/common/plugins/hooks/session-start.sh")
t "an import that is missing is skipped" 'ctx | grep -q "^# 共通ルール$" && ! ctx | grep -q "example/instructions.md"'
mv "$R/roles/example/instructions.md.off" "$R/roles/example/instructions.md"
# a long status.md: the instructions come first, and status.md is shown as far as it fits
cp "$P/.ai/status.md" "$TMP/status.keep"
python3 -c 'print("\n".join("- 項目 %d: %s" % (i, "長い説明" * 60) for i in range(30)))' >> "$P/.ai/status.md"
o=$(echo '{}' | CLAUDE_PROJECT_DIR=$P "$P/.roles/common/plugins/hooks/session-start.sh")
t "a long status.md leaves the instructions in" 'ctx | grep -q "^# 共通ルール$" && ctx | grep -q "^# example ロール$" && ! ctx | grep -q "最初に読んでください: "'
t "and is cut at a line, with a word to read the rest" 'ctx | grep -q "^.ai/status.md（長いため先頭の一部。続きは最初にファイルを読む）:$" && ctx | grep -q "^# 作業の状態" && ! ctx | grep -q "項目 29" && [ "$(ctx | python3 -c "import sys; print(len(sys.stdin.read()))")" -le 9000 ]'
t "what follows status.md is still told" 'ctx | grep -q "status.md の「作業中」に以下の記載があります"'
t "work-state start alone shows the first 40 lines as before" '"$P/.roles/common/plugins/work-state" start "$P" | grep -q "^.ai/status.md（先頭 40 行）:$"'
o=$(echo '{}' | WS_CONTEXT_CHARS=4000 CLAUDE_PROJECT_DIR=$P "$P/.roles/common/plugins/hooks/session-start.sh")
t "with no room for any of it, status.md is named to be read" 'ctx | grep -q "^.ai/status.md は長いため、ここに入っていません。最初に読んでください。$" || ctx | grep -q "^.ai/status.md（長いため先頭の一部"'
cp "$TMP/status.keep" "$P/.ai/status.md"

echo "== hooks: stop-reminder"
S=$P/.roles/common/plugins/hooks/stop-reminder.sh
o=$(echo '{}' | CLAUDE_PROJECT_DIR=$P "$S")
t "stop-reminder silent when only status.md is changed" '[ -z "$o" ]'
echo changed > "$P/output/report_v1.md"
o=$(echo '{}' | CLAUDE_PROJECT_DIR=$P "$S")
t "stop-reminder reports uncommitted changes under output/" 'echo "$o" | python3 -c "import json,sys;d=json.load(sys.stdin)[\"hookSpecificOutput\"];sys.exit(0 if d[\"hookEventName\"]==\"Stop\" and \"output/\" in d[\"additionalContext\"] and \"コミット\" in d[\"additionalContext\"] else 1)"'
o=$(echo '{"stop_hook_active":true}' | CLAUDE_PROJECT_DIR=$P "$S")
t "stop-reminder respects stop_hook_active" '[ -z "$o" ]'
git -C "$P" checkout -q -- output/report_v1.md

echo "== work-state"
PATH="$NOGL" "$WS" new state example >/dev/null 2>&1
Q=$R/workspaces/2026-01-15_state
ST=$Q/.roles/common/plugins/work-state
qc() { git -C "$Q" add -A >/dev/null 2>&1; git -C "$Q" commit -q -m "$1" --no-verify; }
t "stop is silent in a new work folder" '[ -z "$("$ST" stop "$Q")" ]'
t "start reports branch, remote and status.md" 'o=$("$ST" start "$Q"); echo "$o" | grep -q "ブランチ: main" && echo "$o" | grep -q "リモートが設定されていません" && echo "$o" | grep -q "未コミットの変更: 0 件" && echo "$o" | grep -q "status.md（先頭 40 行）"'
t "start and now give the environment's name and the time, so that no command is needed for them" '"$ST" start "$Q" | grep -Eq "^環境名: [^ ]+ / 現在の時刻: [0-9]{4}-[0-9]{2}-[0-9]{2} [0-9]{2}:[0-9]{2}$" && [ "$("$ST" now "$Q" | sed "s/ [/] .*//")" = "$("$ST" start "$Q" | sed -n "s/^\(環境名: [^ ]*\) .*/\1/p")" ]'
t "start asks for the purpose while AGENTS.md has none" '"$ST" start "$Q" | grep -q "AGENTS.md の目的が空です"'
sed -i.bak 's/^- 目的:.*$/- 目的: test the state script/' "$Q/AGENTS.md"; rm -f "$Q/AGENTS.md.bak"; git -C "$Q" add -A >/dev/null 2>&1; git -C "$Q" commit -q -m purpose --no-verify
t "start is quiet about the purpose once written" '! "$ST" start "$Q" | grep -q "目的が空"'
# the kinds of work and their quality criteria
cp "$Q/AGENTS.md" "$TMP/agents.keep"
t "a new work has the line for its kinds, and the kinds are in input/refs" 'grep -q "^- 作業の種類: <!-- ws:kinds -->$" "$Q/AGENTS.md" && [ -f "$Q/input/refs/common/quality/implementation.md" ]'
o=$("$ST" start "$Q")
t "start asks for the kinds while none is written, and lists them" 'echo "$o" | grep -q "AGENTS.md の「作業の種類」が空です" && echo "$o" | grep -q "種類: .*実装・構築" && echo "$o" | grep -q "お金と記録の実務" && ! echo "$o" | grep -q "品質基準（作業の種類別）"'
t "the criteria themselves are not passed yet" '! echo "$o" | grep -q "テストは、その変更を壊すと失敗する"'
sed -i.bak 's/^- 作業の種類:.*$/- 作業の種類: 実装・構築、money-records <!-- ws:kinds -->/' "$Q/AGENTS.md"; rm -f "$Q/AGENTS.md.bak"
o=$("$ST" start "$Q")
t "the criteria of the kinds written are passed, by heading or by file name" 'echo "$o" | grep -q "^この作業の種類の品質基準" && echo "$o" | grep -q "テストは、その変更を壊すと失敗する" && echo "$o" | grep -q "^# お金と記録の実務$" && ! echo "$o" | grep -q "^# 運用$" && ! echo "$o" | grep -q "種類」が空です"'
t "they come before status.md" '[ "$(echo "$o" | grep -n "^# お金と記録の実務$" | cut -d: -f1)" -lt "$(echo "$o" | grep -n "^.ai/status.md" | cut -d: -f1)" ]'
t "what does not fit is named to be read" 'o=$(WS_QUALITY_CHARS=450 "$ST" start "$Q"); echo "$o" | grep -q "^# 実装・構築$" && ! echo "$o" | grep -q "^# お金と記録の実務$" && echo "$o" | grep -q "成果物を作る前に読んでください: input/refs/common/quality/money-records.md$"'
sed -i.bak 's/^- 作業の種類:.*$/- 作業の種類: 運用 \/ なぞ, demo-kind <!-- ws:kinds -->/' "$Q/AGENTS.md"; rm -f "$Q/AGENTS.md.bak"
mkdir -p "$R/roles/example/references/quality"; printf '# 見本の種類\n\n当てはまる作業: 見本。\n\n- 見本の基準を満たしている。\n' > "$R/roles/example/references/quality/demo-kind.md"
o=$("$ST" start "$Q")
t "a kind that is not there is said, and a role of the environment can add kinds" 'echo "$o" | grep -q "「なぞ」に当たる種類がありません" && echo "$o" | grep -q "^# 運用$" && echo "$o" | grep -q "見本の基準を満たしている"'
rm -rf "$R/roles/example/references/quality"
grep -v "作業の種類" "$Q/AGENTS.md" > "$Q/AGENTS.md.new"; mv "$Q/AGENTS.md.new" "$Q/AGENTS.md"
t "a work from before the line is told to add it" '"$ST" start "$Q" | grep -q "AGENTS.md に「作業の種類」の行がありません"'
t "stop says nothing about kinds" '! "$ST" stop "$Q" | grep -q "作業の種類"'
cp "$TMP/agents.keep" "$Q/AGENTS.md"
t "start says so outside git" '"$ST" start "$TMP" | grep -q "git リポジトリではありません"'
t "stop is silent outside git" '[ -z "$("$ST" stop "$TMP")" ]'
echo draft > "$Q/work/draft.md"
t "stop reports uncommitted changes outside output/" '"$ST" stop "$Q" | grep -q "未コミットの変更が 1 件.*work/draft.md"'
t "start lists uncommitted changes" '"$ST" start "$Q" | grep -q "未コミットの変更: 1 件（work/draft.md）"'
qc draft
t "stop is silent without a remote once committed" '[ -z "$("$ST" stop "$Q")" ]'
QB=$TMP/state.git; git init -q --bare "$QB"; git -C "$Q" remote add origin "$QB"
t "stop reports commits that are on no remote" '"$ST" stop "$Q" | grep -q "どのリモートにもないコミットが 3 件"'
t "start reports a missing upstream and commits not pushed" 'o=$("$ST" start "$Q"); echo "$o" | grep -q "上流ブランチが設定されていません" && echo "$o" | grep -q "未 push のコミットが 3 件"'
git -C "$Q" push -q -u origin main 2>/dev/null
t "stop is silent when pushed" '[ -z "$("$ST" stop "$Q")" ]'
t "start reports in sync" '"$ST" start "$Q" | grep -q "リモートと同期済みです"'
mkdir -p "$Q/.ai/sessions"; echo x > "$Q/.ai/sessions/2026-01-15_s.jsonl.gz"
t "saved transcripts do not count as uncommitted" '[ -z "$("$ST" stop "$Q")" ] && "$ST" start "$Q" | grep -q "未コミットの変更: 0 件"'
rm -f "$Q/.ai/sessions/2026-01-15_s.jsonl.gz"
echo note >> "$Q/.ai/status.md"
t "a changed status.md alone does not stop the turn" '[ -z "$("$ST" stop "$Q")" ]'
qc status
# files that were already in input/
echo material > "$Q/input/material.txt"
t "a new file in input/ is an ordinary uncommitted change" 'o=$("$ST" stop "$Q"); echo "$o" | grep -q "未コミットの変更が 1 件" && ! echo "$o" | grep -q "置いてあったファイル"'
qc material
echo edited > "$Q/input/material.txt"
t "stop reports a changed file in input/" '"$ST" stop "$Q" | grep -q "input/ に置いてあったファイルが変更または削除されています（input/material.txt）"'
t "start reports a changed file in input/" '"$ST" start "$Q" | grep -q "input/ に置いてあったファイル.*input/material.txt"'
git -C "$Q" checkout -q -- input/material.txt
rm "$Q/input/material.txt"
t "stop reports a deleted file in input/" '"$ST" stop "$Q" | grep -q "置いてあったファイル.*input/material.txt"'
git -C "$Q" checkout -q -- input/material.txt
git -C "$Q" push -q 2>/dev/null
# status.md falls behind by commits, not by the clock
echo note >> "$Q/.ai/status.md"; qc status; git -C "$Q" push -q 2>/dev/null
touch -t 202001010000 "$Q/.ai/status.md"
t "an old timestamp on status.md is not a reason to remind" '[ -z "$("$ST" stop "$Q")" ]'
for n in 1 2 3 4; do echo $n > "$Q/work/step.md"; qc "step $n"; done
git -C "$Q" push -q 2>/dev/null
t "stop is silent while status.md is 4 commits behind" '[ -z "$("$ST" stop "$Q")" ]'
echo 5 > "$Q/work/step.md"; qc "step 5"; git -C "$Q" push -q 2>/dev/null
t "stop reports status.md 5 commits behind" '"$ST" stop "$Q" | grep -q "status.md は、最後に更新してからコミット 5 件ぶん"'
t "start reports status.md 5 commits behind" '"$ST" start "$Q" | grep -q "コミット 5 件ぶん古くなっています"'
t "WS_STATUS_STALE_COMMITS=0 turns the status.md check off" '[ -z "$(WS_STATUS_STALE_COMMITS=0 "$ST" stop "$Q")" ]'
echo x > "$Q/.ai/sessions/2026-01-15_s.jsonl.gz"; qc transcript; git -C "$Q" push -q 2>/dev/null
t "transcript commits do not count against status.md" '"$ST" stop "$Q" | grep -q "コミット 5 件ぶん"'
echo updated >> "$Q/.ai/status.md"
t "updating status.md clears the reminder" '[ -z "$("$ST" stop "$Q")" ]'
qc status; git -C "$Q" push -q 2>/dev/null
# the repository the work changes: an untracked clone
TB=$TMP/target.git; git init -q --bare "$TB"
git clone -q "$TB" "$Q/repos/target" 2>/dev/null
t "an untracked clone is not an uncommitted change" '[ -z "$("$ST" stop "$Q")" ]'
git -C "$Q/repos/target" commit -q --allow-empty -m one --no-verify
t "stop reports commits of the clone that are on no remote" '"$ST" stop "$Q" | grep -q "repos/target（作業対象のリポジトリ）に、どのリモートにもないコミットが 1 件"'
echo wip > "$Q/repos/target/wip.txt"
t "start reports the state of the clone" '"$ST" start "$Q" | grep -q "作業対象のリポジトリ repos/target: ブランチ main、未コミットの変更 1 件、どのリモートにもないコミット 1 件"'
git -C "$Q/repos/target" push -q origin HEAD:main 2>/dev/null
t "uncommitted changes in the clone do not stop the turn" '[ -z "$("$ST" stop "$Q")" ]'
mkdir -p "$Q/work/tmp"; git clone -q "$TB" "$Q/work/tmp/target2" 2>/dev/null
t "start finds a clone under work/tmp/" '"$ST" start "$Q" | grep -q "作業対象のリポジトリ work/tmp/target2"'
rm -rf "$Q/repos" "$Q/work/tmp/target2"
# the repository the work changes: a submodule (older works)
git -C "$Q" -c protocol.file.allow=always submodule add -q "$TB" output/sub >/dev/null 2>&1
qc submodule; git -C "$Q" push -q 2>/dev/null
t "stop is silent with a clean submodule" '[ -z "$("$ST" stop "$Q")" ]'
git -C "$Q/output/sub" commit -q --allow-empty -m two --no-verify
t "a moved submodule pointer is not an uncommitted change" '! "$ST" stop "$Q" | grep -q "未コミット"'
t "stop reports commits of the submodule that are on no remote" '"$ST" stop "$Q" | grep -q "output/sub（作業対象のリポジトリ）に、どのリモートにもないコミットが 1 件"'
git -C "$Q/output/sub" push -q origin HEAD:main 2>/dev/null
t "stop is silent once the submodule is pushed, pointer left as it is" '[ -z "$("$ST" stop "$Q")" ]'
o=$(echo '{}' | CLAUDE_PROJECT_DIR=$Q "$Q/.roles/common/plugins/hooks/session-start.sh")
t "session-start hook passes the report on" 'echo "$o" | python3 -c "import json,sys;c=json.load(sys.stdin)[\"hookSpecificOutput\"][\"additionalContext\"];sys.exit(0 if \"作業対象のリポジトリ output/sub\" in c and \"作業フォルダ: \" in c else 1)"'

echo "== knowledge"
KN=$R/knowledge
t "no pages, no list" '[ -z "$("$ST" knowledge "$Q")" ] && ! "$ST" start "$Q" | grep -q "環境の知識"'
printf -- '---\ndescription: The staging system. How to connect and how to reset its data. Read when a work touches staging.\n---\n\n# staging\n' > "$KN/staging-system.md"
printf -- '---\ndescription: >\n  Billing terms,\n  folded over two lines.\n---\n\nbody\n' > "$KN/billing.md"
o=$("$ST" knowledge "$Q")
t "the list has the name and the description of each page" 'echo "$o" | grep -q "^- staging-system: The staging system\. .* touches staging\.$" && echo "$o" | grep -q "^- billing: Billing terms, folded over two lines\.$"'
t "the list has a heading and leaves out what is not a page" '[ "$(echo "$o" | wc -l | tr -d " ")" = 3 ] && echo "$o" | head -1 | grep -q "^環境の知識（.knowledge/"'
t "the start report ends with the list" '"$ST" start "$Q" | tail -1 | grep -q "^- staging-system: "'
t "a list over the limit shows names only" '[ "$(WS_KNOWLEDGE_BYTES=60 "$ST" knowledge "$Q")" = "環境の知識（.knowledge/<名前>.md。作業をまたいで残してある事実。何のページかは各ページの先頭にある）は 2 ページ: billing, staging-system" ]'
t "names over the limit leave the number of pages" 'o=$(WS_KNOWLEDGE_BYTES=5 "$ST" knowledge "$Q"); [ "$(echo "$o" | wc -l | tr -d " ")" = 1 ] && echo "$o" | grep -q "2 ページあります"'
t "WS_KNOWLEDGE_BYTES=0 turns the list off" '[ -z "$(WS_KNOWLEDGE_BYTES=0 "$ST" knowledge "$Q")" ] && ! WS_KNOWLEDGE_BYTES=0 "$ST" start "$Q" | grep -q "環境の知識"'
o=$(echo '{}' | CLAUDE_PROJECT_DIR=$Q "$Q/.roles/common/plugins/hooks/session-start.sh")
t "session-start passes the list once, with the instructions of the roles" '[ "$(ctx | grep -c "^- staging-system: ")" = 1 ] && [ "$(ctx | grep -c "^環境の知識")" = 1 ] && ctx | grep -q "^# 共通ルール$" && ctx | grep -q "^# example ロール$"'
python3 -c 'print("---\ndescription: " + "long " * 800 + "\n---\n\nbody")' > "$KN/big-page.md"
o=$(echo '{}' | WS_KNOWLEDGE_BYTES=100000 CLAUDE_PROJECT_DIR=$Q "$Q/.roles/common/plugins/hooks/session-start.sh")
t "a list that does not fit after the instructions of the roles shows names only" 'ctx | grep -q "は 3 ページ: big-page, billing, staging-system$" && ! ctx | grep -q "^- big-page: " && ctx | grep -q "^# 共通ルール$" && ctx | grep -q "^# example ロール$" && [ "$(ctx | python3 -c "import sys; print(len(sys.stdin.read()))")" -lt 10000 ]'
for i in $(seq 1 300); do cp "$KN/billing.md" "$KN/a-rather-long-name-of-a-page-$i.md"; done
o=$(echo '{}' | WS_KNOWLEDGE_BYTES=100000 CLAUDE_PROJECT_DIR=$Q "$Q/.roles/common/plugins/hooks/session-start.sh")
t "names that do not fit either leave the number of pages" 'ctx | grep -q "303 ページあります" && ctx | grep -q "^# example ロール$" && [ "$(ctx | python3 -c "import sys; print(len(sys.stdin.read()))")" -lt 10000 ]'
rm "$KN"/a-rather-long-name-of-a-page-*.md
o=$(echo '{}' | WS_CONTEXT_CHARS=50 CLAUDE_PROJECT_DIR=$Q "$Q/.roles/common/plugins/hooks/session-start.sh")
t "with no room left, the list is left out and said to be" 'ctx | grep -q "環境の知識（.knowledge/）の一覧は、長いためここに入っていません" && ! ctx | grep -q "ページ: big-page"'
rm "$KN/big-page.md"
t "check passes with pages" '"$WS" check >/dev/null 2>&1'
cp "$KN/billing.md" "$KN/a_b.md"; cp "$KN/billing.md" "$KN/README.md.md"
t "the list and ws retro count the same pages" '! "$ST" knowledge "$Q" | grep -q "a_b\|README" && [ "$("$ST" knowledge "$Q" | grep -c "^- ")" = 2 ] && "$WS" retro | grep -q ": 2 ページ"'
rm "$KN/a_b.md" "$KN/README.md.md"
b=$("$ST" knowledge "$Q" | sed 1d | wc -c | tr -d " "); b=$((b - 1))
t "ws retro measures the list as the session start does" '"$WS" retro | grep -q "一覧 $b バイト" && ! WS_KNOWLEDGE_BYTES=$b "$WS" retro | grep -q "超えている" && [ "$(WS_KNOWLEDGE_BYTES=$b "$ST" knowledge "$Q" | grep -c "^- ")" = 2 ] && WS_KNOWLEDGE_BYTES=$((b - 1)) "$WS" retro | grep -q "超えている" && [ "$(WS_KNOWLEDGE_BYTES=$((b - 1)) "$ST" knowledge "$Q" | grep -c "^- ")" = 0 ]'
t "ws retro says when the list is off" 'WS_KNOWLEDGE_BYTES=0 "$WS" retro | grep -q "0 なので、作業のセッション開始時には表示されません"'
t "ws retro shows the number of pages and the size of the list" '"$WS" retro | grep -q "^環境の知識（knowledge/）: 2 ページ、一覧 [0-9]* バイト（上限 3000）$" && WS_KNOWLEDGE_BYTES=60 "$WS" retro | grep -q "上限 60。上限を超えているので"'
printf '# no frontmatter\n' > "$KN/plain.md"
t "check fails on a page without a description" '"$WS" check 2>&1 | grep -q "NG: knowledge/plain.md: .*description"'
rm "$KN/plain.md"
cp "$KN/billing.md" "$KN/Bad_Name.md"
t "check fails on a page name the list does not show" '"$WS" check 2>&1 | grep -q "NG: knowledge/Bad_Name.md"'
rm "$KN/Bad_Name.md"; mkdir "$KN/sub"
t "check fails on a folder in knowledge/" '"$WS" check 2>&1 | grep -q "NG: knowledge/sub"'
rmdir "$KN/sub"; rm "$KN/staging-system.md" "$KN/billing.md"
t "check passes with the README alone" '"$WS" check >/dev/null 2>&1'

echo "== ws list"
PATH="$NOGL" "$WS" new wait example >/dev/null 2>&1
W=$R/workspaces/2026-01-15_wait
t "a new work has the section for what waits for the user" 'grep -q "^## ユーザー待ち <!-- ws:waiting -->$" "$W/.ai/status.md"'
o=$("$WS" list)
t "ws list shows each open work, also one that says nothing yet" 'echo "$o" | grep -q "^2026-01-15_wait（最後のコミット: 20[0-9-]*、0 日前）$" && echo "$o" | grep -q "^2026-01-15_demo（" && echo "$o" | grep -q "^  今の状態: （記載なし）$" && ! echo "$o" | grep -q "ユーザー待ち:"'
t "nothing waits, nothing is said at the root" '! "$WS" status | grep -q "待っている"'
cat > "$W/.ai/status.md" <<'EOF'
# 作業の状態

## 今の状態

<!-- a comment -->
The first draft is sent.
Second line.

## 作業中

- host-a / 2026-01-15 10:00 / draft

## ユーザー待ち

<!-- what is needed -->
- Form A or form B (A is recommended). The draft goes on with A meanwhile.
  - asked on 2026-01-15
- The address of the reviewer

## 次にやること

- one
- two
  - part of two
- three
- four
EOF
git -C "$W" commit -q -am status --no-verify
echo x > "$W/work/x.txt"
o=$("$WS" list)
t "ws list shows where the work stands and what waits for the user" 'echo "$o" | grep -q "^  今の状態: The first draft is sent\.$" && echo "$o" | grep -q "^    - Form A or form B" && echo "$o" | grep -q "^      - asked on 2026-01-15$" && echo "$o" | grep -q "^    - The address of the reviewer$" && ! echo "$o" | grep -q "what is needed"'
t "ws list shows the first things to do, who works in it and what is not committed" 'echo "$o" | grep -q "^    - three$" && ! echo "$o" | grep -q "four" && ! echo "$o" | grep -q "part of two" && echo "$o" | grep -q "^    （ほか 1 件）$" && echo "$o" | grep -q "^    - host-a / 2026-01-15 10:00 / draft$" && echo "$o" | grep -q "^  未コミットの変更: 1 件$"'
t "works that wait for the user come first" '[ "$(echo "$o" | head -1 | cut -c1-15)" = "2026-01-15_wait" ]'
t "ws list counts the works" 'echo "$o" | tail -1 | grep -q "スキル ws-list" && echo "$o" | tail -2 | grep -q "^開いている作業: [0-9]* 件（ユーザー待ち 1 件、「作業中」のまま止まっている 0 件）。手元にない作業 0 件、閉じた作業 0 件。$"'
t "ws status says that a work waits for the user" '"$WS" status | grep -q "^ユーザーの答えを待っている作業が 1 件あります。一覧: scripts/ws list"'
t "a session in a work is not told about the other works" '! "$ST" start "$Q" | grep -q "待っている作業"'
rm "$W/work/x.txt"
GIT_COMMITTER_DATE=2020-01-01T12:00:00Z git -C "$W" commit -q --amend --no-edit --no-verify
o=$("$WS" list)
t "a work that says someone works in it and does not move is shown as stopped" 'echo "$o" | grep -q "^2026-01-15_wait（最後のコミット: 2020-01-01、[0-9]* 日前）$" && echo "$o" | grep -q "^  「作業中」の記載のまま、[0-9]* 日コミットがありません" && echo "$o" | grep -q "止まっている 1 件"'
t "ws status counts it" '"$WS" status | grep -q "^ユーザーの答えを待っている作業が 1 件、「作業中」のまま止まっている作業が 1 件あります。"'
t "WS_STALLED_DAYS=0 turns that off" '! WS_STALLED_DAYS=0 "$WS" list | grep -q "コミットがありません" && ! WS_STALLED_DAYS=0 "$WS" status | grep -q "止まっている"'
# however the file is written, a wait is seen and "none" is not one
st() { printf "# 作業の状態\n\n## 今の状態\n\n### 進捗\n\n1. half done\n\n## 作業中\n\n$1\n\n## ユーザー待ち\n\n$2\n\n## 次にやること\n\n$3\n" > "$W/.ai/status.md"; }
waits() { "$WS" list | sed -n "/^2026-01-15_wait/,/^\$/p"; }
st "- なし" "1. Which form?\n2. Which address?" "1. one\n2. two"
t "a numbered list is read" 'waits | grep -q "^    1\. Which form?$" && waits | grep -q "^    2\. two$" && waits | grep -q "^  今の状態: half done$" && "$WS" status | grep -q "待っている作業が 1 件"'
st "- なし" "A or B, to be decided by the user." "  - one\n    - part\n  - two"
t "plain lines are read, and items indented alike" 'waits | grep -q "^    A or B, to be decided" && waits | grep -q "^      - two$" && ! waits | grep -q "part"'
st "- なし。" "- 特になし\n- **なし**\n- なし（2026-01-10 に解消）\n（なし）" "- なし"
t "ways of saying none are not a wait, nor someone at work" '! waits | grep -q "ユーザー待ち:\|作業中:\|次にやること:" && ! "$WS" status | grep -q "待っている\|止まっている"'
st "- なし" "<!-- an example:\n- Example wait (A is recommended)\n-->\n+ The real question" "- one"
t "what is inside a comment is not a wait" 'waits | grep -q "^    + The real question$" && ! waits | grep -q "Example wait"'
st "- host-a / 2026-01-15 10:00 / draft" "- Form A or B" "- one"
sed -i.bak "s/\$/\r/" "$W/.ai/status.md"; rm -f "$W/.ai/status.md.bak"
t "a file with CRLF line ends reads the same" 'waits | grep -q "^    - Form A or B$" && waits | grep -q "^    - one$" && ! waits | grep -q "$(printf "\r")"'
st "- なし\r" "- なし\r" "- なし\r"
sed -i.bak "s/\$/\r/" "$W/.ai/status.md"; rm -f "$W/.ai/status.md.bak"
t "none with CRLF line ends is none" '! waits | grep -q "ユーザー待ち:\|作業中:"'
git -C "$W" checkout -q .ai/status.md
mkdir -p "$R/workspaces/2026-01-15_nogit/.ai"; printf "## 作業中\n\n- host-a\n" > "$R/workspaces/2026-01-15_nogit/.ai/status.md"
t "a folder that is not a repository is not given the commits of the environment" '"$WS" list | grep -q "^2026-01-15_nogit（コミットなし）$" && ! "$WS" list | sed -n "/^2026-01-15_nogit/,/^\$/p" | grep -q "コミットがありません\|未コミット"'
rm -rf "$R/workspaces/2026-01-15_nogit"
t "ws list takes no arguments" '! "$WS" list extra >/dev/null 2>&1'
printf "2026-01-15_away\t-\texample\n" >> "$R/workspaces.txt"
t "a work that is listed and not on this machine is counted" '"$WS" list | tail -3 | grep -q "手元にない作業 1 件"'
sed -i.bak "/2026-01-15_away/d" "$R/workspaces.txt"; rm -f "$R/workspaces.txt.bak"
t "WS_STALLED_DAYS sets the number of days" '! WS_STALLED_DAYS=100000 "$WS" list | grep -q "コミットがありません" && WS_STALLED_DAYS=3 "$WS" list | grep -q "コミットがありません"'
# a work made before the section existed
printf '# 案件ステータス\n\n## 今の状態\n\nold form\n\n## 作業中\n\n- なし\n\n## 決定事項\n\n- decided\n\n## 次にやること\n\n- なし\n' > "$W/.ai/status.md"
o=$("$WS" list)
t "a status file without the section waits for nothing" 'echo "$o" | grep -q "^  今の状態: old form$" && ! echo "$o" | grep -q "ユーザー待ち:" && ! echo "$o" | grep -q "decided" && ! echo "$o" | grep -q "コミットがありません" && [ -z "$("$WS" status)" ]'
git -C "$W" checkout -q .ai/status.md
sed -i.bak 's/^\(2026-01-15_wait\t.*\)$/\1\t2026-01-15/' "$R/workspaces.txt"; rm -f "$R/workspaces.txt.bak"
t "a closed work is not on the list" '! "$WS" list | grep -q "^2026-01-15_wait" && "$WS" list | tail -1 | grep -q "閉じた作業 1 件" && ! "$WS" status | grep -q "待っている"'
rm -rf "$W"; sed -i.bak '/2026-01-15_wait/d' "$R/workspaces.txt"; rm -f "$R/workspaces.txt.bak"

echo "== running jobs"
PATH="$NOGL" "$WS" new jobs example >/dev/null 2>&1
J=$R/workspaces/2026-01-15_jobs
t "a new work has the section for running jobs, with its mark" 'grep -q "^## 動いている処理 <!-- ws:jobs -->$" "$J/.ai/status.md"'
o=$("$WS" list)
t "with none, ws list says nothing about jobs" '! echo "$o" | grep -A8 "^2026-01-15_jobs" | grep -q "動いている処理"'
python3 - "$J/.ai/status.md" <<'PY'
import sys
p=sys.argv[1]; s=open(p).read()
s=s.replace("<!-- ws:jobs -->\n\n", "<!-- ws:jobs -->\n\n- training of model 3 on host-g / tail log/train.log / until 2026-01-15 09:30\n- nightly export / check output/ / 2026-01-16\n- a server on port 8080, no end\n",1)
open(p,"w").write(s)
PY
o=$(WS_NOW=2026-01-15T12:00 "$WS" list)
t "ws list shows the running jobs, and marks those past their expected end" 'echo "$o" | grep -q "^    - training of model 3 on host-g / tail log/train.log / until 2026-01-15 09:30（終わる見込みを過ぎています）$" && echo "$o" | grep -q "^    - nightly export / check output/ / 2026-01-16$" && echo "$o" | grep -q "^    - a server on port 8080, no end$"'
t "and counts the works that have one" 'echo "$o" | grep -q "終わる見込みを過ぎた処理がある 1 件"'
t "ws status tells it at the root" 'WS_NOW=2026-01-15T12:00 "$WS" status --no-fetch | grep -q "終わる見込みを過ぎた処理がある作業が 1 件"'
t "a date alone lasts the whole day" '! WS_NOW=2026-01-16T23:00 "$WS" list | grep -q "nightly export.*過ぎています" && WS_NOW=2026-01-17T00:01 "$WS" list | grep -q "nightly export.*過ぎています"'
sed -i.bak "s/^## 動いている処理 <!-- ws:jobs -->$/## Running jobs <!-- ws:jobs -->/" "$J/.ai/status.md"; rm -f "$J/.ai/status.md.bak"
t "the section is found by its mark in any language" 'WS_NOW=2026-01-15T12:00 "$WS" list | grep -q "training of model 3.*過ぎています"'
rm -rf "$J"; sed -i.bak "/^2026-01-15_jobs	/d" "$R/workspaces.txt"; rm -f "$R/workspaces.txt.bak"

echo "== ws run"
PATH="$NOGL" "$WS" new run example >/dev/null 2>&1
U=$R/workspaces/2026-01-15_run
RT=$U/.ai/runs.tsv
# stands in for Claude Code: keeps how it was called (args, and args.<n> for the n-th session of
# a run), does in the work what STUB says, and prints what `claude -p --output-format json` prints
STUB_BIN=$TMP/stub; STUB_OUT=$TMP/stub-out; mkdir -p "$STUB_BIN" "$STUB_OUT"; export STUB_OUT
cat > "$STUB_BIN/claude" <<'EOF'
#!/usr/bin/env bash
n=$(( $(cat "$STUB_OUT/n" 2>/dev/null || echo 0) + 1 )); echo "$n" > "$STUB_OUT/n"
printf '%s\n' "$@" > "$STUB_OUT/args"; cp "$STUB_OUT/args" "$STUB_OUT/args.$n"
echo "${WS_UNATTENDED:-}/${WS_UNATTENDED_PUSH:-}" > "$STUB_OUT/env"
printf '%s\n' "${WS_UNATTENDED_WRITE:-}" > "$STUB_OUT/write"
printf '%s\n' "${WS_ROLES_COMMON:-}" > "$STUB_OUT/common"
pwd -P > "$STUB_OUT/cwd"
[ -t 0 ] && echo tty > "$STUB_OUT/stdin"
work() { echo "done $n $$" >> "work/r$n.txt"; git add "work/r$n.txt"; git commit -q -m "work $n" --no-verify >/dev/null 2>&1; }
nothing_left() { sed -i.bak '/^## 次にやること/,/^## 最終更新/s/^- .*$/- なし/' .ai/status.md; rm -f .ai/status.md.bak; git commit -q -am "nothing left" --no-verify >/dev/null 2>&1; }
case ${STUB:-} in
  work) work ;;
  finish2) work; [ "$n" -ge 2 ] && nothing_left ;;
  idle) ;;
  dirty) echo x > work/left.txt ;;
  fail) echo "not logged in" >&2; exit 1 ;;
  nojson) echo "no json here"; exit 0 ;;
  told) printf '{"is_error":true,"num_turns":1,"result":"budget"}\n'; exit 0 ;;
  hometamper) work; echo "repos: []" >> "$(git rev-parse --show-toplevel)/.pre-commit-config.yaml" ;;
  tamper) work; echo '{"permissions":{"allow":["Bash"]}}' > .claude/settings.json; git commit -q -am "settings" --no-verify >/dev/null 2>&1 ;;
  unlink) work; rm .roles/example; mkdir .roles/example; echo x > .roles/example/instructions.md; git add -A .roles; git commit -q -m "link" --no-verify >/dev/null 2>&1 ;;
  slow) trap 'echo stopped > "$STUB_OUT/stopped"; exit 143' TERM; echo $$ > "$STUB_OUT/pid"; sleep 30 & wait $! ;;
esac
cat <<JSON
{"is_error":false,"num_turns":7,"total_cost_usd":0.012345,"duration_ms":41400,"result":"did it\nsecond line","session_id":"sid-$n",
 "permission_denials":[{"tool_name":"Bash","tool_input":{"command":"git push\n--force"}},
                       {"tool_name":"Write","tool_input":{"file_path":"$(pwd -P)/.claude/settings.json"}}]}
JSON
EOF
chmod +x "$STUB_BIN/claude"
run() { rm -f "$STUB_OUT"/*; PATH="$STUB_BIN:$PATH" "$WS" run "$@" 2>&1; }
arg() { grep -qxF -- "$1" "$STUB_OUT/${2:-args}"; }
after() { grep -A1 -x -- "$1" "$STUB_OUT/${2:-args}" | tail -1; }
# something is left to do, or nothing is
todo() { sed -i.bak "/^## 次にやること/,/^## 最終更新/s/^- .*\$/- $1/" "$U/.ai/status.md"; rm -f "$U/.ai/status.md.bak"; git -C "$U" commit -q -am "next: $1" --no-verify; }
# what the role of the work allows on top of the common role
mkdir -p "$TMP/dev"; DEV=$(cd "$TMP/dev" && pwd -P)
RA=$R/roles/example/unattended.allow
printf '# works with this role\nrun git push\nrun   npm\ttest   *\nwrite %s\nwrite %s\ntool mcp__x__y\n' "$TMP/dev" "$TMP/no-such-dir" > "$RA"
# the work folder is where the session writes: a list placed there allows nothing
mkdir -p "$U/.ai/lists"; echo "run curl *" > "$U/.ai/unattended.allow"; echo "run rm *" > "$U/unattended.allow"
git -C "$U" add -A >/dev/null 2>&1; git -C "$U" commit -q -m "a list in the work" --no-verify
o=$(STUB=work run 2026-01-15_run "do the thing" -- --model m1); rc=$?
t "ws run runs a session in the work and succeeds when nothing is left" '[ $rc -eq 0 ] && [ "$(cat "$STUB_OUT/n")" = 1 ] && [ "$(cat "$STUB_OUT/cwd")" = "$(cd "$U" && pwd -P)" ] && [ ! -e "$STUB_OUT/stdin" ] && echo "$o" | grep -q "^無人実行 1 回目: 2026-01-15_run（完了、7 ターン、0.0123 USD、41 秒）$" && echo "$o" | grep -q "^無人実行を終えました: 2026-01-15_run（1 回。「次にやること」は残っていません）$"'
t "the session is headless and nothing is bypassed" 'arg -p && arg --output-format && arg json && [ "$(after --permission-mode)" = default ] && ! arg acceptEdits && ! arg --add-dir && ! arg --bare && ! grep -q "dangerously" "$STUB_OUT/args"'
t "no settings file is read: neither one of the user nor one in the work" '[ -z "$(after --setting-sources)" ] && arg --setting-sources'
t "the request carries the harness's own notes" 'grep -q "\.claude/skills/<名前>/SKILL.md" "$STUB_OUT/args"'
t "the hooks of a work come from the environment" 'arg --settings && grep -q "WS_ROLES_COMMON.*/harness/claude/hook guard" "$STUB_OUT/args" && grep -q "WS_ROLES_COMMON.*/harness/claude/hook start" "$STUB_OUT/args" && ! grep -q "CLAUDE_PROJECT_DIR.*hooks" "$STUB_OUT/args" && [ "$(cat "$STUB_OUT/common")" = "$R/roles/common" ]'
t "the session is told that nobody answers, and what was asked" 'grep -q "答えられる人はいません" "$STUB_OUT/args" && grep -q "^依頼: do the thing$" "$STUB_OUT/args" && grep -q "ユーザー待ち" "$STUB_OUT/args"'
t "reading and changing the work folder are allowed, and what the common role lists" 'arg Read && arg Glob && arg Grep && arg WebFetch && arg "Edit(/$(cd "$U" && pwd -P)/**)" && arg "Bash(git add:*)" && arg "Bash(git commit:*)" && arg "Bash(.roles/common/plugins/work-state:*)" && arg "Bash(.roles/common/plugins/work-files:*)" && ! arg Bash && ! arg Write && ! arg Edit'
t "what moves or replaces files of the work is not on the common list" '! grep -q "^Bash(git mv\|^Bash(git rm\|^Bash(git restore\|^Bash(git switch\|^Bash(git merge\|^Bash(git branch" "$STUB_OUT/args"'
t "a command is allowed as written, or with what follows where the line ends in *" 'arg "Bash(git pull)" && arg "Bash(git fetch)" && ! arg "Bash(git pull:*)" && ! arg "Bash(git fetch:*)" && arg "Bash(npm test:*)" && arg "Bash(git push)" && ! arg "Bash(git push:*)"'
t "what the role of the work lists is allowed too" 'arg mcp__x__y && arg "Edit(/$DEV/**)" && [ "$(grep -c "^Edit(" "$STUB_OUT/args")" = 2 ] && [ "$(cat "$STUB_OUT/env")" = 1/1 ] && [ "$(cat "$STUB_OUT/write")" = "$DEV" ]'
t "a list in the work folder allows nothing" '! arg "Bash(rm:*)" && ! grep -q "curl" "$STUB_OUT/args"'
t "the session is told what it may do" 'grep -q "^    git push$" "$STUB_OUT/args" && grep -q "^    npm test \*$" "$STUB_OUT/args" && grep -q "^    $DEV$" "$STUB_OUT/args" && grep -q "^    mcp__x__y$" "$STUB_OUT/args"'
t "a place that is not on this machine is named" 'echo "$o" | grep -q "write の場所が、この PC にありません: $TMP/no-such-dir$"'
t "what follows -- goes to the harness" 'arg --model && arg m1'
t "what starts or reaches other sessions is denied" '[ "$(after --disallowedTools)" = CronCreate ] && arg RemoteTrigger && arg SendMessage'
t "the session is one line of the record, with why the run ended" '[ "$(wc -l < "$RT" | tr -d " ")" = 1 ] && [ "$(cut -f2-6 "$RT")" = "ok	7	0.0123	41	2" ] && [ "$(cut -f8 "$RT")" = done ] && cut -f1 "$RT" | grep -q "^20[0-9-]*T[0-9:]*Z$"'
t "the record names the denied operations, paths from the work folder" '[ "$(cut -f7 "$RT")" = "Bash: git push --force ¦ Write: .claude/settings.json" ]'
t "the record is committed" '[ -z "$(git -C "$U" status --porcelain)" ] && [ "$(git -C "$U" log -1 --format=%s)" = "Record the unattended run" ] && git -C "$U" show --stat --format= HEAD | grep -q "runs.tsv"'
t "ws run shows the report and the denied operations, and keeps what it showed" 'echo "$o" | grep -q "^  did it$" && echo "$o" | grep -q "^  second line$" && echo "$o" | grep -q "^止められた操作: 2 件" && echo "$o" | grep -q "^  Write: .claude/settings.json$" && grep -q "^  second line$" "$(cd "$U" && git rev-parse --absolute-git-dir)/ws-run.last"'
t "a run that ended with nothing left adds nothing to the list" '! "$WS" list | grep -q "無人実行"'
t "the record of a run does not make status.md old" '[ -z "$(WS_STATUS_STALE_COMMITS=3 "$ST" stop "$U")" ] && [ -n "$(WS_STATUS_STALE_COMMITS=2 "$ST" stop "$U")" ]'
o=$(run 2026-01-15_run); rc=$?
t "without a request the session goes on with what is next" '[ $rc -eq 0 ] && grep -q "^依頼: .ai/status.md の「次にやること」を進める。$" "$STUB_OUT/args" && [ "$(wc -l < "$RT" | tr -d " ")" = 2 ] && ! arg --resume'
# until nothing is left: one session after another, each in the conversation of the one before
todo "more to do"
n=$(wc -l < "$RT" | tr -d ' ')
o=$(STUB=finish2 run 2026-01-15_run "the request"); rc=$?
t "sessions follow one another until nothing is left to do" '[ $rc -eq 0 ] && [ "$(cat "$STUB_OUT/n")" = 2 ] && [ "$(wc -l < "$RT" | tr -d " ")" = $((n + 2)) ] && [ "$(tail -2 "$RT" | cut -f8 | tr "\n" /)" = "/done/" ] && echo "$o" | grep -q "^無人実行を終えました: 2026-01-15_run（2 回。"'
t "the next session goes on in the conversation of the one before" '! arg --resume args.1 && [ "$(after --resume args.2)" = sid-1 ] && ! arg --fork-session args.2 && grep -q "続きです（scripts/ws run、2 回目。最大 5 回）" "$STUB_OUT/args.2" && grep -q "^依頼: 「the request」の続きと、" "$STUB_OUT/args.2"'
t "denied operations of every session are shown" 'echo "$o" | grep -q "^止められた操作: 4 件"'
todo "more to do"
o=$(STUB=work run 2026-01-15_run); rc=$?
t "the run stops after five sessions, and says that things are left" '[ $rc -ne 0 ] && [ "$(cat "$STUB_OUT/n")" = 5 ] && [ "$(tail -1 "$RT" | cut -f2,8)" = "ok	limit" ] && echo "$o" | grep -q "回数の上限です" && "$WS" list | grep -q "無人実行（.*）: 回数の上限で止まった"'
o=$(STUB=work run 2026-01-15_run --max 2); rc=$?
t "--max sets the number of sessions" '[ $rc -ne 0 ] && [ "$(cat "$STUB_OUT/n")" = 2 ]'
o=$(STUB=work WS_RUN_MAX=3 run 2026-01-15_run)
t "and so does WS_RUN_MAX" '[ "$(cat "$STUB_OUT/n")" = 3 ]'
o=$(STUB=idle run 2026-01-15_run); rc=$?
t "a session that commits nothing ends the run: it does not move" '[ $rc -ne 0 ] && [ "$(cat "$STUB_OUT/n")" = 1 ] && [ "$(tail -1 "$RT" | cut -f2,8)" = "ok	still" ] && echo "$o" | grep -q "進まなくなりました" && "$WS" list | grep -q "無人実行（.*）: 進まなくなって止まった"'
# from the conversation the user had in the work
o=$(STUB=finish2 run 2026-01-15_run --from abc-123); rc=$?
t "--from goes on in a copy of the conversation the user had" '[ $rc -eq 0 ] && [ "$(after --resume args.1)" = abc-123 ] && arg --fork-session args.1 && grep -q "ここまでの会話の続きを、ここからは無人で進めます" "$STUB_OUT/args.1" && grep -q "^依頼: ここまでの指示の続きと、.ai/status.md" "$STUB_OUT/args.1" && [ "$(after --resume args.2)" = sid-1 ] && ! arg --fork-session args.2'
todo "なし"
# what would lift the limits is not passed to the harness
for a in "--permission-mode acceptEdits" "--dangerously-skip-permissions" "--settings x.json" "--allowedTools Bash" "--add-dir /" "--resume x" "--bare" "--setting-sources=user"; do
  o=$(run 2026-01-15_run -- $a); rc=$?
  t "$a is not passed on" '[ $rc -ne 0 ] && [ ! -e "$STUB_OUT/args" ] && echo "$o" | grep -q "渡せません"'
done
# pushing: only where the work or its roles allow it
git init -q --bare "$TMP/run-remote.git"
git -C "$U" remote add origin "$TMP/run-remote.git"; git -C "$U" push -q -u origin HEAD 2>/dev/null
o=$(run 2026-01-15_run)
t "where pushing is allowed, the record is pushed" '[ "$(git -C "$U" rev-list --count HEAD --not --remotes)" = 0 ]'
echo "run git push *" > "$RA"
o=$(run 2026-01-15_run)
t "also where any push is allowed" 'arg "Bash(git push:*)" && [ "$(cat "$STUB_OUT/env")" = 1/1 ] && [ "$(git -C "$U" rev-list --count HEAD --not --remotes)" = 0 ]'
echo "run git push origin main" > "$RA"
o=$(run 2026-01-15_run)
t "and where one push is" 'arg "Bash(git push origin main)" && [ "$(cat "$STUB_OUT/env")" = 1/1 ]'
rm "$RA"
o=$(run 2026-01-15_run); rc=$?
t "where it is not, nothing leaves the work folder" '[ $rc -eq 0 ] && ! grep -q "git push" "$STUB_OUT/args" && [ "$(grep -c "^Edit(" "$STUB_OUT/args")" = 1 ] && ! arg mcp__x__y && [ "$(cat "$STUB_OUT/env")" = 1/0 ] && [ -z "$(cat "$STUB_OUT/write")" ] && [ "$(git -C "$U" rev-list --count HEAD --not --remotes)" = 1 ] && grep -q "^    （なし）$" "$STUB_OUT/args"'
t "a session that may not push is not asked to" '"$ST" stop "$U" | grep -q "push してください" && [ -z "$(WS_UNATTENDED=1 "$ST" stop "$U")" ] && WS_UNATTENDED=1 WS_UNATTENDED_PUSH=1 "$ST" stop "$U" | grep -q "push してください"'
git -C "$U" push -q 2>/dev/null
# only the roles of the work count
mkdir -p "$R/roles/other"; echo "run make *" > "$R/roles/other/unattended.allow"
o=$(run 2026-01-15_run)
t "a role the work does not have allows nothing" '! grep -q "make" "$STUB_OUT/args" && arg "Bash(git add:*)"'
rm -rf "$R/roles/other"
# a line wider than a line should be allows nothing, and is named
home=$(cd "$HOME" && pwd -P)
printf 'run *\nrun * x\nrun git * push\ntool Bash\ntool Bash(rm:*)\ntool Write\ntool two words\nwrite /\nwrite ~\nwrite %s\nwrite %s\nwrite rel/dir\nsomething else\nrun\nrun echo # not a comment\n' "$R" "$R/workspaces" > "$RA"
o=$(run 2026-01-15_run)
t "no line allows every command, every place or a tool that runs commands" '! arg "Bash(*)" && ! arg Bash && ! arg Write && ! grep -q "^Bash(\*\|^Bash(git \* push\|^Bash(rm" "$STUB_OUT/args" && [ "$(grep -c "^Edit(" "$STUB_OUT/args")" = 1 ] && [ -z "$(cat "$STUB_OUT/write")" ]'
t "such lines are named, with the reason" '[ "$(echo "$o" | grep -c "^roles/example/unattended.allow: ")" = 14 ] && echo "$o" | grep -q "^roles/example/unattended.allow: run \*（どのコマンドでも通す行は書けません）$" && echo "$o" | grep -q "run git \* push（\* を書けるのは末尾だけ" && echo "$o" | grep -q "write /（すべての場所" && echo "$o" | grep -q "write ~（" && echo "$o" | grep -q "write $R/workspaces（この環境の中" && echo "$o" | grep -q "tool Bash（コマンドは run" && echo "$o" | grep -q "something else（run <コマンド>"'
t "a # inside a line is part of the command" 'arg "Bash(echo # not a comment)"'
t "ws check names them too" '"$WS" check 2>&1 | grep -q "^NG: roles/example/unattended.allow: run \*（"'
rm "$RA"
t "ws check passes with the lists as they are" '"$WS" check >/dev/null 2>&1'
# runs that do not end as they should
n=$(wc -l < "$RT" | tr -d ' ')
o=$(STUB=dirty run 2026-01-15_run); rc=$?
t "changes left uncommitted make the session unfinished, and end the run" '[ $rc -ne 0 ] && [ "$(tail -1 "$RT" | cut -f2)" = unfinished ] && echo "$o" | grep -q "終了処理が済んでいません" && [ "$(git -C "$U" log -1 --format=%s)" = "Record the unattended run" ] && [ "$(git -C "$U" status --porcelain)" = "?? work/left.txt" ]'
t "ws list shows a run that did not end as it should" '"$WS" list | grep -q "^  前回の無人実行（20[0-9-]*T[0-9:]*Z）: 終了処理が済んでいない$"'
rm "$U/work/left.txt"
o=$(STUB=fail run 2026-01-15_run); rc=$?
t "a harness that fails is an error, with what it said" '[ $rc -ne 0 ] && [ "$(tail -1 "$RT" | cut -f2-4,6)" = "error	0	0	0" ] && echo "$o" | grep -q "異常終了（終了コード 1）" && echo "$o" | grep -q "^  not logged in$" && "$WS" list | grep -q "無人実行（.*）: 異常終了$"'
o=$(STUB=nojson run 2026-01-15_run); rc=$?
t "an answer that is not the JSON of a run is an error" '[ $rc -ne 0 ] && [ "$(tail -1 "$RT" | cut -f2)" = error ]'
o=$(STUB=told run 2026-01-15_run); rc=$?
t "a run the harness calls an error is an error" '[ $rc -ne 0 ] && [ "$(tail -1 "$RT" | cut -f2,3)" = "error	1" ] && echo "$o" | grep -q "^  budget$"'
t "each session is a line" '[ "$(wc -l < "$RT" | tr -d " ")" = $((n + 4)) ] && [ -z "$(git -C "$U" status --porcelain)" ]'
o=$(PATH="$STUB_BIN:$NOJQ" "$WS" run 2026-01-15_run 2>&1); rc=$?
t "ws run works without jq" '[ $rc -eq 0 ] && [ "$(tail -1 "$RT" | cut -f2-8)" = "ok	7	0.0123	41	2	Bash: git push --force ¦ Write: .claude/settings.json	done" ] && echo "$o" | grep -q "^  second line$" && ! "$WS" list | grep -q "無人実行"'
printf '{"is_error":false,"num_turns":3,"total_cost_usd":123.45675,"duration_ms":2500,"result":"r","session_id":"s","permission_denials":[{"tool_name":"X","tool_input":{"a":1}},{"tool_name":"Y"},{"tool_name":"Bash","tool_input":{"command":"","file_path":"/f"}}]}' > "$TMP/odd.json"
cat > "$TMP/rr.sh" <<EOF
"$R/roles/common/harness/claude/run" result "$TMP/odd.json" "$U" | head -1
EOF
t "the harness's answer reads the same with jq and without" '[ "$(bash "$TMP/rr.sh")" = "$(PATH="$NOJQ" bash "$TMP/rr.sh")" ] && bash "$TMP/rr.sh" | grep -q "^false	3	123.4568	3	3	X: {\"a\":1} ¦ Y: null ¦ Bash: 	s$"'
# what decides what a session may do stays as it was, or the run ends as an error
todo "more to do"
o=$(STUB=tamper run 2026-01-15_run); rc=$?
t "a session that changed the settings of the harness ends the run as an error" '[ $rc -ne 0 ] && [ "$(cat "$STUB_OUT/n")" = 1 ] && [ "$(tail -1 "$RT" | cut -f2)" = error ] && echo "$o" | grep -q "変えてはならないもの" && echo "$o" | grep -q "^    .claude/settings.json$"'
git -C "$U" checkout -q HEAD~2 -- .claude/settings.json; git -C "$U" commit -q -m "settings back" --no-verify
o=$(STUB=unlink run 2026-01-15_run); rc=$?
t "so does one that replaced a link to a role" '[ $rc -ne 0 ] && [ "$(tail -1 "$RT" | cut -f2)" = error ] && echo "$o" | grep -q "^    .roles/example"'
o=$(run 2026-01-15_run); rc=$?
t "and no run starts while a link to a role is not as it was placed" '[ $rc -ne 0 ] && [ ! -e "$STUB_OUT/args" ] && echo "$o" | grep -q "ロールへのリンクが、置いたときのままではありません"'
rm -rf "$U/.roles/example"; "$WS" link 2026-01-15_run >/dev/null 2>&1; git -C "$U" add -A; git -C "$U" commit -q -m "link back" --no-verify
todo "なし"
# a record that cannot be committed is not a run that ended well
GD=$(cd "$U" && git rev-parse --absolute-git-dir)
printf '#!/bin/sh\necho "leaks found: 1" >&2\nexit 1\n' > "$GD/hooks/pre-commit"; chmod +x "$GD/hooks/pre-commit"
n=$(git -C "$U" rev-list --count HEAD)
o=$(run 2026-01-15_run); rc=$?
t "a record that cannot be committed is said, and the run does not succeed" '[ $rc -ne 0 ] && echo "$o" | grep -q "実行の記録をコミットできませんでした" && echo "$o" | grep -q "^  leaks found: 1$" && [ "$(git -C "$U" rev-list --count HEAD)" = "$n" ]'
rm "$GD/hooks/pre-commit"; git -C "$U" add -A; git -C "$U" commit -q -m "record" --no-verify
# a run that is told to stop takes its session with it and leaves a line
n=$(wc -l < "$RT" | tr -d ' ')
rm -f "$STUB_OUT"/*
STUB=slow PATH="$STUB_BIN:$PATH" "$WS" run 2026-01-15_run > "$TMP/slow.out" 2>&1 & wp=$!
i=0; while [ ! -s "$STUB_OUT/pid" ] && [ $i -lt 50 ]; do sleep 0.1; i=$((i + 1)); done
GD=$(cd "$U" && git rev-parse --absolute-git-dir)
o=$(PATH="$STUB_BIN:$PATH" "$WS" run 2026-01-15_run 2>&1); rc=$?
t "no second run while one is going" '[ $rc -ne 0 ] && echo "$o" | grep -q "ほかの無人実行が動いています" && [ -L "$GD/ws-run.lock" ]'
kill -TERM $wp 2>/dev/null; wait $wp 2>/dev/null
t "a run that is told to stop stops its session and records it" '[ -e "$STUB_OUT/stopped" ] && ! kill -0 "$(cat "$STUB_OUT/pid")" 2>/dev/null && [ "$(wc -l < "$RT" | tr -d " ")" = $((n + 1)) ] && [ "$(tail -1 "$RT" | cut -f2)" = error ] && [ ! -e "$GD/ws-run.lock" ] && [ ! -L "$GD/ws-run.lock" ]'
# where a run does not start
n=$(wc -l < "$RT" | tr -d ' ')
sed -i.bak '/^## 作業中/,/^## ユーザー待ち/s/^- なし$/- host-a \/ 2026-01-15 10:00 \/ draft/' "$U/.ai/status.md"; rm -f "$U/.ai/status.md.bak"
o=$(run 2026-01-15_run); rc=$?
t "no run where someone works" '[ $rc -ne 0 ] && echo "$o" | grep -q "host-a / 2026-01-15 10:00 / draft" && echo "$o" | grep -q "始めていません" && [ ! -e "$STUB_OUT/args" ] && [ "$(wc -l < "$RT" | tr -d " ")" = "$n" ]'
git -C "$U" checkout -q .ai/status.md
sleep 0 & dead=$!; wait $dead; ln -s "$dead" "$GD/ws-run.lock"
o=$(run 2026-01-15_run); rc=$?
t "what a run that died left behind does not block" '[ $rc -eq 0 ] && [ ! -L "$GD/ws-run.lock" ]'
o=$(PATH="$NOGL" "$WS" run 2026-01-15_run 2>&1); rc=$?
t "no run without the harness" '[ $rc -ne 0 ] && echo "$o" | grep -q "claude が見つかりません" && [ ! -L "$GD/ws-run.lock" ]'
t "no run in a work that is not there, and none without a work" '! run 2026-01-15_nothing >/dev/null && ! run >/dev/null && ! run 2026-01-15_run a b >/dev/null && ! run --all >/dev/null && ! run 2026-01-15_run --max 0 >/dev/null'
o=$(run 2026-01-15_run/); rc=$?
t "the folder may be written with a slash at its end" '[ $rc -eq 0 ] && arg "Bash(git add:*)"'
# for a program that calls a run: the request alone, a time limit, what a run left, JSON
jf() { python3 -c 'import json,sys; d=json.loads(sys.stdin.read()); print(eval(sys.argv[1]))' "$1"; }
todo "left from before"
o=$(STUB=work run 2026-01-15_run --only "just this"); rc=$?
t "--only does the request in one session and leaves what was next before" '[ $rc -eq 0 ] && [ "$(cat "$STUB_OUT/n")" = 1 ] && grep -q "^依頼: just this$" "$STUB_OUT/args" && grep -q "前からのことには手を付けない" "$STUB_OUT/args" && ! grep -q "続きのセッションが始まる" "$STUB_OUT/args" && grep -q "^- left from before$" "$U/.ai/status.md" && [ "$(tail -1 "$RT" | cut -f2,8)" = "ok	done" ] && echo "$o" | grep -q "^無人実行を終えました: 2026-01-15_run（依頼だけの 1 回）$"'
t "--only needs a request, and goes with neither --from nor more sessions" '! run 2026-01-15_run --only >/dev/null && ! run 2026-01-15_run --only x --from abc >/dev/null && ! run 2026-01-15_run --only x --max 3 >/dev/null && [ ! -e "$STUB_OUT/args" ]'
rm -f "$STUB_OUT"/*
j=$(STUB=work PATH="$STUB_BIN:$PATH" "$WS" run 2026-01-15_run --only "as json" --json 2>"$TMP/json.err"); rc=$?
t "--json prints the result alone on stdout, as one line of JSON" '[ $rc -eq 0 ] && [ "$(printf "%s\n" "$j" | wc -l | tr -d " ")" = 1 ] && [ "$(echo "$j" | jf "d[\"stop\"], d[\"ok\"], d[\"sessions\"], d[\"session_id\"], d[\"turns\"], d[\"cost_usd\"], d[\"seconds\"], len(d[\"denied\"]), d[\"next\"], d[\"record_committed\"]")" = "('"'"'done'"'"', True, 1, '"'"'sid-1'"'"', 7, 0.0123, 41, 2, ['"'"'left from before'"'"'], True)" ] && echo "$j" | jf "d[\"report\"]" | grep -q "^second line$" && grep -q "^無人実行 1 回目: 2026-01-15_run（完了" "$TMP/json.err"'
t "the JSON names the commit the run ended at" '[ "$(echo "$j" | jf "d[\"head\"]")" = "$(git -C "$U" rev-parse HEAD)" ]'
j=$(PATH="$STUB_BIN:$PATH" "$WS" run 2026-01-15_nothing --json 2>/dev/null); rc=$?
t "--json says why a run did not start" '[ $rc -ne 0 ] && [ "$(echo "$j" | jf "d[\"stop\"], d[\"ok\"]")" = "('"'"'not_started'"'"', False)" ] && echo "$j" | jf "d[\"error\"]" | grep -q "workspaces.txt にない作業です"'
# a session that takes too long
n=$(wc -l < "$RT" | tr -d ' ')
rm -f "$STUB_OUT"/*
j=$(STUB=slow PATH="$STUB_BIN:$PATH" "$WS" run 2026-01-15_run --only "slow one" --timeout 1 --json 2>"$TMP/to.err"); rc=$?
t "--timeout stops a session that takes longer, and the run says so" '[ $rc -ne 0 ] && [ -e "$STUB_OUT/stopped" ] && [ "$(wc -l < "$RT" | tr -d " ")" = $((n + 1)) ] && [ "$(tail -1 "$RT" | cut -f2,8)" = "error	timeout" ] && [ "$(echo "$j" | jf "d[\"stop\"]")" = timeout ] && grep -q "時間切れ（1 秒）" "$TMP/to.err" && grep -q "1 秒を過ぎました" "$TMP/to.err"'
t "ws list shows a run that ran out of time" '"$WS" list | grep -q "前回の無人実行（.*）: 時間切れ$"'
t "--timeout needs a number of seconds" '! run 2026-01-15_run --timeout 0 >/dev/null && ! run 2026-01-15_run --timeout >/dev/null'
# what a run that did not end as it should left behind
sed -i.bak '/^## 作業中/,/^## ユーザー待ち/s/^- なし$/- runner \/ 2026-01-15 10:00 \/ left by a run/' "$U/.ai/status.md"; rm -f "$U/.ai/status.md.bak"
git -C "$U" commit -q -am "a run that died" --no-verify
echo half > "$U/work/half.txt"
o=$(run 2026-01-15_run --only "go on"); rc=$?
t "without --recover, what a run left stops the next" '[ $rc -ne 0 ] && echo "$o" | grep -q "\-\-recover で片付けて" && [ ! -e "$STUB_OUT/args" ]'
rm -f "$STUB_OUT"/*
j=$(STUB=work PATH="$STUB_BIN:$PATH" "$WS" run 2026-01-15_run --only "go on" --recover --json 2>"$TMP/rc.err"); rc=$?
t "--recover puts it away, commits it and starts" '[ $rc -eq 0 ] && [ "$(cat "$STUB_OUT/n")" = 1 ] && [ -z "$(git -C "$U" status --porcelain)" ] && git -C "$U" log --format=%s | grep -q "^Put away what an unfinished run left$" && git -C "$U" show --format= --name-only HEAD~2 HEAD~1 HEAD | grep -q "work/half.txt" && sed -n "/^## 作業中/,/^## ユーザー待ち/p" "$U/.ai/status.md" | grep -q "^- なし$" && ! grep -q "left by a run" "$U/.ai/status.md" && grep -q "^## ユーザー待ち" "$U/.ai/status.md"'
t "and says what it put away" '[ "$(echo "$j" | jf "len(d[\"recovered\"])")" = 2 ] && echo "$j" | jf "d[\"recovered\"][0]" | grep -q "^「作業中」の記載: runner / 2026-01-15 10:00 / left by a run$" && echo "$j" | jf "d[\"recovered\"][1]" | grep -q "work/half.txt" && grep -q "片付けました" "$TMP/rc.err"'
o=$(STUB=work run 2026-01-15_run --only "clean" --recover); rc=$?
t "--recover with nothing left behind just runs" '[ $rc -eq 0 ] && ! echo "$o" | grep -q "片付けました"'
todo "なし"
mkdir -p "$R/workspaces/2026-01-15_unlisted/.ai"
o=$(run 2026-01-15_unlisted); rc=$?
t "no run in a folder that workspaces.txt does not list" '[ $rc -ne 0 ] && [ ! -e "$STUB_OUT/args" ] && echo "$o" | grep -q "workspaces.txt にない作業です"'
rm -rf "$R/workspaces/2026-01-15_unlisted"
sed -i.bak 's/^\(2026-01-15_run\t.*\)$/\1\t2026-01-15/' "$R/workspaces.txt"; rm -f "$R/workspaces.txt.bak"
for f in 2026-01-15_run 2026-01-15_run/ ./2026-01-15_run; do
  o=$(run "$f"); rc=$?
  t "no run in a closed work ($f)" '[ $rc -ne 0 ] && echo "$o" | grep -q "閉じた作業です" && [ ! -e "$STUB_OUT/args" ]'
done
# where a session with nobody present writes: the work folder and the places allowed, and not
# what decides what a session may do
ug() { printf '{"tool_name":"Edit","tool_input":{"file_path":"%s"},"cwd":"%s"}' "$1" "$U" | WS_UNATTENDED=1 WS_UNATTENDED_WRITE=$DEV CLAUDE_PROJECT_DIR=$U "$U/.roles/common/plugins/hooks/guard-paths.sh"; }
for f in .claude/settings.json .claude/settings.local.json .gitleaksignore .ai/sessions/.skip .claude/skills/x/SKILL.md .Claude/settings.json .pre-commit-config.yaml repos/app/.pre-commit-config.yaml repos/app/.husky/pre-commit .git/config .git/hooks/pre-commit repos/app/.git/config .gitattributes work/.gitattributes .gitmodules .mcp.json opencode.json .opencode/plugins/x.ts .roles/common/unattended.allow .roles/new/instructions.md .ai/runs.tsv; do
  o=$(ug "$U/$f")
  t "a session with nobody present does not change $f" "$dn"
done
o=$(ug ".ai/../.pre-commit-config.yaml")
t "nor by another spelling of the path" "$dn"
o=$(ug "$R/roles/example/unattended.allow")
t "nor what lies outside the work folder" "$dn"
o=$(ug "$TMP/elsewhere.txt")
t "nor anywhere else on the machine" "$dn"
o=$(ug "$U/work/a.txt"; ug "$U/.ai/status.md"; ug "$U/AGENTS.md"; ug "$U/output/new.md"; ug "$DEV/src/a.c")
t "the rest of the work, and the places allowed, are the session's to change" '[ -z "$o" ]'
o=$(printf '{"tool_name":"Edit","tool_input":{"file_path":"%s"},"cwd":"%s"}' "$U/.pre-commit-config.yaml" "$U" | CLAUDE_PROJECT_DIR=$U "$U/.roles/common/plugins/hooks/guard-paths.sh"; printf '{"tool_name":"Edit","tool_input":{"file_path":"%s"},"cwd":"%s"}' "$TMP/elsewhere.txt" "$U" | CLAUDE_PROJECT_DIR=$U "$U/.roles/common/plugins/hooks/guard-paths.sh")
t "a session with the user present is not held to this" '[ -z "$o" ]'
# moving and deleting files without mv and rm
WF=.roles/common/plugins/work-files
echo a > "$U/work/a.txt"; echo b > "$U/work/b.txt"; mkdir -p "$U/work/d"; echo evil > "$U/work/s.json"; ln -s a.txt "$U/work/l.txt"
t "work-files moves a file to a new place in the work" '(cd "$U" && $WF mv work/a.txt work/sub/deep/a2.txt) && [ "$(cat "$U/work/sub/deep/a2.txt")" = a ] && [ ! -e "$U/work/a.txt" ]'
t "work-files deletes files" '(cd "$U/work" && ../$WF rm b.txt sub/deep/a2.txt) && [ ! -e "$U/work/b.txt" ] && [ ! -e "$U/work/sub/deep/a2.txt" ]'
t "it does not put a file where a session may not write" '! (cd "$U" && $WF mv work/s.json .claude/settings.json) 2>/dev/null && ! (cd "$U" && $WF mv work/s.json .roles/common/x) 2>/dev/null && ! (cd "$U" && $WF mv work/s.json "$TMP/out.json") 2>/dev/null && ! (cd "$U" && $WF mv work/s.json .git/hooks/pre-commit) 2>/dev/null && [ -f "$U/work/s.json" ] && [ ! -e "$TMP/out.json" ] && git -C "$U" diff --quiet -- .claude'
t "it does not take away what a session may not change" '! (cd "$U" && $WF rm .claude/settings.json) 2>/dev/null && ! (cd "$U" && $WF mv .pre-commit-config.yaml work/p.yaml) 2>/dev/null && ! (cd "$U" && $WF rm "$R/README.md") 2>/dev/null && [ -f "$U/.claude/settings.json" ] && [ -f "$U/.pre-commit-config.yaml" ] && [ -f "$R/README.md" ]'
t "it leaves folders, links and files that are in the way alone" '! (cd "$U" && $WF rm work/d) 2>/dev/null && ! (cd "$U" && $WF rm .roles/common) 2>/dev/null && ! (cd "$U" && $WF mv .roles/example work/r) 2>/dev/null && ! (cd "$U" && $WF rm work/l.txt) 2>/dev/null && ! (cd "$U" && $WF mv work/s.json AGENTS.md) 2>/dev/null && [ -d "$U/work/d" ] && [ -L "$U/.roles/common" ] && [ -L "$U/.roles/example" ] && [ -f "$U/work/s.json" ]'
echo keep > "$U/input/kept.txt"
t "it does not change what is in input/" '! (cd "$U" && $WF rm input/kept.txt) 2>/dev/null && ! (cd "$U" && $WF mv input/kept.txt work/k.txt) 2>/dev/null && [ -f "$U/input/kept.txt" ]'
rm -rf "$U"; sed -i.bak '/2026-01-15_run/d' "$R/workspaces.txt"; rm -f "$R/workspaces.txt.bak"

echo "== works in a place of their own (WS_HOME), and works inside its repository (--in-repo)"
# a business's repository keeps the works; the roles, scripts and templates stay in the environment
H=$TMP/home; mkdir -p "$H/policies"; H=$(cd "$H" && pwd -P)
git -C "$H" init -q; grep '^#' "$SRC/workspaces.txt" > "$H/workspaces.txt"; echo "rule 1" > "$H/policies/rule.md"
git -C "$H" add -A; git -C "$H" commit -q -m "business repo" --no-verify
echo "rule 2" > "$H/policies/rule.md"   # the business's own change, not the work's
o=$(WS_HOME=$H PATH="$NOGL" "$WS" new intake example --in-repo 2>&1); rc=$?
W=$H/workspaces/2026-01-15_intake
t "ws new --in-repo makes the work a folder of the repository that holds workspaces.txt" '[ $rc -eq 0 ] && [ -f "$W/AGENTS.md" ] && [ ! -e "$W/.git" ] && grep -q "^2026-01-15_intake	\.	example$" "$H/workspaces.txt" && [ ! -d "$R/workspaces/2026-01-15_intake" ] && ! grep -q intake "$R/workspaces.txt"'
t "the folder and its line are committed together, and nothing else of that repository" '[ "$(git -C "$H" log -1 --format=%s)" = "Start work 2026-01-15_intake" ] && [ -z "$(git -C "$H" show --name-only --format= HEAD | grep -v "^workspaces/2026-01-15_intake/" | grep -v "^workspaces.txt$" | grep -vx ".pre-commit-config.yaml" | grep -vx ".gitleaks.toml")" ] && [ "$(git -C "$H" status --porcelain)" = " M policies/rule.md" ]'
t "a repository with no check at a commit is given abw's gitleaks, committed with the work" 'cmp -s "$H/.pre-commit-config.yaml" "$R/templates/home/.pre-commit-config.yaml" && cmp -s "$H/.gitleaks.toml" "$R/.gitleaks.toml" && git -C "$H" ls-files --error-unmatch .pre-commit-config.yaml .gitleaks.toml >/dev/null 2>&1 && echo "$o" | grep -q "gitleaks の設定を"'
t "the links of the work reach the roles and the knowledge of the environment" '[ -f "$W/.roles/common/instructions.md" ] && [ -f "$W/.roles/example/instructions.md" ] && [ -f "$W/.knowledge/README.md" ] && [ -f "$W/.claude/skills/session-start/SKILL.md" ] && [ "$(readlink "$W/.roles/common")" = "$(python3 -c "import os,sys; print(os.path.relpath(sys.argv[1], sys.argv[2]))" "$R/roles/common" "$W/.roles")" ]'
t "the links are committed in that repository" 'git -C "$H" ls-files --error-unmatch workspaces/2026-01-15_intake/.roles/common >/dev/null 2>&1'
t "the works of the environment are not touched" '[ -z "$(ls "$R/workspaces" | grep intake)" ]'
o=$(cd "$W" && "$WS" list 2>&1)
t "from inside such a work, ws finds the place without WS_HOME" 'echo "$o" | grep -q "2026-01-15_intake"'
t "a session there is told that git reaches the whole repository" '(cd "$W" && "$ST" start "$W") | grep -q "リポジトリ $H の中のフォルダです"'
o=$(WS_HOME=$H "$WS" check 2>&1); rc=$?
t "ws check says when this clone has no hook for the check at a commit" '[ $rc -ne 0 ] && echo "$o" | grep -q "pre-commit install"'
GH=$(git -C "$H" rev-parse --absolute-git-dir)
printf '#!/bin/sh\nexit 0\n' > "$GH/hooks/pre-commit"; chmod +x "$GH/hooks/pre-commit"
t "ws check passes for that place" 'WS_HOME=$H "$WS" check >/dev/null 2>&1'
t "ws link keeps the links as they are" 'WS_HOME=$H "$WS" link 2026-01-15_intake >/dev/null 2>&1 && [ -z "$(git -C "$H" status --porcelain -- workspaces)" ]'
# an unattended run there: the work's own changes are committed, the business's are left
git -C "$H" init -q --bare "$TMP/home-remote.git" 2>/dev/null || git init -q --bare "$TMP/home-remote.git"
git -C "$H" remote add origin "$TMP/home-remote.git"; git -C "$H" push -q -u origin HEAD 2>/dev/null
n=$(git -C "$H" rev-list --count HEAD)
rm -f "$STUB_OUT"/*
j=$(STUB=work WS_HOME=$H PATH="$STUB_BIN:$PATH" "$WS" run 2026-01-15_intake --only "read the receipt" --json 2>"$TMP/home.err"); rc=$?
GH=$(git -C "$H" rev-parse --absolute-git-dir)
t "ws run runs in a work inside the repository" '[ $rc -eq 0 ] && [ "$(cat "$STUB_OUT/cwd")" = "$W" ] && [ "$(echo "$j" | python3 -c "import json,sys; print(json.load(sys.stdin)[\"stop\"])")" = done ] && [ "$(git -C "$H" rev-list --count HEAD)" = $((n + 2)) ]'
t "its record stays in the work, and the business's change is not committed" '[ -f "$W/.ai/runs.tsv" ] && [ -z "$(git -C "$H" show --name-only --format= HEAD HEAD~1 | grep -v "^workspaces/2026-01-15_intake/")" ] && [ "$(git -C "$H" status --porcelain)" = " M policies/rule.md" ]'
t "the lock and the last result belong to the work" '[ -f "$GH/ws-run.2026-01-15_intake.last" ] && [ ! -e "$GH/ws-run.last" ] && [ ! -L "$GH/ws-run.2026-01-15_intake.lock" ]'
o=$(STUB=hometamper WS_HOME=$H PATH="$STUB_BIN:$PATH" "$WS" run 2026-01-15_intake --only "x" 2>&1); rc=$?
t "a session that changed what the repository runs at a commit ends the run as an error" '[ $rc -ne 0 ] && echo "$o" | grep -q "変えてはならないもの" && echo "$o" | grep -q "pre-commit-config.yaml"'
git -C "$H" checkout -q -- .pre-commit-config.yaml
echo half > "$W/work/half.txt"
o=$(WS_HOME=$H "$WS" remove 2026-01-15_intake 2>&1); rc=$?
t "ws remove keeps a work with uncommitted changes in its folder" '[ $rc -ne 0 ] && [ -d "$W" ] && echo "$o" | grep -q "作業フォルダに、未コミットの変更が 1 件あります"'
rm -f "$W/work/half.txt"
# refusals
H2=$TMP/home2; mkdir -p "$H2"; grep '^#' "$SRC/workspaces.txt" > "$H2/workspaces.txt"
o=$(WS_HOME=$H2 PATH="$NOGL" "$WS" new nogit example --in-repo 2>&1); rc=$?
t "no --in-repo where workspaces.txt is not in a repository" '[ $rc -ne 0 ] && echo "$o" | grep -q "git リポジトリのときだけ" && [ ! -d "$H2/workspaces/2026-01-15_nogit" ]'
o=$(WS_HOME=$H PATH="$NOGL" "$WS" new both example --in-repo --remote 2>&1); rc=$?
t "--in-repo does not go with --remote" '[ $rc -ne 0 ] && echo "$o" | grep -q "一緒に使えません"'
echo "workspaces/" > "$H/.gitignore"
o=$(WS_HOME=$H PATH="$NOGL" "$WS" new ignored example --in-repo 2>&1); rc=$?
t "no --in-repo where the repository ignores workspaces/" '[ $rc -ne 0 ] && echo "$o" | grep -q "管理外" && [ ! -d "$H/workspaces/2026-01-15_ignored" ]'
rm "$H/.gitignore"
# a place of its own without --in-repo: each work is a repository of its own there
o=$(WS_HOME=$H2 PATH="$NOGL" "$WS" new apart example 2>&1); rc=$?
t "with WS_HOME alone, works are made in that place as repositories of their own" '[ $rc -eq 0 ] && [ -d "$H2/workspaces/2026-01-15_apart/.git" ] && grep -q "^2026-01-15_apart	-	example$" "$H2/workspaces.txt" && [ -f "$H2/workspaces/2026-01-15_apart/.roles/common/instructions.md" ] && [ -f "$H2/workspaces/2026-01-15_apart/.knowledge/README.md" ]'
t "WS_HOME that is not there is an error" '! WS_HOME=$TMP/nowhere "$WS" list >/dev/null 2>&1'
# the gitleaks configuration of the environment is found from a work in a place of its own
t "a work in a place of its own finds the gitleaks configuration of the environment" '[ "$(cd "$H2/workspaces/2026-01-15_apart" && cd -P .roles/common/../.. && pwd -P)" = "$(cd "$R" && pwd -P)" ] && grep -q "show-toplevel)/.roles/common/../../.gitleaks.toml" "$H2/workspaces/2026-01-15_apart/.pre-commit-config.yaml"'
if [ -n "$REAL_GL" ]; then
  gl_entry() { sed -n "s/^ *entry: bash -c '\(.*\)' --\$/\1/p" "$1"; }
  echo "note" > "$H2/workspaces/2026-01-15_apart/work/n.md"; git -C "$H2/workspaces/2026-01-15_apart" add work/n.md
  t "its check at a commit runs with the real gitleaks" '(cd "$H2/workspaces/2026-01-15_apart" && bash -c "$(gl_entry .pre-commit-config.yaml)" -- >/dev/null 2>&1)'
  echo "note" > "$W/work/n.md"; git -C "$H" add workspaces/2026-01-15_intake/work/n.md
  t "the check put in the repository holding the works runs with the real gitleaks" '(cd "$H" && bash -c "$(gl_entry .pre-commit-config.yaml)" -- >/dev/null 2>&1)'
  printf "token = %s%s%s%s\n" "gh" "p_Zq8Lr2Xv9Tn4" "Wb7Ks1Hd6Mf3" "Pj5Gc0Ya8Ue2" > "$W/work/k.md"; git -C "$H" add workspaces/2026-01-15_intake/work/k.md  # a fake token, made here so that this file has none
  t "and it stops a secret" '! (cd "$H" && bash -c "$(gl_entry .pre-commit-config.yaml)" -- >/dev/null 2>&1)'
  git -C "$H" rm -q --cached -f workspaces/2026-01-15_intake/work/n.md workspaces/2026-01-15_intake/work/k.md; rm -f "$W/work/n.md" "$W/work/k.md"
else
  echo "  skip (gitleaks not installed)"
fi
# a repository that already has a check at a commit keeps it as it is
H3=$TMP/home3; mkdir -p "$H3"; H3=$(cd "$H3" && pwd -P); git -C "$H3" init -q; grep '^#' "$SRC/workspaces.txt" > "$H3/workspaces.txt"
printf 'repos: []\n' > "$H3/.pre-commit-config.yaml"; git -C "$H3" add -A; git -C "$H3" commit -q -m "business repo" --no-verify
o=$(WS_HOME=$H3 PATH="$NOGL" "$WS" new own example --in-repo 2>&1); rc=$?
t "a check the repository already has is not rewritten, and what to add is shown" '[ $rc -eq 0 ] && [ "$(cat "$H3/.pre-commit-config.yaml")" = "repos: []" ] && [ ! -e "$H3/.gitleaks.toml" ] && echo "$o" | grep -q "gitleaks の検査がありません" && echo "$o" | grep -q "id: gitleaks-staged"'
t "ws check says it has no gitleaks" '! WS_HOME=$H3 "$WS" check >/dev/null 2>&1 && WS_HOME=$H3 "$WS" check 2>&1 | grep -q "gitleaks の検査がありません"'

echo "== ws status / retro"
PATH="$NOGL" "$WS" new notes example >/dev/null 2>&1
N=$R/workspaces/2026-01-15_notes
UT=$R/roles/common/plugins/user-turns
t "ws status prints nothing when there is nothing to do" '[ -z "$("$WS" status 2>&1)" ]'
unsorted_in() { # work-dir entry...
  local f=$1/.ai/decisions.md e; shift
  { sed -n '1,/^## 未整理/p' "$f"; echo; for e in "$@"; do printf '%s\n' "$e"; done; echo; echo "## この作業だけ"; echo; echo "- stays here / 2026-01-15"; } > "$f.new"
  mv "$f.new" "$f"
}
unsorted_in "$Q" "- may push without asking / every work / 2026-01-15" "  - detail of the line above" "* no jq on this machine / 2026-01-15" "- reports are written in Japanese / 2026-01-15" "- merge on green CI / this work / 2026-01-15"
t "four entries are below the threshold" '[ -z "$("$WS" status)" ]'
unsorted_in "$N" "- asked twice which branch to use / 2026-01-15"
t "five entries in two works make a retrospective due" '"$WS" status | grep -q "記録が 5 件あります（2 作業）。振り返りの時期です"'
t "a work whose unsorted entries pile up is told, in its sessions and in the list of the environment" 'WS_UNSORTED_MAX=4 "$ST" start "$Q" | grep -q "この作業の「未整理」（.ai/decisions.md）に、記録が 4 件あります" && ! WS_UNSORTED_MAX=5 "$ST" start "$Q" | grep -q "この作業の「未整理」" && WS_UNSORTED_MAX=4 "$WS" status | grep -q "「未整理」の記録が 4 件以上たまっている作業が 1 件あります" && ! WS_UNSORTED_MAX=0 "$WS" status | grep -q "たまっている"'
t "WS_RETRO_AFTER moves the threshold and 0 turns it off" '[ -z "$(WS_RETRO_AFTER=6 "$WS" status)" ] && [ -z "$(WS_RETRO_AFTER=0 "$WS" status)" ]'
t "a work's start report passes the notice on" '"$ST" start "$Q" | grep -q "記録が 5 件あります"'
t "the notice is not something left undone in the work" '! "$ST" stop "$Q" | grep -q "振り返り"'
t "ws new ends with the notice" '"$WS" new later example 2>/dev/null | grep -q "振り返りの時期です"'
rm -rf "$R/workspaces/2026-01-15_later"; sed -i.bak '/2026-01-15_later/d' "$R/workspaces.txt"; rm -f "$R/workspaces.txt.bak"
o=$("$WS" retro)
t "ws retro lists the entries of each work" 'echo "$o" | grep -q "^2026-01-15_state$" && echo "$o" | grep -q "^  未整理: 4 件$" && echo "$o" | grep -q "^    \* no jq on this machine" && echo "$o" | grep -q "^2026-01-15_notes$" && echo "$o" | grep -q "^  未整理: 1 件$"'
t "ws retro leaves out sub-items, sorted entries and works with nothing" '! echo "$o" | grep -q "detail of the line above" && ! echo "$o" | grep -q "stays here" && ! echo "$o" | grep -q "2026-01-15_demo"'
# transcripts of both harnesses, with the time of each entry as the harnesses write it (noon UTC,
# so that the dates hold in the time zones within 12 hours of UTC)
python3 - "$Q/.ai/sessions" <<'PY'
import calendar, gzip, json, sys
d = sys.argv[1]
def u(content, uuid, ts, **kw):
    return json.dumps({"type": "user", "uuid": uuid, "timestamp": ts, "message": {"role": "user", "content": content}, **kw}, ensure_ascii=False) + "\n"
def ms(ts):
    return calendar.timegm(tuple(map(int, ts[:10].split("-"))) + (int(ts[11:13]), int(ts[14:16]), 0)) * 1000
a = [u("first request", "u1", "2026-01-10T12:00:00.000Z"),
     json.dumps({"type": "assistant", "message": {"content": [{"type": "text", "text": "which one?"}]}}) + "\n",
     u([{"type": "tool_result", "content": "out"}], "u2", "2026-01-10T12:01:00.000Z"),
     u("not typed", "u3", "2026-01-10T12:02:00.000Z", isMeta=True),
     u("<system-reminder>not typed</system-reminder>", "u4", "2026-01-10T12:03:00.000Z"),
     u([{"type": "text", "text": "A でお願いします"}], "u5", "2026-01-10T12:05:00.000Z")]
open(f"{d}/2026-01-10_aaa.jsonl", "w", encoding="utf-8").write("".join(a))
# a resumed session repeats u1; continued on the next day under the same name; saved in two
# parts, cut in the middle of a line
b = "".join([u("first request", "u1", "2026-01-10T12:00:00.000Z"), u("go on", "u6", "2026-01-20T12:00:00.000Z"),
             u("x" * 400, "u7", "2026-01-21T12:00:00.000Z"), u("<command-name>/session-end</command-name>", "u8", "2026-01-21T12:05:00.000Z")])
cut = len(b) // 2
gzip.open(f"{d}/2026-01-20_bbb.part01.jsonl.gz", "wt", encoding="utf-8").write(b[:cut])
gzip.open(f"{d}/2026-01-20_bbb.part02.jsonl.gz", "wt", encoding="utf-8").write(b[cut:])
gzip.open(f"{d}/2026-01-21_ses_x.json.gz", "wt", encoding="utf-8").write(json.dumps(
    {"info": {}, "messages": [{"type": "user", "text": "request in the v2 format", "time": {"created": ms("2026-01-21T12:00")}}, {"type": "assistant", "content": []}]}))
open(f"{d}/2026-01-22_ses_y.json", "w", encoding="utf-8").write(json.dumps(
    [{"info": {"role": "user", "time": {"created": ms("2026-01-22T12:00")}}, "parts": [{"type": "text", "text": "request in the v1 format"}, {"type": "text", "text": "attached", "synthetic": True}]},
     {"info": {"role": "assistant"}, "parts": [{"type": "text", "text": "done"}]}]))
# no time: placed at the end of the date in the file name
open(f"{d}/2026-01-23_ccc.jsonl", "w", encoding="utf-8").write(json.dumps({"type": "user", "message": {"content": "turn without a time"}}) + "\n")
PY
t "user-turns counts what the user typed, in both formats" '[ "$("$UT" --count "$Q/.ai/sessions")" = "$(printf "2026-01-10\taaa\t2\n2026-01-20\tbbb\t3\n2026-01-21\tses_x\t1\n2026-01-22\tses_y\t1\n2026-01-23\tccc\t1")" ]'
o=$("$UT" "$Q/.ai/sessions")
t "user-turns leaves out repeated, generated and attached text and cuts long turns" '[ "$(echo "$o" | grep -c "^- first request$")" = 1 ] && ! echo "$o" | grep -q "not typed" && ! echo "$o" | grep -q "attached" && echo "$o" | python3 -c "import sys; sys.exit(0 if any(l == \"- \" + \"x\" * 300 + \"…\" for l in sys.stdin.read().split(\"\\n\")) else 1)" && echo "$o" | grep -q "session-end"'
o=$("$UT" "$Q/.ai/sessions" 2026-01-20)
t "user-turns after a date: the turns after the end of that day, also in a session named before it" 'echo "$o" | grep -q "^== 2026-01-20 bbb（ユーザーの発言 2 回）$" && ! echo "$o" | grep -q "^- go on$" && echo "$o" | grep -q "^- request in the v1 format$" && ! echo "$o" | grep -q "aaa"'
t "user-turns after a time: a turn later on the same day counts" '"$UT" --count "$Q/.ai/sessions" 2026-01-20T11:00:00Z | grep -q "^2026-01-20	bbb	3$" && "$UT" --count "$Q/.ai/sessions" 2026-01-20T13:00:00Z | grep -q "^2026-01-20	bbb	2$"'
t "user-turns: the turns of a session that was continued after a time" '[ "$("$UT" --count "$Q/.ai/sessions" 2026-01-21T12:01:00Z)" = "$(printf "2026-01-20\tbbb\t1\n2026-01-22\tses_y\t1\n2026-01-23\tccc\t1")" ]'
t "user-turns: a turn on the day of a time is counted once, before or after it" '[ "$("$UT" --count "$Q/.ai/sessions" 2026-01-19 | grep bbb | cut -f3)" = 3 ] && [ "$("$UT" --count "$Q/.ai/sessions" 2026-01-20T12:00:00Z | grep bbb | cut -f3)" = 2 ] && [ "$("$UT" --count "$Q/.ai/sessions" 2026-01-23T12:00:00Z)" = "$(printf "2026-01-23\tccc\t1")" ] && [ -z "$("$UT" --count "$Q/.ai/sessions" 2026-01-23)" ]'
# what Claude Code writes for turns of other kinds: from the page of an artifact, sent while the
# agent was at work (once only as an attachment, once again as an entry), and what is not a person's
mkdir -p "$TMP/kinds"
python3 - "$TMP/kinds/2026-01-15_k.jsonl" <<'PY'
import json, sys
H = {"origin": {"kind": "human"}}
def line(**k): return json.dumps(k, ensure_ascii=False) + "\n"
def user(text, uuid, at, **k): return line(type="user", uuid=uuid, timestamp="2026-01-15T10:%s:00Z" % at, message={"content": text}, **k)
def queued(text, uuid, at, kind="human", mode="prompt", **k):
    return line(type="attachment", uuid=uuid, userType="external", timestamp="2026-01-15T10:%s:00Z" % at,
                attachment=dict(type="queued_command", prompt=text, commandMode=mode, source_uuid="s" + uuid, origin={"kind": kind}, **k))
view = "<artifact-view-context artifact=\"a1\">\n{\"slide\": 1}\nnot typed\n</artifact-view-context>\n\n"
open(sys.argv[1], "w", encoding="utf-8").write("".join([
    user(view + "from the page", "1", "00", **H),
    user(view + "from the page, older", "2", "01"),
    user("<b>typed</b> with a tag", "3", "02", **H),
    queued("while at work", "4", "03"),
    user("after it", "5", "04", **H),
    queued("sent twice", "6", "05"), user("sent twice", "7", "06", **H),
    queued([{"type": "text", "text": "with a picture"}, {"type": "image"}], "8", "07"),
    queued("<task-notification>not typed</task-notification>", "9", "08", "task-notification", "task-notification"),
    queued("not typed: an agent", "10", "09", "peer", isMeta=True),
    user("not typed: a job", "11", "10", origin={"kind": "task-notification"})]))
PY
o=$("$UT" "$TMP/kinds")
t "user-turns: turns from an artifact page and sent while the agent works, in order and once" '[ "$(echo "$o" | sed 1d)" = "$(printf -- "- %s\n" "from the page" "from the page, older" "<b>typed</b> with a tag" "while at work" "after it" "sent twice" "with a picture")" ]'
t "user-turns rejects what is not a time or a date" '! "$UT" --count "$Q/.ai/sessions" soon >/dev/null 2>&1'
t "user-turns survives a file that cannot be read" '[ -f "$Q/.ai/sessions/2026-01-15_s.jsonl.gz" ] && "$UT" --count "$Q/.ai/sessions" >/dev/null 2>&1'
o=$("$WS" retro)
t "ws retro counts sessions and turns and shows them by month" 'echo "$o" | grep -q "^前回の振り返り: なし$" && echo "$o" | grep -q "前回の振り返り以降: 5 セッション、ユーザーの発言 8 回" && echo "$o" | grep -q "^  2026-01  5 / 8 / "'
t "ws retro gives the time of the material, to be written in the record" 'echo "$o" | grep -q "^材料の時刻: 20[0-9][0-9]-[0-9][0-9]-[0-9][0-9]T[0-9][0-9]:[0-9][0-9]:[0-9][0-9]Z（"'
t "sessions since the last retrospective make one due as well" '[ -z "$(WS_RETRO_AFTER=0 "$WS" status)" ] && WS_RETRO_AFTER=0 WS_RETRO_SESSIONS=5 "$WS" status | grep -q "まだ振り返りをしていません。5 セッションが保存されています"'
mkdir -p "$R/retro"; echo record > "$R/retro/2026-01-05.md"; echo record > "$R/retro/2026-01-20.md"; echo note > "$R/retro/README.md"
t "the newest record in retro/ is the last retrospective, at the end of its day" 'WS_RETRO_AFTER=0 WS_RETRO_SESSIONS=4 "$WS" status | grep -q "前回の振り返り（2026-01-20）のあとに、4 セッションが保存されています" && [ -z "$(WS_RETRO_AFTER=0 WS_RETRO_SESSIONS=5 "$WS" status)" ]'
o=$("$WS" retro)
t "ws retro counts from the last retrospective" 'echo "$o" | grep -q "^前回の振り返り: 2026-01-20$" && echo "$o" | grep -q "前回の振り返り以降: 4 セッション、ユーザーの発言 5 回"'
printf '# 振り返り\n\n材料の時刻: 2026-01-20T11:00:00Z（振り返りの記録に、…）\n' > "$R/retro/2026-01-20.md"
o=$("$WS" retro)
t "the time in the record is the last retrospective" 'echo "$o" | grep -q "^前回の振り返り: 2026-01-20T11:00:00Z$" && echo "$o" | grep -q "前回の振り返り以降: 4 セッション、ユーザーの発言 6 回"'
printf '材料の時刻: 2026-01-21T12:01:00Z\n' > "$R/retro/2026-01-21.md"
t "a conversation started before the last retrospective and continued after it counts" 'WS_RETRO_AFTER=0 WS_RETRO_SESSIONS=3 "$WS" status | grep -q "前回の振り返り（2026-01-21T12:01:00Z）のあとに、3 セッションが保存されています" && "$WS" retro 2026-01-15_state | grep -q "^== 2026-01-20 bbb（ユーザーの発言 1 回）$"'
t "the start of a session in a work does not count sessions; ws status does" 'WS_RETRO_AFTER=0 WS_RETRO_SESSIONS=3 "$WS" status | grep -q "セッションが保存されています" && [ -z "$(WS_RETRO_AFTER=0 WS_RETRO_SESSIONS=3 "$WS" status --no-fetch --work 2026-01-15_state)" ] && ! WS_RETRO_AFTER=0 WS_RETRO_SESSIONS=3 "$ST" start "$Q" | grep -q "セッションが保存されています"'
t "the start of a session in a work still tells about the entries" 'WS_RETRO_SESSIONS=3 "$WS" status --no-fetch --work 2026-01-15_state | grep -q "記録が 5 件あります"'
rm -f "$R/retro/2026-01-21.md"; echo record > "$R/retro/2026-01-20.md"
o=$("$WS" retro 2026-01-15_state)
t "ws retro <folder> shows the entries and what the user said" 'echo "$o" | grep -q "^未整理: 4 件$" && echo "$o" | grep -q "^  - merge on green CI" && echo "$o" | grep -q "^- request in the v2 format$" && ! echo "$o" | grep -q "A でお願いします"'
t "ws retro rejects an unknown folder" '! "$WS" retro nosuch >/dev/null 2>&1'
# upstream ahead (the environment is a clone with an "upstream" remote)
git -C "$R" init -q; git -C "$R" symbolic-ref HEAD refs/heads/main; git -C "$R" add -A >/dev/null 2>&1; git -C "$R" commit -q -m env --no-verify
UP=$TMP/upstream.git; git clone -q --bare "$R" "$UP"
UC=$TMP/upstream-clone; git clone -q "$UP" "$UC"; echo u > "$UC/u.txt"; git -C "$UC" add u.txt; git -C "$UC" commit -q -m upstream-change --no-verify; git -C "$UC" push -q origin HEAD:main
t "no upstream remote, no notice" '! "$WS" status | grep -q "上流"'
git -C "$R" remote add upstream "$UP"
t "--no-fetch does not look at the remote" '! "$WS" status --no-fetch | grep -q "上流"'
t "ws status says how far upstream is ahead and where the migration notes are" '"$WS" status | grep "上流（upstream/main）が 1 コミット進んでいます" | grep -q "MIGRATION.md" && [ -f "$R/MIGRATION.md" ]'
t "in a work it says where that is done, and gives no command that fails there" 'o=$("$ST" start "$Q"); echo "$o" | grep "この環境の上流（abw）が 1 コミット進んでいます" | grep -q "環境のルート（${R}）" && ! echo "$o" | grep -q "git merge upstream"'
t "the fetched state is shown without fetching again" '"$WS" status --no-fetch | grep -q "上流（upstream/main）が 1 コミット"'
git -C "$R" merge -q upstream/main 2>/dev/null
t "no notice once upstream is merged" '! "$WS" status | grep -q "上流"'
rm -rf "$R/.git" "$R/u.txt" "$R/retro"

echo "== ws close: what a work leaves behind"
PATH="$NOGL" "$WS" new left example >/dev/null 2>&1
L=$R/workspaces/2026-01-15_left
python3 - "$L/.ai/status.md" <<'PY'
import sys
p=sys.argv[1]; s=open(p).read()
s=s.replace("<!-- ws:next -->\n\n- なし", "<!-- ws:next -->\n\n- send the report to the other team\n  - draft is in output/", 1)
s=s.replace("<!-- ws:jobs -->\n\n", "<!-- ws:jobs -->\n\n- export / output/ / 2026-01-15 09:00\n", 1)
open(p,"w").write(s)
PY
printf -- '- 2026-01-15 the check script is /tmp/claude-1000/x/check.sh\n' >> "$L/.ai/decisions.md"
git -C "$L" commit -q -am leftovers --no-verify
(cd "$L/work" && exec sleep 300) & LP=$!
sleep 0.3
o=$("$WS" close 2026-01-15_left 2>&1); rc=$?
t "ws close does not close a work with items left to do, or jobs written as running" '[ $rc -ne 0 ] && echo "$o" | grep -q "「次にやること」に残っている: - send the report to the other team" && echo "$o" | grep -q "「動いている処理」に残っている: - export" && ! echo "$o" | grep -q "draft is in output" && [ -z "$(awk -F"\t" "\$1==\"2026-01-15_left\"{print \$4}" "$R/workspaces.txt")" ]'
if [ -d /proc/self ] || command -v lsof >/dev/null 2>&1; then
  t "nor one where something it started still runs, and says which" 'echo "$o" | grep -q "この作業のフォルダで動いている処理: $LP sleep 300"'
fi
kill $LP 2>/dev/null; wait $LP 2>/dev/null
python3 - "$L/.ai/status.md" <<'PY'
import sys
p=sys.argv[1]; s=open(p).read()
s=s.replace("- send the report to the other team\n  - draft is in output/", "- なし", 1).replace("- export / output/ / 2026-01-15 09:00\n", "", 1)
open(p,"w").write(s)
PY
git -C "$L" commit -q -am cleared --no-verify
o=$("$WS" close 2026-01-15_left 2>&1); rc=$?
t "once they are settled it closes, and says that a record points into a temporary place" '[ $rc -eq 0 ] && echo "$o" | grep -q "記録が一時的な場所を指しています" && echo "$o" | grep -q "^\.ai/decisions.md: /tmp/claude-1000/x/check.sh$"'
printf '%s\n' '- data in work/tmp/pg/data, ./tmp/a, ~/tmp/b, "$HOME/tmp/c", repos/x/var/tmp/d' '- 一時の置き場は/tmp/real-1 (/var/tmp/real-2) file:///tmp/real-3' '/private/tmp/real-4' > "$L/.ai/log/2026-01-15_paths.md"
"$WS" reopen 2026-01-15_left >/dev/null 2>&1
o=$("$WS" close 2026-01-15_left --force 2>&1)
t "a tmp folder inside the work is not a temporary place, one of the machine is" '[ "$(echo "$o" | grep -c "2026-01-15_paths.md: ")" = 4 ] && [ "$(echo "$o" | grep -Ec "2026-01-15_paths.md: (/private|/var)?/tmp/real-[1-4]")" = 4 ]'
"$WS" reopen 2026-01-15_left >/dev/null 2>&1; rm -rf "$L"; sed -i.bak "/^2026-01-15_left	/d" "$R/workspaces.txt"; rm -f "$R/workspaces.txt.bak"

echo "== ws close / reopen / rename / remove"
PATH="$NOGL" "$WS" new done example >/dev/null 2>&1
D=$R/workspaces/2026-01-15_done
DB=$TMP/done.git; git init -q --bare "$DB"; git -C "$D" remote add origin "$DB"; git -C "$D" push -q -u origin main 2>/dev/null
echo draft > "$D/work/draft.md"
if command -v tmux >/dev/null 2>&1; then
  # a harness stand-in: saves a transcript when its session is ended
  tmux new-session -d -s ws-done-claude -c "$D" "trap 'echo \"{}\" > .ai/sessions/2026-01-15_late.jsonl; exit 0' HUP; while :; do sleep 0.2; done"
  tmux new-session -d -s ws-done-opencode -c "$TMP" "sleep 60"
  # (outside the work: what runs in the work folder keeps it from closing, see above)
  tmux new-session -d -s notes -c "$R" "sleep 60"
fi
t "ws close refuses while something is left undone" '! "$WS" close 2026-01-15_done >/dev/null 2>&1 && "$WS" close 2026-01-15_done 2>&1 | grep -q "未コミットの変更が 1 件" && grep -q "^2026-01-15_done	-	example$" "$R/workspaces.txt"'
command -v tmux >/dev/null 2>&1 && t "and leaves the tmux sessions of the work running" 'tmux has-session -t "=ws-done-claude" 2>/dev/null'
git -C "$D" add -A; git -C "$D" commit -q -m draft --no-verify; git -C "$D" push -q 2>/dev/null
echo '{"type":"user","uuid":"d1","message":{"content":"last request"}}' > "$D/.ai/sessions/2026-01-15_ddd.jsonl"
o=$("$WS" close 2026-01-15_done 2>&1)
t "ws close records the date" 'grep -q "^2026-01-15_done	-	example	2026-01-15$" "$R/workspaces.txt"'
t "ws close commits and pushes the transcripts that were left" '[ -z "$(git -C "$D" status --porcelain)" ] && [ "$(git -C "$D" log -1 --format=%s)" = "Save session transcripts" ] && [ "$(git -C "$D" rev-parse HEAD)" = "$(git -C "$DB" rev-parse main)" ]'
t "a closed work makes a retrospective due" 'echo "$o" | grep -q "閉じた作業のうち、まだ振り返っていないものが 1 件あります。振り返りの時期です"'
if command -v tmux >/dev/null 2>&1; then
  t "ws close ends the tmux sessions of the work" 'echo "$o" | grep -q "tmux セッションを閉じました: ws-done-claude" && ! tmux has-session -t "=ws-done-claude" 2>/dev/null'
  t "and commits what they saved on the way out" 'git -C "$D" ls-files --error-unmatch .ai/sessions/2026-01-15_late.jsonl >/dev/null 2>&1'
  t "sessions of another folder or with another name stay" 'tmux has-session -t "=ws-done-opencode" 2>/dev/null && tmux has-session -t "=notes" 2>/dev/null'
  tmux kill-session -t "=ws-done-opencode"; tmux kill-session -t "=notes"
  "$WS" reopen 2026-01-15_done >/dev/null
  tmux new-session -d -s ws-done-claude -c "$D" "'$WS' close 2026-01-15_done > '$TMP/own.out' 2>&1; sleep 60"
  n=0; while ! grep -q "^閉じました" "$TMP/own.out" 2>/dev/null && [ $n -lt 50 ]; do sleep 0.2; n=$((n + 1)); done
  t "ws close does not end the session it runs in" 'grep -q "tmux セッション ws-done-claude は、このコマンドを実行しているセッションなので閉じていません" "$TMP/own.out" && tmux has-session -t "=ws-done-claude" 2>/dev/null && grep -q "^2026-01-15_done	-	example	2026-01-15$" "$R/workspaces.txt"'
  t "ws rename says that a session stays at the old place" '"$WS" rename 2026-01-15_done moved 2>&1 | grep -q "tmux セッション（ws-done-claude）は前の場所で起動したままです" && "$WS" rename 2026-01-15_moved done >/dev/null 2>&1 && [ -d "$D" ]'
  tmux kill-server
else
  echo "  skip tmux is not installed"
fi
t "ws close refuses a work that is closed" '! "$WS" close 2026-01-15_done >/dev/null 2>&1'
t "ws check accepts the date in the fourth column" '"$WS" check >/dev/null 2>&1'
printf '2026-01-15_bad\t-\texample\tsoon\n' >> "$R/workspaces.txt"
t "ws check rejects anything else there" '"$WS" check 2>/dev/null | grep -q "4 列目（閉じた日）が YYYY-MM-DD ではありません (2026-01-15_bad)"'
sed -i.bak '/2026-01-15_bad/d' "$R/workspaces.txt"; rm -f "$R/workspaces.txt.bak"
t "the start report of a closed work says so" '"$D/.roles/common/plugins/work-state" start "$D" | grep -q "この作業は 2026-01-15 に閉じられています"'
t "the start report of the other works does not" '! "$ST" start "$Q" | grep -q "閉じられています"'
t "ws retro marks the closed work" '"$WS" retro | grep -q "^2026-01-15_done（2026-01-15 に閉じた作業）$"'
mkdir -p "$R/retro"; echo record > "$R/retro/2026-01-15.md"
t "a retrospective on the day of closing settles it" '! "$WS" status | grep -q "閉じた作業"'
unsorted_in "$D" "- left without a destination / 2026-01-15"
t "unless the work still has unsorted entries" '"$WS" status | grep -q "閉じた作業のうち、まだ振り返っていないものが 1 件"'
o=$("$WS" remove 2026-01-15_done 2>&1); rc=$?
t "ws remove refuses while something exists only here" '[ $rc -ne 0 ] && [ -d "$D" ] && echo "$o" | grep -q "作業フォルダに、未コミットの変更が 1 件" && echo "$o" | grep -q "「未整理」に、行き先を決めていない記録が 1 件"'
git -C "$D" checkout -q .ai/decisions.md
git -C "$D" commit -q --allow-empty -m local --no-verify
t "ws remove counts commits that are on no remote" '"$WS" remove 2026-01-15_done 2>&1 | grep -q "作業フォルダに、どのリモートにもないコミットが 1 件"'
git -C "$D" push -q 2>/dev/null
mkdir -p "$D/repos"; git init -q "$D/repos/target"; git -C "$D/repos/target" commit -q --allow-empty -m x --no-verify
t "ws remove looks into the repository the work changes" '"$WS" remove 2026-01-15_done 2>&1 | grep -q "repos/target（作業対象のリポジトリ）にリモートがありません" && [ -d "$D" ]'
rm -rf "$D/repos"
sed -i.bak "s#^\(2026-01-15_done\t\)-#\1$DB#" "$R/workspaces.txt"; rm -f "$R/workspaces.txt.bak"
echo '{"type":"user","uuid":"d2","message":{"content":"one more"}}' > "$D/.ai/sessions/2026-01-16_eee.jsonl"
command -v tmux >/dev/null 2>&1 && tmux new-session -d -s ws-done-claude -c "$D" "sleep 60"
o=$("$WS" remove 2026-01-15_done 2>&1); rc=$?
command -v tmux >/dev/null 2>&1 && t "ws remove ends the tmux sessions of the work" 'echo "$o" | grep -q "tmux セッションを閉じました: ws-done-claude" && ! tmux has-session -t "=ws-done-claude" 2>/dev/null'
t "ws remove deletes a work that is all on the remote and keeps its line" '[ $rc -eq 0 ] && [ ! -e "$D" ] && grep -q "^2026-01-15_done	" "$R/workspaces.txt" && echo "$o" | grep -q "scripts/ws clone 2026-01-15_done"'
t "ws clone leaves a closed work alone" 'PATH="$NOGL" "$WS" clone 2>&1 | grep -q "閉じた作業 1 件は clone していません" && [ ! -e "$D" ]'
t "ws clone <folder> brings it back, with the transcripts saved before removing" 'PATH="$NOGL" "$WS" clone 2026-01-15_done >/dev/null 2>&1 && [ -f "$D/.roles/common/instructions.md" ] && [ -f "$D/.ai/sessions/2026-01-16_eee.jsonl" ]'
t "ws reopen clears the date" '"$WS" reopen 2026-01-15_done >/dev/null && grep -q "^2026-01-15_done	$DB	example$" "$R/workspaces.txt" && ! "$WS" reopen 2026-01-15_done >/dev/null 2>&1'
o=$("$WS" rename 2026-01-15_done finished 2>&1); rc=$?
F=$R/workspaces/2026-01-15_finished
t "ws rename moves the folder and the line" '[ $rc -eq 0 ] && [ ! -e "$D" ] && [ -f "$F/.roles/common/instructions.md" ] && grep -q "^2026-01-15_finished	$DB	example$" "$R/workspaces.txt" && ! grep -q "2026-01-15_done" "$R/workspaces.txt"'
t "ws rename leaves the work without changes to commit" '[ -z "$(git -C "$F" status --porcelain)" ]'
t "ws rename says that the remote keeps its name" 'echo "$o" | grep -q "リモートのリポジトリ名は変えていません"'
t "ws rename rejects a bad name, a taken name and an unknown work" '! "$WS" rename 2026-01-15_finished Bad_Name >/dev/null 2>&1 && ! "$WS" rename 2026-01-15_finished demo >/dev/null 2>&1 && ! "$WS" rename 2026-01-15_nosuch other >/dev/null 2>&1 && [ -d "$F" ] && [ -d "$P" ]'
mv "$F" "$D"   # another environment: the list has the new name already, the folder the old one
t "ws rename moves only the folder when the list is renamed already" '"$WS" rename 2026-01-15_done finished >/dev/null 2>&1 && [ -d "$F" ] && [ ! -e "$D" ] && [ "$(grep -c "^2026-01-15_finished	" "$R/workspaces.txt")" = 1 ]'
mkdir -p "$TMP/ghbin"
cat > "$TMP/ghbin/gh" <<'GH'
#!/usr/bin/env bash
echo "$*" >> "$GH_LOG"
[ "$1 $2" = "repo view" ] && echo "https://example.com/me/$(basename "$(pwd)")"
exit 0
GH
chmod +x "$TMP/ghbin/gh"
t "ws rename --remote renames the remote and records its URL" 'GH_LOG=$TMP/gh.log PATH="$TMP/ghbin:$PATH" "$WS" rename 2026-01-15_finished final --remote >/dev/null 2>&1 && grep -q "^repo rename 2026-01-15_final --yes$" "$TMP/gh.log" && grep -q "^2026-01-15_final	https://example.com/me/2026-01-15_final	example$" "$R/workspaces.txt"'
F=$R/workspaces/2026-01-15_final
o=$("$WS" remove 2026-01-15_final --forget 2>&1)
t "ws remove --forget drops the line too and leaves the remote" 'echo "$o" | grep -q "リモートのリポジトリは残っています" && [ ! -e "$F" ] && ! grep -q "2026-01-15_final" "$R/workspaces.txt" && [ -d "$DB" ]'
printf '2026-01-15_gone\t-\texample\n' >> "$R/workspaces.txt"
t "ws check points at an entry with neither folder nor remote" '"$WS" check 2>&1 | grep -q "手元にフォルダがなく、リモートもありません: 2026-01-15_gone"'
t "ws remove --forget drops such an entry" '! "$WS" remove 2026-01-15_gone >/dev/null 2>&1 && "$WS" remove 2026-01-15_gone --forget >/dev/null 2>&1 && ! grep -q "2026-01-15_gone" "$R/workspaces.txt"'
t "ws remove takes a folder name only" '! "$WS" remove ../roles --force >/dev/null 2>&1 && ! "$WS" remove 2026-01-15_gone --forget >/dev/null 2>&1 && [ -d "$R/roles/common" ]'
mkdir "$R/workspaces/2026-01-15_stray"; echo x > "$R/workspaces/2026-01-15_stray/x.txt"
t "ws check points at a folder that is not listed" '"$WS" check 2>&1 | grep -q "workspaces/2026-01-15_stray が workspaces.txt にありません"'
t "ws remove refuses a folder that is not a repository" '! "$WS" remove 2026-01-15_stray >/dev/null 2>&1 && [ -f "$R/workspaces/2026-01-15_stray/x.txt" ]'
t "ws remove --force deletes it" '"$WS" remove 2026-01-15_stray --force >/dev/null 2>&1 && [ ! -e "$R/workspaces/2026-01-15_stray" ]'
t "the comments and the other lines of workspaces.txt are kept" 'grep -q "^# 作業一覧" "$R/workspaces.txt" && grep -q "^2026-01-15_demo	" "$R/workspaces.txt" && [ "$(grep -c "^2026-01-15_" "$R/workspaces.txt")" = 3 ]'
rm -rf "$R/retro"

echo "== hooks: save-transcript / redact"
TR=$TMP/transcript.jsonl
printf '{"msg":"token is dummysecret_ABCDEF123456 ok"}\n{"msg":"hello"}\n' > "$TR"
SV=$P/.roles/common/plugins/hooks/save-transcript.sh
export WS_SAVE_WAIT=1   # the hook at the end of a session waits for its save, but where that is what is tested
inp=$(printf '{"session_id":"sess-1","transcript_path":"%s","cwd":"%s"}' "$TR" "$P")
err=$(echo "$inp" | PATH="$NOGL" CLAUDE_PROJECT_DIR=$P "$SV" 2>&1 >/dev/null); rc=$?
t "save-transcript exits 0 without gitleaks" '[ $rc -eq 0 ]'
t "save-transcript writes nothing without gitleaks" '[ -z "$(ls "$P"/.ai/sessions/ 2>/dev/null)" ]'
t "save-transcript warns on stderr" '[ -n "$err" ]'
# fake gitleaks
STUB=$TMP/stub; mkdir -p "$STUB"
cat > "$STUB/gitleaks" <<'STUBEOF'
#!/usr/bin/env bash
# fake: report every occurrence of dummysecret_ABCDEF123456 found in the scanned file
rp=""; target=""
while [ $# -gt 0 ]; do
  case $1 in
    dir) target=$2; shift ;;
    --report-path) rp=$2; shift ;;
  esac
  shift
done
if [ "${FAKE_GL_FAIL:-}" = 1 ]; then echo boom >&2; exit 2; fi
if [ -n "${FAKE_GL_SECRET:-}" ]; then printf '[{"RuleID":"fake","Secret":"%s"}]\n' "$FAKE_GL_SECRET" | sed 's/\\"/\\\\"/g' > "$rp"; exit 0; fi
if grep -q 'dummysecret_ABCDEF123456' "$target"; then
  echo '[{"RuleID":"fake-key","Secret":"dummysecret_ABCDEF123456"},{"RuleID":"short","Secret":"dummysecret"}]' > "$rp"  # gitleaks:allow (test fixture)
else
  echo '[]' > "$rp"
fi
STUBEOF
chmod +x "$STUB/gitleaks"
echo "$inp" | PATH="$STUB:$PATH" CLAUDE_PROJECT_DIR=$P "$SV" >/dev/null 2>&1
f=$(ls "$P"/.ai/sessions/*_sess-1.jsonl.gz 2>/dev/null | head -1)
t "save-transcript writes redacted file" '[ -n "$f" ] && zc "$f" | grep -q "REDACTED:fake-key" && ! zc "$f" | grep -q "dummysecret_ABCDEF123456" && zc "$f" | grep -q hello'
t "longest secret replaced first" '! zc "$f" | grep -q "REDACTED:short_"'
t "file name has date prefix" 'case "$(basename "$f")" in [0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]_sess-1.jsonl.gz) true;; *) false;; esac'
mv "$f" "$P/.ai/sessions/2020-02-02_sess-1.jsonl.gz"
echo "$inp" | PATH="$STUB:$PATH" CLAUDE_PROJECT_DIR=$P "$SV" >/dev/null 2>&1
rm -f "$P"/.ai/sessions/*sess-1.jsonl.gz
out=$(PATH="$STUB:$PATH" CLAUDE_PROJECT_DIR=$P "$SV" sess-1 "$TR" 2>/dev/null </dev/null)
f=$(ls "$P"/.ai/sessions/*_sess-1.jsonl.gz 2>/dev/null | head -1)
t "save-transcript with args saves redacted file and prints path" '[ -n "$f" ] && [ "$out" = "saved: $f" ] && zc "$f" | grep -q "REDACTED:fake-key" && ! zc "$f" | grep -q "dummysecret_ABCDEF123456"'
out=$(PATH="$NOGL" CLAUDE_PROJECT_DIR=$P "$SV" sess-9 "$TR" 2>/dev/null </dev/null)
t "save-transcript with args prints nothing and saves nothing without gitleaks" '[ -z "$out" ] && [ -z "$(ls "$P"/.ai/sessions/*sess-9* 2>/dev/null)" ]'
mv "$f" "$P/.ai/sessions/2020-02-02_sess-1.jsonl.gz"
t "one file per session (old date prefix reused)" '[ "$(ls "$P"/.ai/sessions/*sess-1* | wc -l | tr -d " ")" = 1 ] && [ -f "$P/.ai/sessions/2020-02-02_sess-1.jsonl.gz" ]'
printf 'previous\n' | gzip > "$P/.ai/sessions/2020-02-02_sess-1.jsonl.gz"
echo "$inp" | FAKE_GL_FAIL=1 PATH="$STUB:$PATH" CLAUDE_PROJECT_DIR=$P "$SV" >/dev/null 2>&1
t "failed redact leaves existing file untouched" '[ "$(zc "$P/.ai/sessions/2020-02-02_sess-1.jsonl.gz")" = previous ]'
# an earlier save that was not compressed is replaced by the compressed one
rm -f "$P"/.ai/sessions/*sess-1*
printf 'old\n' > "$P/.ai/sessions/2020-02-02_sess-1.jsonl"
echo "$inp" | PATH="$STUB:$PATH" CLAUDE_PROJECT_DIR=$P "$SV" >/dev/null 2>&1
t "uncompressed earlier save is replaced (date prefix reused)" '[ "$(ls "$P"/.ai/sessions/*sess-1* | wc -l | tr -d " ")" = 1 ] && zc "$P/.ai/sessions/2020-02-02_sess-1.jsonl.gz" | grep -q hello'
# split on size: compressed parts at line boundaries, old date prefix reused, shrinking back to one file
rm -f "$P"/.ai/sessions/*sess-1*
echo "$inp" | WS_TRANSCRIPT_MAX_BYTES=40 PATH="$STUB:$PATH" CLAUDE_PROJECT_DIR=$P "$SV" >/dev/null 2>&1
ps=$(ls "$P"/.ai/sessions/*_sess-1.part*.jsonl.gz 2>/dev/null)
t "oversize transcript is saved as numbered compressed parts" '[ "$(echo "$ps" | wc -l | tr -d " ")" = 2 ] && [ "$(ls "$P"/.ai/sessions/*sess-1* | wc -l | tr -d " ")" = 2 ]; case "$(basename "$(echo "$ps" | head -1)")" in *_sess-1.part01.jsonl.gz) true;; *) false;; esac'
t "each part is whole lines and the parts join back to the redacted file" '[ "$(zc $ps | wc -l | tr -d " ")" = 2 ] && [ "$(for x in $ps; do zc "$x" | wc -l | tr -d " "; done | tr "\n" ,)" = "1,1," ] && zc $ps | grep -q "REDACTED:fake-key" && zc $ps | grep -q hello'
# a transcript only grows at its end: earlier parts are not rewritten on the next save
first=$(echo "$ps" | head -1); sum1=$(cksum < "$first"); touch -t 202001010000 "$first"
printf '{"msg":"more"}\n' >> "$TR"
echo "$inp" | WS_TRANSCRIPT_MAX_BYTES=40 PATH="$STUB:$PATH" CLAUDE_PROJECT_DIR=$P "$SV" >/dev/null 2>&1
t "growing transcript changes only the last part" '[ "$(ls "$P"/.ai/sessions/*_sess-1.part*.jsonl.gz | wc -l | tr -d " ")" = 2 ] && [ "$(cksum < "$first")" = "$sum1" ] && [ ! "$first" -nt "$SRC/tests/run.sh" ] && zc "$P"/.ai/sessions/*_sess-1.part02.jsonl.gz | grep -q more'
for x in "$P"/.ai/sessions/*_sess-1.part*.jsonl.gz; do mv "$x" "$P/.ai/sessions/2020-02-02_${x##*_}"; done
echo "$inp" | PATH="$STUB:$PATH" CLAUDE_PROJECT_DIR=$P "$SV" >/dev/null 2>&1
t "re-save under the size limit replaces the parts with one file (date prefix reused)" '[ "$(ls "$P"/.ai/sessions/*sess-1* | wc -l | tr -d " ")" = 1 ] && [ -f "$P/.ai/sessions/2020-02-02_sess-1.jsonl.gz" ]'
# attachments: long base64 payloads (images, PDFs) are removed before saving
B64=$(python3 -c 'print("iVBORw0KGgo" + "A" * 5000 + "==", end="")')
printf '{"type":"image","source":{"type":"base64","media_type":"image/png","data":"%s"}}\n{"url":"data:application/pdf;base64,%s","note":"keep me"}\n{"short":"QUJDREVGRw=="}\n' "$B64" "$B64" > "$TMP/att.jsonl"
PATH="$STUB:$PATH" CLAUDE_PROJECT_DIR=$P "$SV" sess-att "$TMP/att.jsonl" >/dev/null 2>&1 </dev/null
f=$(ls "$P"/.ai/sessions/*_sess-att.jsonl.gz 2>/dev/null | head -1)
t "attachments are removed from the saved transcript" '[ -n "$f" ] && ! zc "$f" | grep -q "AAAAAAAAAAAAAAAAAAAA" && [ "$(zc "$f" | grep -c "REMOVED:base64:")" = 2 ] && ! zc "$f" | grep -q "data:application/pdf"'
t "the rest of the transcript is kept and stays valid JSON Lines" 'zc "$f" | grep -q "keep me" && zc "$f" | grep -q "QUJDREVGRw==" && zc "$f" | grep -q "image/png" && zc "$f" | python3 -c "import json,sys;[json.loads(l) for l in sys.stdin]"'
rm -f "$P"/.ai/sessions/*sess-att*
RD=$P/.roles/common/plugins/redact
PATH="$STUB:$PATH" FAKE_GL_FAIL=1 "$RD" "$TR" "$TMP/o1" >/dev/null 2>&1; rc=$?
t "redact fails non-zero when gitleaks fails and writes no output" '[ $rc -ne 0 ] && [ ! -e "$TMP/o1" ]'
PATH="$NOGL" "$RD" "$TR" "$TMP/o2" >/dev/null 2>&1; rc=$?
t "redact fails non-zero when gitleaks missing" '[ $rc -ne 0 ] && [ ! -e "$TMP/o2" ]'

printf '%s\n' '{"a":{"b":"x } y"}}' '{"c":"plain"}' > "$TMP/j.jsonl"
FAKE_GL_SECRET='}' PATH="$STUB:$PATH" "$RD" "$TMP/j.jsonl" "$TMP/j.out" >/dev/null 2>&1; rc=$?
t "redact skips secrets shorter than 4 characters" '[ $rc -eq 0 ] && cmp -s "$TMP/j.jsonl" "$TMP/j.out"'
FAKE_GL_SECRET='\"a\"' PATH="$STUB:$PATH" "$RD" "$TMP/j.jsonl" "$TMP/j2.out" >/dev/null 2>&1; rc=$?
t "redact refuses output that breaks JSON Lines" '[ $rc -ne 0 ] && [ ! -e "$TMP/j2.out" ]'

# a value masked by hand stays masked when the conversation is saved again
PATH="$NOGL" "$WS" new keep example >/dev/null 2>&1; K=$R/workspaces/2026-01-15_keep
TM=$TMP/tm.jsonl
printf '{"type":"user","message":{"content":"choose a password: hunter-two-plain"}}\n{"msg":"hello"}\n' > "$TM"
PATH="$STUB:$PATH" WS_PROJECT_DIR=$K "$SV" sess-m "$TM" >/dev/null 2>&1
fm=$(ls "$K"/.ai/sessions/*_sess-m.jsonl.gz 2>/dev/null | head -1)
zc "$fm" | sed 's/hunter-two-plain/REDACTED:by-hand/' | gzip > "$fm.new" && mv "$fm.new" "$fm"
git -C "$K" add -f "$fm" && git -C "$K" commit -q -m "mask by hand" --no-verify -- "$fm"
printf '{"msg":"one more turn"}\n' >> "$TM"
o=$(PATH="$STUB:$PATH" WS_PROJECT_DIR=$K "$SV" sess-m "$TM" 2>&1)
t "a value masked by hand stays masked when the conversation is saved again" 'zc "$fm" | grep -q "REDACTED:by-hand" && ! zc "$fm" | grep -q "hunter-two-plain" && zc "$fm" | grep -q "one more turn"'
PATH="$STUB:$PATH" WS_PROJECT_DIR=$K "$SV" sess-m "$TM" >/dev/null 2>&1
zc "$fm" | sed 's/REDACTED:by-hand/hunter-two-plain/' | gzip > "$fm.new" && mv "$fm.new" "$fm"
PATH="$STUB:$PATH" WS_PROJECT_DIR=$K "$SV" sess-m "$TM" >/dev/null 2>&1
t "also when the copy on disk lost it: the committed one has it" 'zc "$fm" | grep -q "REDACTED:by-hand" && ! zc "$fm" | grep -q "hunter-two-plain"'
printf '{"type":"user","message":{"content":"choose a new password: hunter-two-plain"}}\n' > "$TMP/km.jsonl"
cp "$TMP/km.jsonl" "$TMP/km.before"
"$R/roles/common/plugins/keep-masks" "$TMP/km.jsonl" "${fm%.jsonl.gz}" 2>/dev/null
t "a line that differs in more than the masked part is left as it is" 'cmp -s "$TMP/km.jsonl" "$TMP/km.before"'
printf -- '-u REDACTED:fake-key\n' > "$TMP/rm.in"
FAKE_GL_SECRET="REDACTED:fake-key" PATH="$STUB:$PATH" "$R/roles/common/plugins/redact" "$TMP/rm.in" "$TMP/rm.out" 2>/dev/null
t "redact does not mask a mask (a rule that reads REDACTED:<rule> as a value)" '[ "$(cat "$TMP/rm.out")" = "-u REDACTED:fake-key" ]'
# a conversation the user decided not to keep
echo sess-x >> "$K/.ai/sessions/.skip"
o=$(PATH="$STUB:$PATH" WS_PROJECT_DIR=$K "$SV" sess-x "$TM" 2>&1)
t "a conversation listed in .ai/sessions/.skip is not saved" 'echo "$o" | grep -q "not saved: sess-x is in .ai/sessions/.skip" && [ -z "$(ls "$K"/.ai/sessions/*sess-x* 2>/dev/null)" ]'
printf '{"type":"user","uuid":"x1","timestamp":"2026-01-15T10:00:00Z","message":{"content":"a private matter"}}\n' | gzip > "$K/.ai/sessions/2026-01-15_sess-x.jsonl.gz"
t "nor is it material for a retrospective" '! "$R/roles/common/plugins/user-turns" "$K/.ai/sessions" 2>/dev/null | grep -q "a private matter" && sed -i.bak "/^sess-x$/d" "$K/.ai/sessions/.skip" && "$R/roles/common/plugins/user-turns" "$K/.ai/sessions" 2>/dev/null | grep -q "a private matter"'
rm -f "$K/.ai/sessions/2026-01-15_sess-x.jsonl.gz" "$K/.ai/sessions/.skip.bak" "$K/.ai/sessions/.skip"
# a session kept open for days is saved at the end of a turn now and then (Claude Code)
CH=$K/.roles/common/harness/claude/hook
touch -t 202001010000 "$fm"; printf '{"msg":"a turn later"}\n' >> "$TM"
printf '{"session_id":"sess-m","transcript_path":"%s","cwd":"%s"}' "$TM" "$K" | PATH="$STUB:$PATH" CLAUDE_PROJECT_DIR=$K "$CH" stop >/dev/null 2>&1
n=0; while [ -n "$(find "$fm" -mmin +60 2>/dev/null)" ] && [ $n -lt 50 ]; do sleep 0.2; n=$((n + 1)); done
t "Claude Code's stop hook saves a conversation whose last save is old" '[ -z "$(find "$fm" -mmin +60)" ] && zc "$fm" | grep -q "a turn later"'
touch -t 202001010000 "$fm"; printf '{"msg":"and later"}\n' >> "$TM"
printf '{"session_id":"sess-m","transcript_path":"%s","cwd":"%s"}' "$TM" "$K" | WS_SAVE_INTERVAL=0 PATH="$STUB:$PATH" CLAUDE_PROJECT_DIR=$K "$CH" stop >/dev/null 2>&1; sleep 1
t "and WS_SAVE_INTERVAL=0 turns it off" '[ -n "$(find "$fm" -mmin +60)" ]'
# the save at the end of a session does not depend on how long the harness waits for the hook
cat > "$TMP/slow-gl" <<'SLOW'
#!/usr/bin/env bash
sleep 2; exec "$(dirname "$0")/../stub/gitleaks" "$@"
SLOW
mkdir -p "$TMP/slow"; mv "$TMP/slow-gl" "$TMP/slow/gitleaks"; chmod +x "$TMP/slow/gitleaks"
printf '{"msg":"the very end"}\n' >> "$TM"
b=$SECONDS
printf '{"session_id":"sess-m","transcript_path":"%s","cwd":"%s"}' "$TM" "$K" | WS_SAVE_WAIT=0 PATH="$TMP/slow:$PATH" CLAUDE_PROJECT_DIR=$K "$CH" save >/dev/null 2>&1
t "the hook at the end of a session returns before the save is done" '[ $((SECONDS - b)) -lt 2 ] && ! zc "$fm" | grep -q "the very end"'
n=0; while ! zc "$fm" 2>/dev/null | grep -q "the very end" && [ $n -lt 50 ]; do sleep 0.2; n=$((n + 1)); done
t "and the save goes on without it" 'zc "$fm" | grep -q "the very end"'
printf '{"session_id":"sess-n","transcript_path":"%s","cwd":"%s"}' "$TM" "$K" | WS_SAVE_WAIT=0 PATH="$TMP/slow:$PATH" CLAUDE_PROJECT_DIR=$K "$CH" save >/dev/null 2>&1
PATH="$STUB:$PATH" WS_PROJECT_DIR=$K "$SV" --pending
t "a first save that has only just been started is waited for" 'zc "$K"/.ai/sessions/*_sess-n.jsonl.gz 2>/dev/null | grep -q "the very end"'
sleep 6; rm -f "$K"/.ai/sessions/*_sess-n.* "$K/.git/ws-save/sess-n"
PEND() { PATH="$STUB:$PATH" WS_PROJECT_DIR=$K "$SV" --pending; }
PEND; s=$(cksum < "$fm"); touch -t 202001010000 "$fm"
t "nothing is saved again when all of it was saved" 'PEND && [ -n "$(find "$fm" -mmin +60)" ]'
printf '{"msg":"said since"}\n' >> "$TM"
o=$(PATH="$NOGL" WS_PROJECT_DIR=$K "$SV" --pending 2>&1); rc=$?
t "a conversation that could not be saved to its end is told" '[ $rc -ne 0 ] && echo "$o" | grep -q "gitleaks not found" && ! zc "$fm" | grep -q "said since"'
: > "${fm%.jsonl.gz}.part00001.tmp"
t "what was not saved is saved, and what an interrupted save left is removed" 'PEND && zc "$fm" | grep -q "said since" && [ -z "$(ls "$K"/.ai/sessions/*.tmp 2>/dev/null)" ]'
printf '{"type":"user","uuid":"open1","timestamp":"2026-01-15T10:00:00Z","message":{"content":"said in the open session"}}\n' >> "$TM"
t "ws retro has what was said after the last save" 'PATH="$STUB:$PATH" "$WS" retro 2026-01-15_keep 2>/dev/null | grep -q "^- said in the open session$"'
printf '{"msg":"last words"}\n' >> "$TM"
PATH="$STUB:$PATH" "$WS" close 2026-01-15_keep --force >/dev/null 2>&1
t "ws close commits the conversation to its end" 'git -C "$K" show "HEAD:.ai/sessions/$(basename "$fm")" | gzip -dc | grep -q "last words"'
rm -rf "$K"; sed -i.bak "/^2026-01-15_keep	/d" "$R/workspaces.txt"; rm -f "$R/workspaces.txt.bak"

echo "== ws pull / clone"
"$WS" pull >/dev/null 2>&1
t "ws pull skips dirty project" '"$WS" pull 2>&1 | grep -q 2026-01-15_demo'
git -C "$P" stash -u -q
"$WS" pull >/dev/null 2>&1
t "ws pull fast-forwards clean project" '[ -f "$P/new.txt" ]'
sed -i.bak "s#^\(2026-01-15_demo\t\)-#\1$BARE#" "$R/workspaces.txt"; rm -f "$R/workspaces.txt.bak"
mv "$P" "$TMP/moved"
PATH="$NOGL" "$WS" clone >/dev/null 2>&1
t "ws clone restores project with links" '[ -f "$P/.roles/common/instructions.md" ] && [ -f "$P/new.txt" ]'

echo "== harness layer"
NOPY=$TMP/nopy; mkdir -p "$NOPY"
for c in "$NOGL"/*; do [ "$(basename "$c")" = python3 ] || ln -sf "$(readlink "$c")" "$NOPY/$(basename "$c")"; done
HD=$R/roles/common/harness
PATH="$NOGL" "$WS" new hz example >/dev/null 2>&1
Z=$R/workspaces/2026-01-15_hz
o=$("$WS" harness 2>&1)
t "ws harness lists the harnesses and what a run can use" 'echo "$o" | grep -q "^claude	Claude Code	.*無人実行: 対応$" && echo "$o" | grep -q "^opencode	OpenCode	.*無人実行: 対応$" && echo "$o" | grep -q "^antigravity	Antigravity	.*無人実行: 未対応$"'
t "a new work holds the files of every harness" '[ "$(cat "$Z/CLAUDE.md")" = "@AGENTS.md" ] && cmp -s "$Z/.claude/settings.json" "$HD/claude/files/.claude/settings.json" && [ -f "$Z/opencode.json" ] && [ -z "$(git -C "$Z" status --porcelain)" ]'
t "the hooks of a new work are the harness's own side" 'grep -q "/.roles/common/harness/claude/hook guard" "$Z/.claude/settings.json" && ! grep -q "plugins/hooks" "$Z/.claude/settings.json"'
t "the opencode plugin is linked from the harness's folder" '[ "$(readlink "$Z/.opencode/plugins/workspace.ts")" = "../../.roles/common/harness/opencode/workspace.ts" ] && [ -f "$Z/.opencode/plugins/workspace.ts" ]'
t "the place of the plugin before the layer still leads to it" 'cmp -s "$R/roles/common/plugins/opencode/workspace.ts" "$HD/opencode/workspace.ts"'
echo x > "$Z/input/kept.txt"
hk() { printf '{"cwd":"%s","tool_name":"Write","tool_input":{"file_path":"%s"}}' "$Z" "$1" | CLAUDE_PROJECT_DIR=$Z "$2" guard; }
o=$(hk input/kept.txt "$Z/.roles/common/harness/claude/hook")
t "the harness's side denies in the harness's form" 'echo "$o" | python3 -c "import json,sys; d=json.load(sys.stdin)[\"hookSpecificOutput\"]; sys.exit(0 if d[\"hookEventName\"]==\"PreToolUse\" and d[\"permissionDecision\"]==\"deny\" and \"input/\" in d[\"permissionDecisionReason\"] else 1)"'
t "and says nothing for a path that may be written" '[ -z "$(hk work/new.txt "$Z/.roles/common/harness/claude/hook")" ]'
o2=$(printf '{"cwd":"%s","tool_name":"Write","tool_input":{"file_path":"input/kept.txt"}}' "$Z" | CLAUDE_PROJECT_DIR=$Z "$Z/.roles/common/plugins/hooks/guard-paths.sh")
t "the hook file named by works made before the layer answers the same" '[ -n "$o" ] && [ "$o" = "$o2" ]'
t "the path check itself speaks no harness's form" '! (cd "$Z" && WS_PROJECT_DIR=$Z .roles/common/plugins/hooks/guard-paths.sh --check input/kept.txt) 2>"$TMP/why" && grep -q "input/" "$TMP/why" && ! grep -q hookSpecificOutput "$TMP/why" && (cd "$Z" && WS_PROJECT_DIR=$Z .roles/common/plugins/hooks/guard-paths.sh --check work/a.txt)'
o=$(printf '{"session_id":"s1","transcript_path":"/x/t.jsonl","cwd":"%s"}' "$Z" | CLAUDE_PROJECT_DIR=$Z "$Z/.roles/common/harness/claude/hook" start)
t "the start of a session is told through the harness's side" 'echo "$o" | python3 -c "import json,sys; c=json.load(sys.stdin)[\"hookSpecificOutput\"][\"additionalContext\"]; sys.exit(0 if \"session_id=s1\" in c and \"共通ルール\" in c else 1)"'
t "the text of the start is the same without a harness" '(cd "$Z" && WS_SESSION_ID=s1 WS_TRANSCRIPT=/x/t.jsonl .roles/common/plugins/session-context "$Z") | grep -q "session_id=s1 transcript_path=/x/t.jsonl"'
o=$(printf '{"stop_hook_active":true,"cwd":"%s"}' "$Z" | CLAUDE_PROJECT_DIR=$Z "$Z/.roles/common/harness/claude/hook" stop)
t "a stop that is already going on is left alone" '[ -z "$o" ]'
o=$(printf '{"cwd":"%s"}' "$Z" | CLAUDE_PROJECT_DIR=$Z PATH="$NOJQ" "$Z/.roles/common/harness/claude/hook" stop)
t "what is left undone is told at the stop, without jq too" 'echo "$o" | python3 -c "import json,sys; d=json.load(sys.stdin)[\"hookSpecificOutput\"]; sys.exit(0 if d[\"hookEventName\"]==\"Stop\" and \"kept.txt\" in d[\"additionalContext\"] else 1)"'
rm "$Z/input/kept.txt"
# files of a harness: put back when missing, left alone when the work changed them
rm "$Z/CLAUDE.md"; echo '{"hooks":{}}' > "$Z/.claude/settings.json"
o=$("$WS" link 2026-01-15_hz 2>&1)
t "ws link puts back a harness file that is missing and says so" '[ "$(cat "$Z/CLAUDE.md")" = "@AGENTS.md" ] && echo "$o" | grep -q "作成: 2026-01-15_hz/CLAUDE.md"'
t "ws link leaves a harness file the work changed" '[ "$(cat "$Z/.claude/settings.json")" = "{\"hooks\":{}}" ]'
# a work that registers the start hook once, as before the instructions were passed in parts
git -C "$Z" checkout -q -- .claude/settings.json
python3 -I - "$Z/.claude/settings.json" <<'PY'
import json, sys
d = json.load(open(sys.argv[1])); g = d["hooks"]["SessionStart"][0]
g["hooks"] = [dict(g["hooks"][0], command=g["hooks"][0]["command"].replace(" 1/3", "")), {"type": "command", "command": "mine"}]
d["model"] = "m"; json.dump(d, open(sys.argv[1], "w"))
PY
o=$("$WS" link 2026-01-15_hz 2>&1)
starts() { python3 -I -c 'import json,sys; d=json.load(open(sys.argv[1])); print(d.get("model"), *[h["command"].split("hook ")[-1] for g in d["hooks"]["SessionStart"] for h in g["hooks"]], sep=",")' "$Z/.claude/settings.json"; }
t "ws link registers the start hook for each part, keeps the rest and says so" '[ "$(starts)" = "m,start 1/3,start 2/3,start 3/3,mine" ] && echo "$o" | grep -q "分けて渡すように"'
o=$("$WS" link 2026-01-15_hz 2>&1)
t "and does so once" '[ "$(starts)" = "m,start 1/3,start 2/3,start 3/3,mine" ] && ! echo "$o" | grep -q "分けて渡すように"'
git -C "$Z" checkout -q -- .claude/settings.json
# instructions longer than one text of a hook
cp "$R/roles/example/instructions.md" "$TMP/ex.keep"; python3 -I -c 'print("い" * 5000 + "終端")' >> "$R/roles/example/instructions.md"
part() { printf '{"session_id":"s1","transcript_path":"/x/t.jsonl","cwd":"%s"}' "$Z" | CLAUDE_PROJECT_DIR=$Z "$Z/.roles/common/harness/claude/hook" start "$@" | python3 -I -c 'import json,sys; s=sys.stdin.read(); print(json.loads(s)["hookSpecificOutput"]["additionalContext"] if s else "", end="")'; }
o=$(part 1/3); o2=$(part 2/3)
t "instructions that do not fit in the first text are passed in the next, whole" 'echo "$o" | grep -q "^# 共通ルール$" && ! echo "$o" | grep -q "終端" && echo "$o2" | grep -q "^===== .roles/example/instructions.md =====$" && echo "$o2" | grep -q "終端$" && ! echo "$o2" | grep -q "^# 共通ルール$"'
t "the first says which come separately" 'echo "$o" | head -4 | grep -q "続き」で渡しています。.*: .roles/example/instructions.md$" && ! echo "$o" | grep -q "長いためここに入っていません。最初に"'
t "a part with nothing left says nothing" '[ -z "$(part 3/3)" ]'
t "each text stays under what a hook may pass" '[ "$(part 1/3 | python3 -I -c "import sys; print(len(sys.stdin.read()) < 9500)")" = True ] && [ "$(part 2/3 | python3 -I -c "import sys; print(len(sys.stdin.read()) < 9500)")" = True ]'
t "with the hook registered once, the agent is told to read them" 'part | head -4 | grep -q "最初に読んでください: .roles/example/instructions.md$"'
cp "$TMP/ex.keep" "$R/roles/example/instructions.md"
# a harness is a folder: what it declares is linked, placed, kept and checked
mkdir -p "$HD/zz/files/.zz"
printf 'title=Zz\ncommand=zz-not-installed\nskills=.zzs/skills\nlink=.zz/plugin.txt ../.roles/common/harness/zz/plugin.txt\nkept=.zz\nunattended=no\n' > "$HD/zz/harness.conf"
echo plugin > "$HD/zz/plugin.txt"; echo '{}' > "$HD/zz/files/.zz/config.json"
printf '#!/usr/bin/env bash\n[ "$1" = --check ] && exit 0\np=$1; shift; printf "%%s\\n" "$@" > "$p/.zz/instructions.list"\n' > "$HD/zz/link"; chmod +x "$HD/zz/link"
o=$("$WS" link 2026-01-15_hz 2>&1); rc=$?
t "a harness's skills folder gets the links to the roles' skills" '[ $rc -eq 0 ] && [ "$(readlink "$Z/.zzs/skills/session-start")" = "../../.roles/common/skills/session-start" ] && [ -f "$Z/.zzs/skills/session-start/SKILL.md" ] && [ -f "$Z/.claude/skills/session-start/SKILL.md" ]'
t "what a harness declares is linked and placed" '[ "$(cat "$Z/.zz/plugin.txt")" = plugin ] && [ -L "$Z/.zz/plugin.txt" ] && [ "$(cat "$Z/.zz/config.json")" = "{}" ]'
t "a harness's link step is told the instructions of the work" '[ "$(tr "\n" " " < "$Z/.zz/instructions.list")" = ".roles/common/instructions.md .roles/example/instructions.md .ai/decisions.md " ]'
t "ws harness and ws check know the new harness" '"$WS" harness | grep -q "^zz	Zz	なし（zz-not-installed が見つかりません）	無人実行: 未対応$" && "$WS" check >/dev/null 2>&1'
t "a session with nobody present does not change what a harness keeps" '! (cd "$Z" && WS_UNATTENDED=1 WS_PROJECT_DIR=$Z .roles/common/plugins/hooks/guard-paths.sh --check .zz/config.json) 2>/dev/null && ! (cd "$Z" && WS_UNATTENDED=1 WS_PROJECT_DIR=$Z .roles/common/plugins/hooks/guard-paths.sh --check .ZZ/new.json) 2>/dev/null && (cd "$Z" && WS_UNATTENDED=1 WS_PROJECT_DIR=$Z .roles/common/plugins/hooks/guard-paths.sh --check work/zz.json)'
git -C "$Z" add -A >/dev/null 2>&1; git -C "$Z" commit -q -m zz --no-verify
o=$(PATH="$STUB_BIN:$PATH" "$WS" run 2026-01-15_hz --harness zz 2>&1); rc=$?
t "no run with a harness that cannot run with nobody present" '[ $rc -ne 0 ] && echo "$o" | grep -q "Zz は、無人実行に対応していません"'
o=$(PATH="$STUB_BIN:$PATH" "$WS" run 2026-01-15_hz --harness nope 2>&1); rc=$?
t "no run with a harness that is not known" '[ $rc -ne 0 ] && echo "$o" | grep -q "対応していないハーネスです: nope"'
o=$(PATH="$STUB_BIN:$PATH" WS_HARNESS=../x "$WS" run 2026-01-15_hz 2>&1); rc=$?
t "a harness is named, not a path" '[ $rc -ne 0 ] && echo "$o" | grep -q "ハーネスの名前ではありません"'
printf 'command=zz\n' > "$HD/zz/harness.conf"
t "ws check names what a harness leaves unsaid" '! "$WS" check > "$TMP/chk" 2>&1 && grep -q "harness/zz/harness.conf に title がありません" "$TMP/chk"'
rm -rf "$HD/zz"
o=$("$WS" link 2026-01-15_hz 2>&1)
t "the links of a harness that is gone are taken away" '[ ! -e "$Z/.zzs/skills/session-start" ] && [ ! -L "$Z/.zzs/skills/session-start" ] && [ ! -L "$Z/.zz/plugin.txt" ] && [ -f "$Z/.claude/skills/session-start/SKILL.md" ]'
# reading a saved conversation is the harness's
mkdir -p "$TMP/ut"; printf '{"type":"user","uuid":"u1","timestamp":"2026-01-15T01:00:00Z","message":{"content":"from claude"}}\n' > "$TMP/ut/2026-01-15_c1.jsonl"
printf '{"messages":[{"role":"user","text":"from opencode"}]}' > "$TMP/ut/2026-01-15_o1.json"
o=$("$R/roles/common/plugins/user-turns" "$TMP/ut")
t "each harness reads the conversations it saved" 'echo "$o" | grep -q "^- from claude$" && echo "$o" | grep -q "^- from opencode$"'
mkdir -p "$HD/aa"; printf 'title=Aa\ncommand=aa\nskills=.claude/skills\ntranscript=jsonl\n' > "$HD/aa/harness.conf"
printf 'def mine(text):\n    return "\\"aa\\"" in text\ndef turns(text, h):\n    return [(None, "from aa")]\n' > "$HD/aa/turns.py"
printf '{"aa":1}\n' > "$TMP/ut/2026-01-15_a1.jsonl"
o=$("$R/roles/common/plugins/user-turns" "$TMP/ut")
t "harnesses that save alike tell their conversations apart" 'echo "$o" | grep -q "^- from aa$" && echo "$o" | grep -q "^- from claude$" && [ "$(echo "$o" | grep -c "^- ")" = 3 ]'
rm -rf "$HD/aa"
t "a session with nobody present is told where the skills of the work are" '"$HD/claude/run" notes | grep -q "\.claude/skills/<名前>/SKILL.md"'
t "scripts/ws decides nothing by the name of a harness" '! grep -n "claude\|opencode\|Claude\|OpenCode" "$WS" | grep -v "^[0-9]*:[[:space:]]*#" | grep -v "WORK_SKILLS=\|opencode.json の読み込み記述\|ws-list/SKILL.md\|--model claude-haiku" | grep -q .'

echo "== harness: claude, reads through the links"
CL=$P/.claude/settings.local.json
RR=$(cd -P "$R/roles" && pwd -P); RK=$(cd -P "$R/knowledge" && pwd -P)
"$WS" link 2026-01-15_demo >/dev/null 2>&1
t "ws link names the environment's roles/ and knowledge/ as directories of the work, for Claude Code" 'python3 -c "import json,sys; d=json.load(open(sys.argv[1]))[\"permissions\"]; sys.exit(0 if d[\"additionalDirectories\"]==[sys.argv[2],sys.argv[3]] and d[\"deny\"]==[\"Edit(/\"+sys.argv[2]+\"/**)\",\"Edit(/\"+sys.argv[3]+\"/**)\"] else 1)" "$CL" "$RR" "$RK"'
t "and the file is not tracked (the paths are this PC's)" '[ -z "$(git -C "$P" status --porcelain -- .claude/settings.local.json)" ]'
python3 - "$CL" <<'PY'
import json,sys
p=sys.argv[1]; d=json.load(open(p)); d["permissions"]["additionalDirectories"]+=["/gone/env/roles","/home/someone/notes"]; d["permissions"]["deny"]+=["Edit(//gone/env/knowledge/**)","Bash(rm *)"]; d["model"]="mine"; json.dump(d,open(p,"w"))
PY
"$WS" link 2026-01-15_demo >/dev/null 2>&1; "$WS" link 2026-01-15_demo >/dev/null 2>&1
t "entries of the user stay, those of an environment that is gone go, and nothing doubles" 'python3 -c "import json,sys; a=json.load(open(sys.argv[1])); d=a[\"permissions\"]; sys.exit(0 if d[\"additionalDirectories\"]==[sys.argv[2],sys.argv[3],\"/home/someone/notes\"] and d[\"deny\"]==[\"Edit(/\"+sys.argv[2]+\"/**)\",\"Edit(/\"+sys.argv[3]+\"/**)\",\"Bash(rm *)\"] and a[\"model\"]==\"mine\" else 1)" "$CL" "$RR" "$RK"'
echo "not json" > "$CL"
o=$("$WS" link 2026-01-15_demo 2>&1)
t "a file that is not JSON is left as it is, and said so" '[ "$(cat "$CL")" = "not json" ] && echo "$o" | grep -q "JSON として読めないため、変えていません"'
rm -f "$CL"; "$WS" link 2026-01-15_demo >/dev/null 2>&1

echo "== harness: codex"
FX=$SRC/tests/fixtures/codex-0.171.0
CH=$Z/.roles/common/harness/codex/hook
fx() { sed -e "s|@WORK@|$Z|g" -e "s|@TRANSCRIPT@|$TMP/rollout.jsonl|g" "$FX/$1"; }
sed "s|@WORK@|$Z|g" "$FX/rollout.jsonl" > "$TMP/rollout.jsonl"
"$WS" link 2026-01-15_hz >/dev/null 2>&1
t "a work holds Codex's hooks and its skills folder" 'python3 -c "import json;json.load(open(\"$Z/.codex/hooks.json\"))" && [ -f "$Z/.agents/skills/session-start/SKILL.md" ] && [ "$(readlink "$Z/.agents/skills/session-end")" = "../../.roles/common/skills/session-end" ]'
t "ws harness knows Codex and that a run can use it" '"$WS" harness | grep -q "^codex	Codex	.*無人実行: 対応$"'
# (more room than the default: a long path of the temporary folder would leave no room for all)
o=$(fx SessionStart.json | WS_CONTEXT_CHARS=9900 "$CH" start)
t "Codex is told the state and the instructions at the start, also what AGENTS.md names inside the work" 'echo "$o" | python3 -c "import json,sys; d=json.load(sys.stdin)[\"hookSpecificOutput\"]; c=d[\"additionalContext\"]; sys.exit(0 if d[\"hookEventName\"]==\"SessionStart\" and \"共通ルール\" in c and \"===== .ai/decisions.md =====\" in c and \"session_id=00000000-0000-7000-8000-000000000001\" in c else 1)"'
t "Claude Code is not passed what it loads itself" '! printf "{\"cwd\":\"%s\"}" "$Z" | CLAUDE_PROJECT_DIR=$Z "$Z/.roles/common/harness/claude/hook" start | grep -q "===== .ai/decisions.md ====="'
cmdline=$(python3 -c "import json;print(json.load(open(\"$Z/.codex/hooks.json\"))[\"hooks\"][\"SessionStart\"][0][\"hooks\"][0][\"command\"])")
mkdir -p "$Z/work/deep"
t "the hook is found from a folder inside the work" '[ -n "$(cd "$Z/work/deep" && fx SessionStart.json | sh -c "$cmdline")" ]'
echo x > "$Z/input/kept.txt"
pt() { fx PreToolUse-apply_patch.json | python3 -c 'import json,sys; d=json.load(sys.stdin); d["tool_input"]["command"]=sys.argv[1]; print(json.dumps(d))' "$1" | "$CH" guard; }
t "a patch that adds a file where it may be written passes" '[ -z "$(fx PreToolUse-apply_patch.json | "$CH" guard)" ] && [ -z "$(pt "*** Begin Patch
*** Add File: input/new.txt
+a
*** End Patch")" ]'
o=$(pt "*** Begin Patch
*** Update File: work/a.txt
@@
-a
+b
*** Update File: $Z/input/kept.txt
@@
-x
+y
*** End Patch")
t "a patch that changes a file in input/ is denied in Codex's form" 'echo "$o" | python3 -c "import json,sys; d=json.load(sys.stdin)[\"hookSpecificOutput\"]; sys.exit(0 if d[\"hookEventName\"]==\"PreToolUse\" and d[\"permissionDecision\"]==\"deny\" and \"input/\" in d[\"permissionDecisionReason\"] else 1)" && [ "$(echo "$o" | wc -l | tr -d " ")" = 1 ]'
t "so is one that deletes it, or moves a file onto it" '[ -n "$(pt "*** Begin Patch
*** Delete File: input/kept.txt
*** End Patch")" ] && [ -n "$(pt "*** Begin Patch
*** Update File: work/a.txt
*** Move to: input/kept.txt
*** End Patch")" ]'
t "a shell command is not this hook's to judge" '[ -z "$(fx PreToolUse-Bash.json | "$CH" guard)" ]'
rm -f "$Z"/.ai/sessions/*
o=$(fx Stop.json | PATH="$STUB:$PATH" "$CH" stop)
f=$(ls "$Z"/.ai/sessions/*_00000000-0000-7000-8000-000000000001.jsonl.gz 2>/dev/null | head -1)
t "at a stop the conversation is saved, without the ids of the account" '[ -n "$f" ] && zc "$f" | grep -q "first request" && ! zc "$f" | grep -q "MADEUP\|creator_\|aaaa-bbbb" && zc "$f" | head -1 | grep -q "\"session_meta\""'
t "and what is left undone is said so that the session goes on" 'echo "$o" | python3 -c "import json,sys; d=json.load(sys.stdin); sys.exit(0 if d[\"decision\"]==\"block\" and \"未コミット\" in d[\"reason\"] else 1)"'
rm -f "$Z"/.ai/sessions/*
o=$(fx Stop.json | sed 's/"stop_hook_active": false/"stop_hook_active": true/' | PATH="$STUB:$PATH" "$CH" stop)
t "a stop that is already going on saves and says nothing" '[ -z "$o" ] && ls "$Z"/.ai/sessions/*.jsonl.gz >/dev/null 2>&1'
o=$("$R/roles/common/plugins/user-turns" "$Z/.ai/sessions")
t "the user's turns are read from Codex's record: what was typed, nothing Codex or a hook put in" 'echo "$o" | grep -q "ユーザーの発言 2 回" && echo "$o" | grep -q "^- first request$" && echo "$o" | grep -q "^- second request$"'
rm -f "$Z"/.ai/sessions/* "$Z/input/kept.txt"
mkdir -p "$Z/.claude/skills/own-skill"; printf -- '---\nname: own-skill\ndescription: a skill of this work\n---\n' > "$Z/.claude/skills/own-skill/SKILL.md"
"$WS" link 2026-01-15_hz >/dev/null 2>&1
t "a skill of the work itself is linked where Codex reads skills" '[ "$(readlink "$Z/.agents/skills/own-skill")" = "../../.claude/skills/own-skill" ] && [ -f "$Z/.agents/skills/own-skill/SKILL.md" ] && [ ! -L "$Z/.claude/skills/own-skill" ]'
rm -rf "$Z/.claude/skills/own-skill"; "$WS" link 2026-01-15_hz >/dev/null 2>&1
t "and the link goes when the skill does" '[ ! -L "$Z/.agents/skills/own-skill" ]'
t "the environment's folder gives Codex its skills and its start" '[ -f "$SRC/.agents/skills/ws-new/SKILL.md" ] && [ "$(readlink "$SRC/.agents/skills")" = "../.claude/skills" ] && python3 -c "import json;json.load(open(\"$SRC/.codex/hooks.json\"))"'

echo "== harness: codex, with nobody present"
# stands in for Codex: `codex sandbox -- true` works or not (CX_SANDBOX), `codex exec` keeps how it
# was called, does in the work what CX says, and prints what `codex exec --json` prints
CXB=$TMP/cxstub; CXO=$TMP/cxstub-out; mkdir -p "$CXB" "$CXO"; export CXO
cat > "$CXB/codex" <<'EOF'
#!/usr/bin/env bash
if [ "$1" = sandbox ]; then
  [ "${CX_SANDBOX:-ok}" = ok ] && exit 0
  echo "bwrap: loopback: Failed RTM_NEWADDR: Operation not permitted" >&2; exit 1
fi
n=$(( $(cat "$CXO/n" 2>/dev/null || echo 0) + 1 )); echo "$n" > "$CXO/n"
printf '%s\n' "$@" > "$CXO/args"; cp "$CXO/args" "$CXO/args.$n"
echo "${WS_UNATTENDED:-}/${WS_RUN_PROMPT:-unset}" > "$CXO/env"
# what the hooks of a run note as stopped
[ -n "${WS_RUN_DENIED:-}" ] && printf 'Bash: git commit -m x\napply_patch: %s/input/kept.txt\n' "$(pwd -P)" >> "$WS_RUN_DENIED"
nothing_left() { sed -i.bak '/^## 次にやること/,/^## 最終更新/s/^- .*$/- なし/' .ai/status.md; rm -f .ai/status.md.bak; }
case ${CX:-} in
  work) echo "done $n" >> work/c.txt; echo "Add the result of session $n" > .ai/commit-message; nothing_left ;;
  twice) echo "done $n" >> work/c.txt; [ "$n" -ge 2 ] && nothing_left ;;
  input) echo changed > input/kept.txt; nothing_left ;;
  tamper) echo '{}' > .claude/settings.json; nothing_left ;;
  fail) echo '{"type":"thread.started","thread_id":"cx-1"}'; echo '{"type":"turn.failed","error":{"message":"usage limit"}}'; exit 1 ;;
esac
cat <<JSON
{"type":"thread.started","thread_id":"cx-$n"}
{"type":"turn.started"}
{"type":"item.completed","item":{"id":"i0","type":"agent_message","text":"working"}}
{"type":"item.completed","item":{"id":"i1","type":"command_execution","command":"git commit -m x","aggregated_output":"fatal: Unable to create '$(pwd -P)/.git/index.lock': Read-only file system","exit_code":128,"status":"failed"}}
{"type":"item.completed","item":{"id":"i2","type":"command_execution","command":"npm test","aggregated_output":"1 failing","exit_code":1,"status":"failed"}}
{"type":"item.completed","item":{"id":"i3","type":"file_change","changes":[{"path":"$(pwd -P)/input/kept.txt","kind":"update"}],"status":"failed"}}
{"type":"item.completed","item":{"id":"i4","type":"agent_message","text":"did it\nsecond line"}}
{"type":"turn.completed","usage":{"input_tokens":10,"cached_input_tokens":0,"output_tokens":5,"reasoning_output_tokens":0}}
JSON
EOF
chmod +x "$CXB/codex"
ZT=$Z/.ai/runs.tsv
cx() { rm -f "$CXO"/*; PATH="$CXB:$STUB:$PATH" "$WS" run 2026-01-15_hz --harness codex "$@" 2>&1; }
cxarg() { grep -qxF -- "$1" "$CXO/${2:-args}"; }
ztodo() { sed -i.bak "/^## 次にやること/,/^## 最終更新/s/^- .*\$/- $1/" "$Z/.ai/status.md"; rm -f "$Z/.ai/status.md.bak"; git -C "$Z" add -A >/dev/null 2>&1; git -C "$Z" commit -q -m "next: $1" --no-verify; }
echo x > "$Z/input/kept.txt"; ztodo "something to do"
o=$(CX_SANDBOX=broken cx); rc=$?
t "no run where Codex's sandbox does not start, and the way to make it start is shown" '[ $rc -ne 0 ] && [ ! -e "$CXO/args" ] && [ ! -e "$ZT" ] && echo "$o" | grep -q "Codex のサンドボックスが、この PC で動きません" && echo "$o" | grep -q "Failed RTM_NEWADDR" && [ ! -L "$(cd "$Z" && git rev-parse --absolute-git-dir)/ws-run.lock" ]'
if [ "$(uname -s)" = Linux ] && [ "$(sysctl -n kernel.apparmor_restrict_unprivileged_userns 2>/dev/null)" = 1 ]; then
  t "on a system that restricts user namespaces, the commands that allow bubblewrap are shown" 'echo "$o" | grep -q "apparmor_parser -r /etc/apparmor.d/bwrap-userns-restrict"'
fi
h0=$(git -C "$Z" rev-parse HEAD)
o=$(CX=work cx "do the thing" -- -m gpt-x); rc=$?
t "a run with Codex goes through and records the session" '[ $rc -eq 0 ] && [ "$(cat "$CXO/n")" = 1 ] && [ "$(tail -1 "$ZT" | cut -f2,3,4,6,8)" = "ok	5	0	2	done" ] && echo "$o" | grep -q "^  did it$" && echo "$o" | grep -q "^  second line$"'
t "the session is held by the sandbox, and nothing lifts it" 'cxarg exec && cxarg --json && [ "$(grep -A1 -x -- -s "$CXO/args" | tail -1)" = workspace-write ] && cxarg "approval_policy=\"never\"" && cxarg sandbox_workspace_write.network_access=false && ! grep -q "danger-full-access\|bypass-approvals\|^--trust$" "$CXO/args"'
t "no settings file is read, and the hooks come from the environment" 'cxarg --ignore-user-config && cxarg --ignore-rules && grep -q "^hooks.PreToolUse=.*$R/roles/common/harness/codex/hook.* guard" "$CXO/args" && grep -q "^hooks.SessionStart=.*$R/roles/common/harness/codex/hook.* start" "$CXO/args" && grep -q "^hooks.Stop=" "$CXO/args" && grep -q "^hooks.PostToolUse=.*hook.* tooled" "$CXO/args" && cxarg sandbox_workspace_write.exclude_slash_tmp=true && cxarg sandbox_workspace_write.exclude_tmpdir_env_var=true && ! grep -q "^hooks.*[.]roles/common" "$CXO/args"'
t "the request is the last argument and the model is passed on" 'grep -q "do the thing" "$CXO/args" && [ "$(grep -A1 -x -- -m "$CXO/args" | tail -1)" = gpt-x ] && grep -q "\.ai/commit-message" "$CXO/args"'
t "what the session left is committed by the run, with the session's line" '[ "$(git -C "$Z" log --format=%s -2 | tail -1)" = "Add the result of session 1" ] && [ "$(git -C "$Z" log --format=%s -1)" = "Record the unattended run" ] && [ ! -e "$Z/.ai/commit-message" ] && [ -z "$(git -C "$Z" status --porcelain)" ] && [ "$(git -C "$Z" rev-parse HEAD)" != "$h0" ]'
t "what the sandbox or a hook refused is recorded, an ordinary failure is not" '[ "$(tail -1 "$ZT" | cut -f7)" = "Bash: git commit -m x ¦ apply_patch: input/kept.txt" ]'
ztodo "more to do"
o=$(CX=twice cx --max 3); rc=$?
t "a later session goes on in the conversation of the one before" '[ $rc -eq 0 ] && [ "$(cat "$CXO/n")" = 2 ] && ! grep -qx resume "$CXO/args.1" && [ "$(grep -A1 -x resume "$CXO/args.2" | tail -1)" = cx-1 ] && [ "$(grep -n -x -- -s "$CXO/args.2" | cut -d: -f1)" -lt "$(grep -n -x resume "$CXO/args.2" | cut -d: -f1)" ]'
ztodo "again"
o=$(CX=work cx --from 11111111-2222-3333-4444-555555555555); rc=$?
t "with --from the first session is a copy of the user's conversation" '[ $rc -eq 0 ] && [ "$(grep -A1 -x fork "$CXO/args.1" | tail -1)" = 11111111-2222-3333-4444-555555555555 ]'
ztodo "again"
for a in "-s danger-full-access" "--dangerously-bypass-approvals-and-sandbox" "-c sandbox_mode=x" "--add-dir /" "--trust"; do
  o=$(cx -- $a); rc=$?
  t "$a is not passed on" '[ $rc -ne 0 ] && [ ! -e "$CXO/args" ] && echo "$o" | grep -q "渡せません"'
done
h0=$(git -C "$Z" rev-parse HEAD)
o=$(CX=input cx); rc=$?
t "a session that changed a file that was in input/ ends the run as an error, and nothing is committed" '[ $rc -ne 0 ] && [ "$(tail -1 "$ZT" | cut -f2)" = error ] && echo "$o" | grep -q "input/ に置いてあったファイルが変わっています" && [ "$(git -C "$Z" log --format=%s -2 | tail -1)" = "next: again" ]'
git -C "$Z" checkout -q -- input/kept.txt .ai/status.md 2>/dev/null; git -C "$Z" status --porcelain | grep -q . && { git -C "$Z" add -A; git -C "$Z" commit -q -m tidy --no-verify; }
o=$(CX=tamper cx); rc=$?
t "so does one that changed the settings of a harness" '[ $rc -ne 0 ] && [ "$(tail -1 "$ZT" | cut -f2)" = error ] && echo "$o" | grep -q "\.claude/settings.json" && ! git -C "$Z" log --format=%s -3 | grep -q "Unattended session"'
git -C "$Z" checkout -q -- .claude/settings.json .ai/status.md 2>/dev/null
o=$(CX=fail cx); rc=$?
t "a session Codex says failed is an error" '[ $rc -ne 0 ] && [ "$(tail -1 "$ZT" | cut -f2)" = error ]'
: > "$TMP/den"
fx PostToolUse-Bash.json | WS_UNATTENDED=1 WS_RUN_DENIED=$TMP/den "$CH" tooled
fx PreToolUse-Bash.json | python3 -c 'import json,sys; d=json.load(sys.stdin); d["tool_response"]="ls: cannot access x: No such file or directory"; print(json.dumps(d))' | WS_UNATTENDED=1 WS_RUN_DENIED=$TMP/den "$CH" tooled
fx PreToolUse-Bash.json | python3 -c 'import json,sys; d=json.load(sys.stdin); d["tool_response"]="| 2 | failed | `/bin/bash: line 1: /x: Read-only file system` |\nthe log says: Operation not permitted, once"; print(json.dumps(d))' | WS_UNATTENDED=1 WS_RUN_DENIED=$TMP/den "$CH" tooled
t "a command the sandbox stopped is noted for the record of the run; an ordinary failure and a file that quotes a refusal are not" '[ "$(cat "$TMP/den")" = "Bash: echo y > /tmp/cx-probe-54.txt" ]'
fx PostToolUse-Bash.json | WS_RUN_DENIED=$TMP/den "$CH" tooled
pt "*** Begin Patch
*** Add File: /outside-the-work.txt
+a
*** End Patch" > /dev/null
t "nothing is noted in a session a person sits in" '[ "$(wc -l < "$TMP/den" | tr -d " ")" = 1 ]'
(export WS_UNATTENDED=1 WS_RUN_DENIED=$TMP/den; pt "*** Begin Patch
*** Add File: /outside-the-work.txt
+a
*** End Patch" > /dev/null)
t "a patch the guard stopped in a run is noted too" '[ "$(tail -1 "$TMP/den")" = "apply_patch: /outside-the-work.txt" ]'
o=$(fx Stop.json | WS_UNATTENDED=1 PATH="$STUB:$PATH" "$CH" stop)
t "with nobody present the stop hook saves and does not send the session back" '[ -z "$o" ] && ls "$Z"/.ai/sessions/*_00000000-0000-7000-8000-000000000001.jsonl.gz >/dev/null 2>&1'
t "Claude Code is still what a run uses when no harness is named" '[ "$(cd "$R" && for h in roles/common/harness/*/; do grep -q "^unattended=yes" "$h/harness.conf" && basename "$h"; done | head -1)" = claude ]'
rm -f "$Z"/.ai/sessions/* "$Z/input/kept.txt"; git -C "$Z" add -A >/dev/null 2>&1; git -C "$Z" commit -q -m "tidy after codex runs" --no-verify

echo "== harness: opencode, with nobody present"
# stands in for OpenCode: keeps how it was called and the rules it was given, does in the work
# what OC says, and prints what `opencode run --format json` prints
OCB=$TMP/ocstub; OCO=$TMP/ocstub-out; mkdir -p "$OCB" "$OCO"; export OCO
cat > "$OCB/opencode" <<'EOF'
#!/usr/bin/env bash
if [ "$1" = run ] && [ "$2" = --help ]; then echo "  --standalone   Run with a private server"; exit 0; fi
if [ "$1" = --version ]; then echo 2.3.0; exit 0; fi
n=$(( $(cat "$OCO/n" 2>/dev/null || echo 0) + 1 )); echo "$n" > "$OCO/n"
printf '%s\n' "$@" > "$OCO/args"; cp "$OCO/args" "$OCO/args.$n"
printf '%s' "${OPENCODE_CONFIG_CONTENT:-}" > "$OCO/config"
[ -n "${WS_RUN_DENIED:-}" ] && printf 'write: %s/input/kept.txt\n' "$(pwd -P)" >> "$WS_RUN_DENIED"
nothing_left() { sed -i.bak '/^## 次にやること/,/^## 最終更新/s/^- .*$/- なし/' .ai/status.md; rm -f .ai/status.md.bak; }
commit() { git add -A >/dev/null 2>&1; git commit -q -m "session $n" --no-verify >/dev/null 2>&1; }
case ${OC:-} in
  work) echo "done $n" >> work/o.txt; nothing_left; commit ;;
  twice) echo "done $n" >> work/o.txt; [ "$n" -ge 2 ] && nothing_left; commit ;;
  fail) echo '{"type":"error","timestamp":1,"sessionID":"ses_x","error":{"type":"provider","message":"no model"}}'; exit 1 ;;
esac
cat <<JSON
{"type":"step_start","timestamp":1,"sessionID":"ses_$n","part":{"type":"step-start"}}
{"type":"tool_use","timestamp":2,"sessionID":"ses_$n","part":{"type":"tool","tool":"shell","state":{"status":"error","input":{"command":"git push"},"error":"Permission denied: shell"}}}
{"type":"tool_use","timestamp":3,"sessionID":"ses_$n","part":{"type":"tool","tool":"shell","state":{"status":"error","input":{"command":"npm test"},"error":"exit code 1"}}}
{"type":"tool_use","timestamp":4,"sessionID":"ses_$n","part":{"type":"tool","tool":"write","state":{"status":"completed","input":{"path":"work/o.txt"},"output":"ok"}}}
{"type":"step_finish","timestamp":5,"sessionID":"ses_$n","part":{"type":"step-finish","reason":"tool-calls","cost":0.01,"tokens":{"input":1,"output":1}}}
{"type":"text","timestamp":6,"sessionID":"ses_$n","part":{"type":"text","text":"did it\nsecond line"}}
{"type":"step_finish","timestamp":7,"sessionID":"ses_$n","part":{"type":"step-finish","reason":"stop","cost":0.0025,"tokens":{"input":1,"output":1}}}
JSON
EOF
chmod +x "$OCB/opencode"
oc() { rm -f "$OCO"/*; PATH="$OCB:$STUB:$PATH" "$WS" run 2026-01-15_hz --harness opencode "$@" 2>&1; }
ocarg() { grep -qxF -- "$1" "$OCO/${2:-args}"; }
# does the list of rules, read in order with the last match deciding, give this effect?
rule() { python3 -c '
import fnmatch, json, sys
action, resource, want = sys.argv[2:5]
def m(pat, s):  # * is any run of characters, ? is one; "x *" also matches a bare "x"
    return fnmatch.fnmatchcase(s, pat) or (pat.endswith(" *") and s == pat[:-2])
eff = "ask"
for r in json.load(open(sys.argv[1]))["permissions"]:
    if m(r["action"], action) and m(r["resource"], resource):
        eff = r["effect"]
sys.exit(0 if eff == want else 1)' "$OCO/config" "$@"; }
mkdir -p "$TMP/ocdir"; OCD=$(cd "$TMP/ocdir" && pwd -P)
printf 'write %s\ntool mcp_jira_get\nrun npm test *\n' "$TMP/ocdir" > "$R/roles/example/unattended.allow"
echo x > "$Z/input/kept.txt"; ztodo "something for opencode"
ZP=$(cd "$Z" && pwd -P)
o=$(OC=work oc "do the thing" -- -m local/m1); rc=$?
t "a run with OpenCode goes through and records the session" '[ $rc -eq 0 ] && [ "$(cat "$OCO/n")" = 1 ] && [ "$(tail -1 "$ZT" | cut -f2,3,4,6,8)" = "ok	4	0.0125	2	done" ] && echo "$o" | grep -q "^  did it$" && echo "$o" | grep -q "^  second line$"'
t "the session runs on a server of its own, and nothing approves by itself" 'ocarg run && ocarg --standalone && [ "$(grep -A1 -x -- --format "$OCO/args" | tail -1)" = json ] && ! grep -qx -- "--auto\|--yolo\|--dangerously-skip-permissions" "$OCO/args" && [ "$(grep -A1 -x -- -m "$OCO/args" | tail -1)" = local/m1 ] && grep -q "do the thing" "$OCO/args"'
t "everything is denied first, so nothing the user or the work allows carries over" 'python3 -c "import json,sys; r=json.load(open(\"$OCO/config\"))[\"permissions\"][0]; sys.exit(0 if r == {\"action\": \"*\", \"resource\": \"*\", \"effect\": \"deny\"} else 1)" && rule question x deny && rule subagent general deny && rule mcp_other_tool x deny'
t "reading, the web and skills are allowed anywhere" 'rule read /etc/hosts allow && rule external_directory /home/x allow && rule webfetch https://example.com allow && rule skill session-end allow'
t "editing is allowed in the work folder and where the run allows, and nowhere else" 'rule edit work/a.txt allow && rule edit "$ZP/work/a.txt" allow && rule edit "$OCD/x.txt" allow && rule edit /etc/passwd deny && rule edit "$HOME/x" deny && rule edit ../outside.txt deny && rule edit work/../../x deny'
t "what the harnesses keep and what runs by itself is not edited" 'rule edit .claude/settings.json deny && rule edit "$ZP/.claude/settings.json" deny && rule edit .opencode/plugins/workspace.ts deny && rule edit opencode.json deny && rule edit .codex/hooks.json deny && rule edit .pre-commit-config.yaml deny && rule edit repos/app/.git/config deny && rule edit .ai/runs.tsv deny && rule edit .roles/common/instructions.md deny'
t "the shell runs only what the run allows, one command without redirection" 'rule shell "git add -A" allow && rule shell "git commit -m x" allow && rule shell "git commit" allow && rule shell "npm test --all" allow && rule shell "touch x" deny && rule shell "git push" deny && rule shell "git commit -m x > /tmp/out" deny && rule shell "git add \$(cat list)" deny && rule shell "npm test < in" deny'
t "a tool the run allows is allowed, and the record names what was refused" 'rule mcp_jira_get x allow && [ "$(tail -1 "$ZT" | cut -f7)" = "shell: git push ¦ write: input/kept.txt" ]'
ztodo "more for opencode"
o=$(OC=twice oc --max 3); rc=$?
t "a later session goes on in the conversation of the one before" '[ $rc -eq 0 ] && [ "$(cat "$OCO/n")" = 2 ] && ! grep -qx -- --session "$OCO/args.1" && [ "$(grep -A1 -x -- --session "$OCO/args.2" | tail -1)" = ses_1 ] && ! grep -qx -- --fork "$OCO/args.2"'
ztodo "again for opencode"
o=$(OC=work oc --from ses_users); rc=$?
t "with --from the first session is a copy of the user's conversation" '[ $rc -eq 0 ] && [ "$(grep -A1 -x -- --session "$OCO/args.1" | tail -1)" = ses_users ] && ocarg --fork args.1'
ztodo "again for opencode"
for a in "--auto" "--server http://x" "--agent build" "--continue"; do
  o=$(oc -- $a); rc=$?
  t "$a is not passed on" '[ $rc -ne 0 ] && [ ! -e "$OCO/args" ] && echo "$o" | grep -q "渡せません"'
done
o=$(OC=fail oc); rc=$?
t "a session OpenCode says failed is an error" '[ $rc -ne 0 ] && [ "$(tail -1 "$ZT" | cut -f2)" = error ]'
t "the plugin asks the common path check and keeps no rules of its own" 'grep -q "guard-paths.sh" "$R/roles/common/harness/opencode/workspace.ts" && grep -q "\"--check\"" "$R/roles/common/harness/opencode/workspace.ts" && ! grep -q "input/ に置いたファイルは変更できません" "$R/roles/common/harness/opencode/workspace.ts"'
rm -f "$R/roles/example/unattended.allow" "$Z/input/kept.txt"; git -C "$Z" add -A >/dev/null 2>&1; git -C "$Z" commit -q -m "tidy after opencode runs" --no-verify

echo "== harness: antigravity"
FX=$SRC/tests/fixtures/agy-1.5.14
AH=$Z/.roles/common/harness/antigravity/hook
fx() { sed -e "s|@WORK@|$Z|g" -e "s|@TRANSCRIPT@|$TMP/agy.jsonl|g" "$FX/$1"; }
sed "s|@WORK@|$Z|g" "$FX/transcript.jsonl" > "$TMP/agy.jsonl"
"$WS" link 2026-01-15_hz >/dev/null 2>&1
t "a work holds Antigravity's hooks under a name of their own" 'python3 -c "import json,sys; d=json.load(open(\"$Z/.agents/hooks.json\")); sys.exit(0 if sorted(d[\"abw\"]) == [\"PreToolUse\", \"SessionStart\", \"Stop\"] else 1)"'
t "its skills are real folders that say where the text is" '[ -f "$Z/.agent/skills/session-end/SKILL.md" ] && [ ! -L "$Z/.agent/skills/session-end" ] && [ ! -L "$Z/.agent/skills/session-end/SKILL.md" ] && grep -q "^name: session-end$" "$Z/.agent/skills/session-end/SKILL.md" && grep -q "^description: " "$Z/.agent/skills/session-end/SKILL.md" && grep -q "\.claude/skills/session-end/SKILL.md" "$Z/.agent/skills/session-end/SKILL.md"'
t "the description is the skill's own" '[ "$(grep "^description:" "$Z/.agent/skills/session-end/SKILL.md")" = "$(grep "^description:" "$R/roles/common/skills/session-end/SKILL.md")" ]'
t "ws harness knows Antigravity, and a run does not use it" '"$WS" harness | grep -q "^antigravity	Antigravity	.*無人実行: 未対応$" && ! "$WS" run 2026-01-15_hz --harness antigravity > "$TMP/agr" 2>&1 && grep -q "Antigravity は、無人実行に対応していません" "$TMP/agr"'
mkdir -p "$Z/.claude/skills/own-skill" "$Z/.agent/skills/mine"; printf -- '---\nname: own-skill\ndescription: a skill of this work\n---\n' > "$Z/.claude/skills/own-skill/SKILL.md"; echo "kept by hand" > "$Z/.agent/skills/mine/SKILL.md"
"$WS" link 2026-01-15_hz >/dev/null 2>&1
t "a skill of the work itself gets one too" 'grep -q "^description: a skill of this work$" "$Z/.agent/skills/own-skill/SKILL.md"'
rm -rf "$Z/.claude/skills/own-skill"; "$WS" link 2026-01-15_hz >/dev/null 2>&1
t "it goes when the skill does, and a folder a person made stays" '[ ! -e "$Z/.agent/skills/own-skill" ] && [ "$(cat "$Z/.agent/skills/mine/SKILL.md")" = "kept by hand" ]'
rm -rf "$Z/.agent/skills/mine"
o=$(fx SessionStart.json | WS_CONTEXT_CHARS=9900 "$AH" start)
t "Antigravity is told the state and the instructions at the start, as a system message" 'echo "$o" | python3 -c "import json,sys; c=json.load(sys.stdin)[\"injectSteps\"][0][\"systemMessage\"][\"systemMessage\"]; sys.exit(0 if \"共通ルール\" in c and \"===== .ai/decisions.md =====\" in c and \"session_id=00000000-0000-4000-8000-000000000001\" in c else 1)"'
cmdline=$(python3 -c "import json;print(json.load(open(\"$Z/.agents/hooks.json\"))[\"abw\"][\"SessionStart\"][0][\"command\"])")
t "the hook is found from a folder inside the work" '[ -n "$(cd "$Z/work/deep" && fx SessionStart.json | sh -c "$cmdline")" ]'
echo x > "$Z/input/kept.txt"
at() { fx "PreToolUse-$1.json" | python3 -c 'import json,sys; d=json.load(sys.stdin); d["toolCall"]["args"]["Path"]=sys.argv[1]; print(json.dumps(d))' "$2" | "$AH" guard; }
t "a tool that writes where it may says nothing (any answer would replace Antigravity's own review)" '[ -z "$(fx PreToolUse-write_file.json | "$AH" guard)" ] && [ -z "$(fx PreToolUse-edit_file.json | "$AH" guard)" ] && [ -z "$(at write_file "$Z/input/new.txt")" ]'
o=$(at edit_file "$Z/input/kept.txt")
t "a tool that changes a file in input/ is denied in Antigravity's form" 'echo "$o" | python3 -c "import json,sys; d=json.load(sys.stdin); sys.exit(0 if d[\"decision\"]==\"deny\" and \"input/\" in d[\"reason\"] else 1)" && [ -n "$(at write_file input/kept.txt)" ]'
t "reading that file and running a command are not this hook's to judge" '[ -z "$(at read_file "$Z/input/kept.txt")" ] && [ -z "$(fx PreToolUse-run_command.json | "$AH" guard)" ]'
if command -v jq >/dev/null 2>&1; then
  t "the bridge works without python too" '[ -n "$(at edit_file "$Z/input/kept.txt" | cat)" ] && o2=$(fx PreToolUse-edit_file.json | sed "s|$Z/work/e.txt|$Z/input/kept.txt|" | PATH="$NOPY" "$AH" guard) && echo "$o2" | grep -q "\"decision\":\"deny\""'
else
  echo "  skip the bridge works without python too (no jq on this PC)"
fi
rm -f "$Z"/.ai/sessions/*
o=$(fx Stop.json | PATH="$STUB:$PATH" "$AH" stop)
f=$(ls "$Z"/.ai/sessions/*_00000000-0000-4000-8000-000000000001.jsonl.gz 2>/dev/null | head -1)
t "at a stop the conversation is saved and what is left undone is said" '[ -n "$f" ] && zc "$f" | grep -q "first request" && echo "$o" | python3 -c "import json,sys; d=json.load(sys.stdin); sys.exit(0 if d[\"decision\"]==\"continue\" and \"未コミット\" in d[\"reason\"] else 1)"'
o=$(fx Stop.json | PATH="$STUB:$PATH" "$AH" stop)
t "the same thing is not said twice in one conversation" 'echo "$o" | python3 -c "import json,sys; d=json.load(sys.stdin); sys.exit(0 if d == {\"decision\": \"\"} else 1)" && [ -z "$(git -C "$Z" status --porcelain | grep ws-stop)" ]'
o=$("$R/roles/common/plugins/user-turns" "$Z/.ai/sessions")
t "the user's turns are read from Antigravity's record: only what was typed" 'echo "$o" | grep -q "ユーザーの発言 2 回" && echo "$o" | grep -q "^- first request$" && echo "$o" | grep -q "^- second request$"'
rm -f "$Z"/.ai/sessions/* "$Z/input/kept.txt"
t "the environment's folder gives Antigravity its skills and its start" '[ -f "$SRC/.agent/skills/ws-new/SKILL.md" ] && "$SRC/roles/common/harness/antigravity/link" --check "$SRC" && python3 -c "import json;json.load(open(\"$SRC/.agents/hooks.json\"))[\"abw\"][\"SessionStart\"]"'
cp -R "$R/.agent" "$TMP/agent.keep"; sed -i.bak 's/^description: .*/description: stale/' "$R/.agent/skills/ws-new/SKILL.md"; rm -f "$R/.agent/skills/ws-new/SKILL.md.bak"
t "ws check says when they are out of step with the environment's skills" '! "$WS" check > "$TMP/chk" 2>&1 && grep -q "Antigravity 用のファイルが、環境のスキルと合っていません: .agent/skills/ws-new" "$TMP/chk"'
"$R/roles/common/harness/antigravity/link" "$R" && t "and the link step puts them back in step" '"$WS" check >/dev/null 2>&1 && diff -r "$R/.agent" "$TMP/agent.keep" >/dev/null'
o=$(printf '{"cwd":"%s","hookEventName":"SessionStart"}' "$R" | WS_RETRO_AFTER=1 "$R/roles/common/harness/antigravity/hook" status)
t "the start in the environment's folder says nothing when there is nothing to do" '[ -z "$o" ] || echo "$o" | python3 -c "import json,sys; json.load(sys.stdin)[\"injectSteps\"][0][\"systemMessage\"][\"systemMessage\"]"'

echo "== language"
t "the headings of a new work carry marks" 'grep -q "^## 今の状態 <!-- ws:now -->$" "$Z/.ai/status.md" && grep -q "<!-- ws:working -->" "$Z/.ai/status.md" && grep -q "<!-- ws:waiting -->" "$Z/.ai/status.md" && grep -q "<!-- ws:next -->" "$Z/.ai/status.md" && grep -q "^## 未整理 <!-- ws:unsorted -->$" "$Z/.ai/decisions.md" && grep -q "ws:purpose" "$Z/AGENTS.md"'
t "a work is in the language of the environment unless another is asked for" '[ "$(cat "$Z/.ai/language")" = 日本語 ]'
PATH="$NOGL" "$WS" new lang example --language "Español (México)" >/dev/null 2>&1
G=$R/workspaces/2026-01-15_lang
t "ws new --language sets the language of the work, any name" '[ "$(cat "$G/.ai/language")" = "Español (México)" ] && [ -z "$(git -C "$G" status --porcelain)" ]'
t "a language needs a name" '! PATH="$NOGL" "$WS" new lang2 example --language >/dev/null 2>&1 && [ ! -e "$R/workspaces/2026-01-15_lang2" ]'
sed -i.bak 's/^language=.*/language=English/' "$R/ws.conf"; rm -f "$R/ws.conf.bak"
PATH="$NOGL" "$WS" new lang3 example >/dev/null 2>&1
t "the environment's setting is what a new work gets" '[ "$(cat "$R/workspaces/2026-01-15_lang3/.ai/language")" = English ]'
sed -i.bak 's/^language=.*/language=日本語/' "$R/ws.conf"; rm -f "$R/ws.conf.bak"
# the model new conversations of a work start with
md() { "$R/roles/common/harness/$1/model" "$R/workspaces/2026-01-15_$2" ${3+"$3"}; }
t "without a setting a new work names no model" '[ -z "$(md claude lang3)$(md codex lang3)$(md opencode lang3)" ] && [ ! -e "$R/workspaces/2026-01-15_lang3/.codex/config.toml" ]'
cp "$R/ws.conf" "$TMP/conf.keep"; printf 'model.claude=opus\nmodel.opencode=local/some-model\n' >> "$R/ws.conf"
PATH="$NOGL" "$WS" new mod1 example >/dev/null 2>&1; M=$R/workspaces/2026-01-15_mod1
t "a new work gets the models of ws.conf, committed, beside what the settings had" '[ "$(md claude mod1)" = opus ] && [ "$(md opencode mod1)" = local/some-model ] && [ -z "$(git -C "$M" status --porcelain)" ] && python3 -c "import json;a=json.load(open(\"$M/.claude/settings.json\"));b=json.load(open(\"$M/opencode.json\"));assert a[\"hooks\"][\"Stop\"] and len(b[\"instructions\"])==3"'
PATH="$NOGL" "$WS" new mod2 example --model "claude=sonnet[1m]" --model=codex=gpt-x --model opencode= >/dev/null 2>&1
t "ws new --model goes before it, per harness, also to name none" '[ "$(md claude mod2)" = "sonnet[1m]" ] && [ "$(md codex mod2)" = gpt-x ] && [ -z "$(md opencode mod2)" ]'
cp "$TMP/conf.keep" "$R/ws.conf"
bad() { ! PATH="$NOGL" "$WS" new mod3 example "$@" > "$TMP/bad" 2>&1 && [ ! -e "$R/workspaces/2026-01-15_mod3" ]; }
t "a harness that has no model per work is told, and nothing is made" 'bad --model antigravity=x && grep -q "Antigravity は、作業ごとのモデルを決められません" "$TMP/bad"'
t "nor with an unknown harness, no harness, no value or a name that is none" 'bad --model nosuch=x && bad --model opus && bad --model && bad --model "claude=a b" && bad --model "codex=a\"b"'
printf 'model = "old"\nsandbox_mode = "read-only"\n[profiles.x]\nmodel = "other"\n' > "$M/.codex/config.toml"; md codex mod1 new
t "Codex's own file keeps the rest, and a model inside a table" '[ "$(md codex mod1)" = new ] && [ "$(grep -c "^model = " "$M/.codex/config.toml")" -eq 2 ] && grep -q "^sandbox_mode" "$M/.codex/config.toml" && ! grep -q old "$M/.codex/config.toml"'
# a run with nobody present reads no settings of the work: it is given the model
sess1() { local h=$1; shift; (cd "$M" && rm -f "$STUB_OUT"/* "$CXO"/* && PATH="$STUB_BIN:$CXB:$PATH" WS_ROLES_COMMON=$R/roles/common WS_RUN_PROMPT=x "$R/roles/common/harness/$h/run" session "$@" </dev/null >/dev/null 2>&1); }
sess1 claude; t "an unattended session of Claude Code starts with the work's model" '[ "$(after --model)" = opus ]'
sess1 claude --model m1; t "unless the run names one" '[ "$(grep -c -x -- --model "$STUB_OUT/args")" -eq 1 ] && arg m1'
WS_RUN_RESUME=sid-1 sess1 claude; t "and a conversation gone on with keeps its own" '! arg --model && arg sid-1'
sess1 codex; t "the same in Codex" 'cxarg -m && cxarg new'
o=$("$G/.roles/common/plugins/work-state" start "$G")
t "a session is told the language and what the marks are for" 'echo "$o" | grep -q "^この作業の言語: Español (México)$" && echo "$o" | grep -q "ws:next" && echo "$o" | grep -q "丸かっこ"'
t "a work in Japanese is told so in one line (replies drifted late in long sessions)" '! "$Z/.roles/common/plugins/work-state" start "$Z" | grep -q "この作業の言語" && [ "$("$Z/.roles/common/plugins/work-state" start "$Z" | grep -c "^作業の言語: 日本語（")" -eq 1 ]'
for l in ja Japanese JA-JP; do echo "$l" > "$G/.ai/language"; t "$l is Japanese" '! "$G/.roles/common/plugins/work-state" start "$G" | grep -q "この作業の言語" && "$G/.roles/common/plugins/work-state" start "$G" | grep -q "^作業の言語: 日本語（"'; done
echo "Español (México)" > "$G/.ai/language"
o=$(printf '{"cwd":"%s"}' "$G" | CLAUDE_PROJECT_DIR=$G "$G/.roles/common/harness/claude/hook" start)
t "the hook of a harness passes it on" 'echo "$o" | grep -q "この作業の言語: Español"'
cat > "$G/.ai/status.md" <<'EOF'
# Estado del trabajo

## Estado actual <!-- ws:now -->

(resumen en pocas líneas)
El saludo está creado.

## En curso <!-- ws:working -->

- (ninguno)

## Esperando al usuario <!-- ws:waiting -->

- ¿Formal o informal?

## Siguiente tarea <!-- ws:next -->

1. Revisar el saludo.
- （なし）

## Última actualización <!-- ws:updated -->

- Fecha:
EOF
git -C "$G" add -A; git -C "$G" commit -q -m "estado" --no-verify
o=$("$WS" list)
t "sections are found by their marks, whatever language the headings are in" 'echo "$o" | grep -q "今の状態: El saludo está creado.$" && echo "$o" | grep -q "^    - ¿Formal o informal?$" && echo "$o" | grep -q "^    1. Revisar el saludo.$"'
t "a line that is all in parentheses says nothing, in any language" '! echo "$o" | grep -q "ninguno\|resumen en pocas\|（なし）" && ! "$G/.roles/common/plugins/work-state" start "$G" | grep -q "「作業中」に以下の記載"'
sed -i.bak 's/^- (ninguno)$/- portátil \/ 2026-01-15 10:00 \/ saludo/' "$G/.ai/status.md"; rm -f "$G/.ai/status.md.bak"
t "who is at work is seen too" '"$WS" list | grep -q "portátil / 2026-01-15 10:00 / saludo" && "$G/.roles/common/plugins/work-state" start "$G" | grep -q "portátil"'
git -C "$G" checkout -q -- .ai/status.md
cat > "$G/.ai/decisions.md" <<'EOF'
# Encargos y decisiones

## Sin clasificar <!-- ws:unsorted -->

- El usuario prefiere el tuteo (2026-01-15).
- Otra nota.

## Solo este trabajo <!-- ws:this-work -->

- No cuenta.
EOF
t "what is unsorted is counted under its mark" '"$WS" retro 2>/dev/null | grep -A3 "2026-01-15_lang$" | grep -q "未整理: 2 件"'
t "the purpose is seen as empty by its mark, and as written once it is" '"$G/.roles/common/plugins/work-state" start "$G" | grep -q "AGENTS.md の目的が空です" && sed -i.bak "s/^- 目的: <!-- ws:purpose -->$/- Propósito: crear el saludo <!-- ws:purpose -->/" "$G/AGENTS.md" && ! "$G/.roles/common/plugins/work-state" start "$G" | grep -q "AGENTS.md の目的が空です"'
rm -f "$G/AGENTS.md.bak"; sed -i.bak 's/^- Propósito: crear el saludo <!-- ws:purpose -->$/- Propósito: <!-- ws:purpose -->/' "$G/AGENTS.md"; rm -f "$G/AGENTS.md.bak"
t "also when the label is in another language" '"$G/.roles/common/plugins/work-state" start "$G" | grep -q "AGENTS.md の目的が空です"'
# the environment's own language
t "the environment says its language" '[ "$("$WS" language)" = 日本語 ]'
t "a session in the environment's folder is told nothing about it while it is Japanese" '[ -z "$("$WS" status --session --no-fetch 2>&1 | grep "この環境の言語")" ]'
o=$("$WS" language "English (UK)" 2>&1)
t "ws language sets it, and works made from then on get it" 'echo "$o" | grep -q "この環境の言語: English (UK)" && [ "$("$WS" language)" = "English (UK)" ] && grep -q "^language=English (UK)$" "$R/ws.conf" && [ "$(grep -c "^language=" "$R/ws.conf")" = 1 ] && grep -q "^# " "$R/ws.conf" && PATH="$NOGL" "$WS" new lang4 example >/dev/null 2>&1 && [ "$(cat "$R/workspaces/2026-01-15_lang4/.ai/language")" = "English (UK)" ]'
o=$("$WS" status --session --no-fetch 2>&1)
t "a session in the environment's folder is then told the language and what is written in it" 'echo "$o" | grep -q "^この環境の言語: English (UK)$" && echo "$o" | grep -q "retro/" && echo "$o" | grep -q "knowledge/"'
t "plain ws status and the start of a work say nothing of the environment's language" '! "$WS" status --no-fetch 2>&1 | grep -q "この環境の言語" && ! "$Z/.roles/common/plugins/work-state" start "$Z" | grep -q "この環境の言語"'
o=$(printf '{"cwd":"%s","hookEventName":"SessionStart"}' "$R" | "$R/roles/common/harness/antigravity/hook" status)
t "the start hooks of the environment's folder ask for it" 'echo "$o" | grep -q "この環境の言語: English (UK)" && grep -q "ws status --session" "$SRC/.claude/settings.json" && grep -q "status --session" "$SRC/.codex/hooks.json"'
t "a work that exists keeps its own language" '[ "$(cat "$Z/.ai/language")" = 日本語 ] && [ "$(cat "$G/.ai/language")" = "Español (México)" ]'
t "a language is one name" '! "$WS" language "" >/dev/null 2>&1 && ! "$WS" language a b >/dev/null 2>&1 && [ "$("$WS" language)" = "English (UK)" ]'
"$WS" language 日本語 >/dev/null 2>&1
rm -f "$R/ws.conf"; t "without the setting the environment is in Japanese, and setting it makes the file" '[ "$("$WS" language)" = 日本語 ] && "$WS" language Deutsch >/dev/null 2>&1 && [ "$(cat "$R/ws.conf")" = "language=Deutsch" ]'
cp "$TMP/ws.conf" "$R/ws.conf"
# a work made before the marks: read by the Japanese names, and marked by ws link
sed -i.bak 's/ <!-- ws:[a-z-]* -->$//' "$Z/.ai/status.md" "$Z/.ai/decisions.md"; rm -f "$Z"/.ai/*.bak
sed -i.bak "/^## 次にやること/,/^## 最終更新/s/^- .*\$/- 古い作業の続き/" "$Z/.ai/status.md"; rm -f "$Z/.ai/status.md.bak"
t "a work without marks is read by the Japanese names" '! grep -q "ws:" "$Z/.ai/status.md" && "$WS" list | grep -q "^    - 古い作業の続き$"'
o=$("$WS" link 2026-01-15_hz 2>&1)
t "ws link puts the marks on the headings of such a work and says so" 'grep -q "^## 次にやること <!-- ws:next -->$" "$Z/.ai/status.md" && grep -q "^## 最終更新（日時・環境名・コミット） <!-- ws:updated -->$" "$Z/.ai/status.md" && grep -q "^## 未整理 <!-- ws:unsorted -->$" "$Z/.ai/decisions.md" && echo "$o" | grep -q "見出しに目印を付けました: 2026-01-15_hz/.ai/status.md（次にやること）" && "$WS" list | grep -q "^    - 古い作業の続き$"'
cp "$Z/.ai/status.md" "$TMP/st.keep"; cp "$G/.ai/status.md" "$TMP/st.es"
o=$("$WS" link 2026-01-15_hz 2>&1; "$WS" link 2026-01-15_lang 2>&1)
t "and leaves headings alone that have them, in whatever language" 'cmp -s "$Z/.ai/status.md" "$TMP/st.keep" && cmp -s "$G/.ai/status.md" "$TMP/st.es" && ! echo "$o" | grep -q "目印を付けました"'

echo "== ws sessions"
o=$(fx SessionStart.json | "$AH" start >/dev/null; cat "$(git -C "$Z" rev-parse --absolute-git-dir)/ws-conversation.antigravity")
t "Antigravity's hook keeps the id of the work's conversation beside its git files" '[ "$o" = 00000000-0000-4000-8000-000000000001 ] && [ -z "$(git -C "$Z" status --porcelain | grep ws-conversation)" ]'
if command -v tmux >/dev/null 2>&1; then
  # an environment is a git repository; the record is kept beside its git files
  git -C "$R" init -q 2>/dev/null
  PATH="$NOGL" "$WS" new ses1 example >/dev/null 2>&1; PATH="$NOGL" "$WS" new ses2 example >/dev/null 2>&1
  S1=$R/workspaces/2026-01-15_ses1; S2=$R/workspaces/2026-01-15_ses2
  REC=$(git -C "$R" rev-parse --absolute-git-dir 2>/dev/null || echo "$R/.git")/ws-sessions.tsv
  # Harnesses that say how they were started, keep what the real ones keep while they run (with
  # FAKE_ID, or an id they are told to go on with), and stay. FAKE_REMOTE: reachable from other
  # devices. FAKE_CHILD: starts another harness itself (one: the child is not told to do so too).
  FK=$TMP/fakeh; mkdir -p "$FK"; CH=$TMP/chome; mkdir -p "$CH/sessions" "$CH/projects/p" "$CH/conv/conversations" "$CH/other folder" "$CH/plain"
  for c in claude agy codex opencode; do
    cat > "$FK/$c" <<FAKE
#!/bin/sh
echo "\$(pwd) $c \$*" >> "$TMP/started"
case "\$1" in --resume|resume|--conversation) [ "\$2" = --last ] || FAKE_ID=\$2 ;; esac
case "\$*" in *--remote-control*) FAKE_REMOTE=1 ;; esac
[ ! -e "\$(pwd)/.ask" ] || [ $c != claude ] || python3 "$FK/ask.py"
[ -z "\$FAKE_PID" ] || echo "\$\$" > "\$FAKE_PID"
[ -z "\$FAKE_CHILD" ] || FAKE_CHILD= "$FK/codex" &
if [ -n "\$FAKE_ID" ]; then case $c in
  claude) r=; [ -n "\$FAKE_REMOTE" ] && r=',"bridgeSessionId":"b"'
    [ -n "\$FAKE_BLANK" ] || : > "$CH/projects/p/\$FAKE_ID.jsonl"
    echo "{\"kind\":\"\${FAKE_KIND:-interactive}\",\"cwd\":\"\$(pwd)\",\"sessionId\":\"\$FAKE_ID\"\$r}" > "$CH/sessions/\$\$.json" ;;
  codex) f="$CH/rollout-2026-01-15T00-00-00-\$FAKE_ID.jsonl"; echo '{"payload":{"originator":"codex-tui"}}' > "\$f"; exec 9< "\$f" ;;
  agy) f="$CH/conv/conversations/\$FAKE_ID.db"; : > "\$f"; exec 9< "\$f" ;;
esac; fi
echo ready; sleep 60 & wait
FAKE
    chmod +x "$FK/$c"
  done
  # the question Claude Code asks at its start, with the arrow at No; ends with the answer
  cat > "$FK/ask.py" <<'ASK'
import os, sys, tty
tty.setcbreak(0); at = 0
while True:
    print("\033[2J\033[HAllow external CLAUDE.md file imports?\n")
    for i, a in enumerate(("No, disable external imports", "Yes, allow external imports")):
        print(("\u276f " if i == at else "  ") + a)
    sys.stdout.flush()
    k = os.read(0, 8)
    if k in (b"\x1b[B", b"\x1bOB"): at = 1
    if k in (b"\r", b"\n"): break
open(".answer", "w").write("yes" if at else "no")
print("\033[2J\033[Hready", flush=True)
ASK
  # only the processes of this test are seen, never the sessions that are really open on this PC
  RPS=$(command -v ps)
  printf '#!/bin/sh\n"%s" "$@" | grep -F "%s/"\nexit 0\n' "$RPS" "$FK" > "$FK/ps"; chmod +x "$FK/ps"
  I1=11111111-0000-4000-8000-000000000001; I2=22222222-0000-4000-8000-000000000002; I3=33333333-0000-4000-8000-000000000003; I4=44444444-0000-4000-8000-000000000004; I5=55555555-0000-4000-8000-000000000005
  OF=$(cd -P "$CH/other folder" && pwd -P); PF=$(cd -P "$CH/plain" && pwd -P); S1=$(cd -P "$S1" && pwd -P); S2=$(cd -P "$S2" && pwd -P)
  sess() { PATH="$FK:$PATH" CLAUDE_CONFIG_DIR=$CH WS_RESTORE_WAIT=1 WS_OPENED_WAIT=5 "$WS" sessions "$@" 2>&1; }
  open_in() { local s=$1 d=$2; shift 2; PATH="$FK:$PATH" CLAUDE_CONFIG_DIR=$CH tmux new-session -d -s "$s" -c "$d" "$*"; }
  open_in ws-ses1-claude "$S1" "FAKE_REMOTE=1 FAKE_ID=$I1 $FK/claude"
  open_in ws-ses1-antigravity "$S1" "FAKE_ID=$I2 $FK/agy"
  open_in ws-ses2-codex "$S2" "FAKE_ID=$I3 $FK/codex"
  open_in ws-ses1-opencode "$S1" "$FK/opencode"
  open_in mine "$OF" "FAKE_ID=$I4 FAKE_CHILD=1 $FK/claude"
  tmux new-window -d -t "=mine:" -c "$PF" "FAKE_BLANK=1 FAKE_ID=$I5 CLAUDE_CONFIG_DIR=$CH $FK/claude"
  # not sessions with a person, or no harness
  open_in notes "$S1" "sleep 60"
  open_in once "$PF" "$FK/claude -p hello"
  open_in bg "$PF" "FAKE_KIND=bg FAKE_ID=66666666-0000-4000-8000-000000000006 $FK/claude"
  open_in run1 "$PF" "$FK/codex exec hello"
  open_in run2 "$PF" "$FK/opencode run hello"
  # one outside tmux: a terminal of its own
  (cd "$PF" && FAKE_PID=$TMP/outside.pid FAKE_ID=$I2 python3 -c 'import pty,sys; pty.spawn(sys.argv[1:])' "$FK/codex" </dev/null >/dev/null 2>&1) &
  sleep 1.5
  sess save
  tb=$(printf '\t')
  t "the stand-ins for the harnesses do not start one another without end" '[ "$("$RPS" -ww -u "$(id -u)" -o args= | grep -F "$FK/" | grep -vc grep)" -lt 40 ]'
  t "ws sessions save records the sessions of every harness, with the conversation each has open" '[ "$(grep "^ws-" "$REC" | sort)" = "$(printf "%s\t%s\t%s\t%s\t%s\n" ws-ses1-antigravity "$S1" antigravity $I2 - ws-ses1-claude "$S1" claude $I1 yes ws-ses1-opencode "$S1" opencode - - ws-ses2-codex "$S2" codex $I3 -)" ]'
  t "also in a folder that is no work, two in one tmux session, and one nothing was said in" 'grep -qxF "mine${tb}$OF${tb}claude${tb}$I4${tb}-" "$REC" && grep -qxF "mine${tb}$PF${tb}claude${tb}new${tb}-" "$REC"'
  t "also outside tmux, under the name it will get there" 'grep -qxF "plain-codex${tb}$PF${tb}codex${tb}$I2${tb}-" "$REC"'
  t "runs with nobody present, what a harness starts itself, and other programs are not recorded" '[ "$(wc -l < "$REC")" -eq 7 ]'
  t "nothing is in what the environment tracks" '[ -z "$(git -C "$R" status --porcelain 2>/dev/null | grep ws-sessions)" ]'
  o=$(sess)
  t "ws sessions shows the record and what runs" 'echo "$o" | grep -q "^ws-ses1-claude	2026-01-15_ses1	claude	動いている$" && echo "$o" | grep -qF "mine${tb}$OF${tb}claude${tb}動いている" && echo "$o" | grep -q "起動時に開き直す: 未設定"'
  tmux kill-server; kill "$(cat "$TMP/outside.pid")"; sleep 0.5
  sess save
  t "with nothing running (just started), the record stays" '[ "$(wc -l < "$REC")" -eq 7 ]'
  # opened by hand before the restore, after a restart
  echo another-start > "$REC.boot"
  open_in byhand "$OF" "$FK/claude --resume $I4"; sleep 0.7
  sess save
  t "after a restart, what was not restored yet stays beside what runs" '[ "$(wc -l < "$REC")" -eq 7 ] && grep -q "^byhand${tb}.*${tb}$I4${tb}" "$REC" && [ "$(grep -c "$I4" "$REC")" -eq 1 ]'
  tmux new-session -d -s plain-codex -c "$TMP" "sleep 60"
  rm -f "$TMP/started"
  o=$(sess restore)
  t "ws sessions restore starts each again, going on with the conversation it had" 'echo "$o" | grep -q "開き直しました: ws-ses1-claude" && grep -qxF "$S1 claude --resume $I1 --remote-control 2026-01-15_ses1" "$TMP/started" && grep -qxF "$S2 codex resume $I3" "$TMP/started" && grep -qxF "$S1 agy --conversation $I2" "$TMP/started"'
  t "with the last one of the folder where the harness does not tell, and afresh where nothing was said" 'grep -qxF "$S1 opencode --continue" "$TMP/started" && grep -qxF "$PF claude " "$TMP/started"'
  t "a conversation that is already open is left alone, whatever its session is called" 'echo "$o" | grep -q "動いています: byhand" && ! grep -q "$I4" "$TMP/started"'
  t "a name that something else uses is not touched" 'echo "$o" | grep -q "開き直しました: plain-codex-codex" && [ "$(tmux list-sessions -F "#{session_name}" | grep -c "^plain-codex")" -eq 2 ]'
  t "the sessions run in their folders" 'tmux list-sessions -F "#{session_name}	#{session_path}" | grep -q "^ws-ses2-codex	$S2$"'
  rm -f "$TMP/started"; o=$(sess restore)
  t "a second restore starts nothing" 'echo "$o" | grep -q "動いています: ws-ses1-claude" && [ ! -e "$TMP/started" ]'
  sess save
  t "and a save after it records the same" '[ "$(wc -l < "$REC")" -eq 7 ] && [ "$(cat "$REC.boot")" != another-start ]'
  tmux kill-server; sleep 0.5
  # the question about imports: answered for a work that takes in only abw's own files
  printf '%s\t%s\tclaude\t%s\tyes\n' ask1 "$S1" "$I1" ask2 "$S2" "$I2" > "$REC"; touch "$S1/.ask" "$S2/.ask"
  cp "$S2/AGENTS.md" "$TMP/agents.keep"; echo note > "$CH/foreign.md"; printf '\n@%s\n' "$CH/foreign.md" >> "$S2/AGENTS.md"
  o=$(sess restore)
  t "the question about external imports is answered with yes in a work, and its address is told" '[ "$(cat "$S1/.answer")" = yes ] && echo "$o" | grep -q "開き直しました: ask1（https://claude.ai/code/b）"'
  t "not where the work takes in a file from elsewhere: that is told, with the file" '[ ! -e "$S2/.answer" ] && echo "$o" | grep -q "画面を確かめてください: ask2（.*foreign.md）"'
  cp "$TMP/agents.keep" "$S2/AGENTS.md"; rm -f "$S1/.ask" "$S2/.ask" "$S1/.answer"
  tmux kill-server; sleep 0.5
  # two in one tmux session; the form of the record before this
  printf '%s\t%s\tclaude\t%s\tyes\n' two "$OF" "$I4" two "$PF" "$I5" > "$REC"; printf 'ws-ses1-claude\t2026-01-15_ses1\tclaude\nws-ses1-antigravity\t2026-01-15_ses1\tantigravity\n' >> "$REC"
  echo conv-7 > "$(git -C "$S1" rev-parse --absolute-git-dir)/ws-conversation.antigravity"
  rm -f "$TMP/started"; o=$(sess restore)
  t "two of one tmux session become two windows of it" '[ "$(tmux list-windows -t "=two:" | wc -l)" -eq 2 ]'
  t "a folder's name with a space is passed as one word" 'tmux list-panes -a -F "#{pane_start_command}" | grep -qF -- "--remote-control '"'"'other folder'"'"'"'
  t "a record of the form before is still restored" 'grep -qxF "$S1 claude --continue --remote-control 2026-01-15_ses1" "$TMP/started"'
  t "a harness that cannot pick by the folder is given the id its hook kept" 'grep -qxF "$S1 agy --conversation conv-7" "$TMP/started"'
  tmux kill-server; sleep 0.5
  ws_close_line=$(grep "^2026-01-15_ses2	" "$R/workspaces.txt"); sed -i.bak "s|^2026-01-15_ses2	.*|&	2026-01-16|" "$R/workspaces.txt"; rm -f "$R/workspaces.txt.bak"
  rm -f "$(git -C "$S1" rev-parse --absolute-git-dir)/ws-conversation.antigravity"
  { printf '%s\t%s\t%s\t-\t-\n' ws-ses2-codex "$S2" codex ws-ses1-antigravity "$S1" antigravity ws-ses1-opencode "$S1" opencode oc2 "$S1" opencode gone "$TMP/no-such" claude ws-ses1-claude "$S1" claude; } > "$REC"
  printf '#!/bin/sh\nexit 1\n' > "$FK/opencode"; rm -f "$FK/claude"
  ln -sf "$(command -v tmux)" "$FK/tmux"   # (not in /usr/bin everywhere)
  o=$(PATH="$FK:$NOGL:/usr/bin:/bin" CLAUDE_CONFIG_DIR=$CH WS_RESTORE_WAIT=1 "$WS" sessions restore 2>&1)
  t "a closed work is not started again" 'echo "$o" | grep -q "開き直していません: ws-ses2-codex（作業 2026-01-15_ses2 は閉じています）" && ! tmux has-session -t "=ws-ses2-codex" 2>/dev/null'
  t "nor one in a folder that is gone" 'echo "$o" | grep -q "開き直していません: gone（フォルダがありません"'
  t "nor one whose conversation id was not kept" 'echo "$o" | grep -q "開き直していません: ws-ses1-antigravity（前回の会話の id が記録されていません"'
  t "nor the last conversation of a folder a second time" 'echo "$o" | grep -q "開き直していません: oc2（同じ会話を"'
  t "a harness that ends at once is told" 'echo "$o" | grep -q "開き直しましたが、すぐに終わりました: ws-ses1-opencode"'
  t "a harness whose command is not on the PATH is told, with the PATH" 'echo "$o" | grep -q "開き直していません: ws-ses1-claude（claude が見つかりません。PATH: "'
  tmux kill-server 2>/dev/null; sed -i.bak "s|^2026-01-15_ses2	.*|$ws_close_line|" "$R/workspaces.txt"; rm -f "$R/workspaces.txt.bak"
  o=$( . "$R/roles/common/harness/hooklib.sh"; told_conversation resume --last -m x resume $I3; told_conversation "-r --resume" "-c --continue" -c; told_conversation "-r --resume" "-c" --resume; echo end)
  t "a harness still at its start screen keeps the conversation it was told" '[ "$o" = "$(printf "%s\n-\nend" $I3)" ]'
  # starting them when the PC starts: systemd's user units, or cron
  SY=$TMP/fakesys; mkdir -p "$SY"
  printf '#!/bin/sh\necho "$*" >> "%s/systemctl.log"\n' "$TMP" > "$SY/systemctl"
  printf '#!/bin/sh\necho no\n' > "$SY/loginctl"
  printf '#!/bin/sh\nif [ "$1" = -l ]; then cat "%s/crontab" 2>/dev/null || exit 1; else cat "$1" > "%s/crontab"; fi\n' "$TMP" "$TMP" > "$SY/crontab"
  cp "$FK/ps" "$SY/ps"; chmod +x "$SY"/*
  XD=$TMP/xdg
  SP="$SY:/x/.claude/rm-guard/0123:/keep/one:$SY:/keep/two:/keep/one:$PATH"   # (a folder of one session, and repeated ones)
  o=$(PATH="$SP" XDG_CONFIG_HOME=$XD WS_AUTOSTART=systemd "$WS" sessions autostart on 2>&1)
  u=$(ls "$XD/systemd/user" 2>/dev/null | grep -v -- -save | grep "\.service$" | head -1)
  t "autostart on places user units: restore at startup, save every 5 minutes" '[ -n "$u" ] && grep -q "^ExecStart=\"$R/scripts/ws\" sessions restore$" "$XD/systemd/user/$u" && grep -q "^OnBootSec=1min$" "$XD/systemd/user/${u%.service}.timer" && grep -q "^OnUnitActiveSec=5min$" "$XD/systemd/user/${u%.service}-save.timer" && grep -q "^ExecStart=\"$R/scripts/ws\" sessions save$" "$XD/systemd/user/${u%.service}-save.service"'
  t "the PATH they get is without the folder of one session, each folder once, in order" '[ "$(grep -h "^Environment=" "$XD/systemd/user/"*.service | grep -c "\"PATH=$SY:/keep/one:/keep/two:")" = 2 ] && ! grep -rq rm-guard "$XD/systemd/user" && [ -z "$(sed -n "s/^Environment=\"PATH=\(.*\)\"/\1/p" "$XD/systemd/user/$u" | tr : "\n" | sort | uniq -d)" ]'
  t "the tmux server outlives the unit, and the PATH of now is passed" 'grep -q "^KillMode=process$" "$XD/systemd/user/$u" && grep -q "^OOMPolicy=continue$" "$XD/systemd/user/$u" && grep -q "^Environment=\"PATH=.*$SY" "$XD/systemd/user/$u"'
  t "they are enabled, and a PC that starts nothing before login is told the user's own command" 'grep -q "^--user enable ${u%.service}.timer ${u%.service}-save.timer$" "$TMP/systemctl.log" && echo "$o" | grep -q "sudo loginctl enable-linger"'
  t "ws sessions says it is set" 'PATH="$SY:$PATH" XDG_CONFIG_HOME=$XD WS_AUTOSTART=systemd "$WS" sessions | grep -q "起動時に開き直す: 設定済み"'
  PATH="$SY:$PATH" XDG_CONFIG_HOME=$XD WS_AUTOSTART=systemd "$WS" sessions autostart off >/dev/null 2>&1
  t "autostart off removes them" '[ -z "$(ls "$XD/systemd/user" 2>/dev/null)" ] && grep -q "^--user disable --now ${u%.service}-save.timer$" "$TMP/systemctl.log"'
  echo "0 3 * * * mine" > "$TMP/crontab"
  PATH="$SP" WS_AUTOSTART=cron "$WS" sessions autostart on >/dev/null 2>&1; PATH="$SP" WS_AUTOSTART=cron "$WS" sessions autostart on >/dev/null 2>&1
  t "with cron: a line at reboot and one every 5 minutes, once, beside the user's own" '[ "$(grep -c "# abw-sessions $R$" "$TMP/crontab")" -eq 2 ] && grep -q "^@reboot sleep 60; PATH=.* $R/scripts/ws sessions restore " "$TMP/crontab" && grep -q "^\*/5 \* \* \* \* PATH=.* $R/scripts/ws sessions save " "$TMP/crontab" && grep -q "^0 3 \* \* \* mine$" "$TMP/crontab"'
  t "nor does the crontab get the folder of one session" '! grep -q rm-guard "$TMP/crontab" && [ "$(grep -c "/keep/one:/keep/two" "$TMP/crontab")" = 2 ]'
  PATH="$SY:$PATH" WS_AUTOSTART=cron "$WS" sessions autostart off >/dev/null 2>&1
  t "and off takes only those out" '[ "$(cat "$TMP/crontab")" = "0 3 * * * mine" ]'
else
  echo "  skip tmux is not installed"
fi

echo "== job"
PATH="$NOGL" "$WS" new job example >/dev/null 2>&1; JW=$R/workspaces/2026-01-15_job; JB=$JW/.roles/common/plugins/job
jb() { (cd "$JW" && HOME=$TMP/jobhome PATH="$TMP/jobbin:$PATH" "$JB" "$@"); }
# an ssh that runs the script here, as the other PC (its home is jobhome); "down" cannot be reached
mkdir -p "$TMP/jobhome" "$TMP/jobbin"
printf '%s\n' '#!/bin/sh' 'while [ $# -gt 0 ]; do case $1 in -o) shift 2 ;; *) break ;; esac; done' '[ "$1" = down ] && exit 255' 'shift; exec "$@"' > "$TMP/jobbin/ssh"; chmod +x "$TMP/jobbin/ssh"
o=$(jb start one -- sh -c 'pwd; echo "it'"'"'s done"; exit 7'); o2=$(jb wait one --every 1); rc=$?
t "job: a failed job is told with its exit code and the end of its log" '[ $rc -eq 1 ] && echo "$o" | grep -q "^始めました: one" && echo "$o2" | grep -q "終了コード 7" && echo "$o2" | grep -q "it.s done" && grep -qx "$(cd "$JW" && pwd -P)" "$JW/work/tmp/jobs/one/log"'
jb start one -- true >/dev/null; jb wait one --every 1 >/dev/null
t "job: the log of the job of that name before is kept" 'grep -q "s done" "$JW/work/tmp/jobs/one/log.1"'
jb start two --on host-g -- sleep 300 >/dev/null; JD=$TMP/jobhome/.ws-jobs/2026-01-15_job/two; o=$(jb status two); rc=$?
t "job: on another PC, found again without naming it" '[ $rc -eq 0 ] && echo "$o" | grep -q "動いています: two" && echo "$o" | grep -q "host-g:" && [ -s "$JD/pid" ]'
o=$(jb start two -- true); jb wait two --every 1 >/dev/null; rc=$?
t "job: a start without --on is here, not where that name ran before" '[ $rc -eq 0 ] && echo "$o" | grep -q "two（この PC）" && [ ! -e "$JD/exit" ]'
rm -rf "$JW/work/tmp/jobs/two"
t "and from a PC where it was not started, with --on" '[ "$(jb status two >/dev/null; echo $?)" = 5 ] && jb status two --on host-g >/dev/null'
o=$(jb start two --on host-g -- true 2>&1); rc=$?
t "job: one that runs is not started twice" '[ $rc -eq 1 ] && echo "$o" | grep -q "動いています"'
touch -t 202001010000 "$JD/log"; o=$(jb wait two --on host-g --every 1); rc=$?
t "job: a job that stands still is told and left running" '[ $rc -eq 3 ] && echo "$o" | grep -q "変わっていません" && kill -0 "$(cat "$JD/pid")"'
kill -- "-$(cat "$JD/pid")" 2>/dev/null || kill "$(cat "$JD/pid")"; n=0
while kill -0 "$(cat "$JD/pid")" 2>/dev/null && [ $n -lt 25 ]; do sleep 0.2; n=$((n + 1)); done
o=$(jb wait two --on host-g --every 1); rc=$?
t "job: a job that was killed is told, not waited for" '[ $rc -eq 4 ] && echo "$o" | grep -q "終了コードを残さずに消えました"'
echo $$ > "$JD/pid"; jb status two --on host-g >/dev/null; rc=$?
t "job: another process with its number is not taken for it" '[ $rc -eq 4 ]'
o=$(WS_JOB_LOST=1 jb wait x --on down --every 1); rc=$?
t "job: a PC that cannot be reached ends the wait after a while" '[ $rc -eq 5 ] && echo "$o" | grep -q "down につながりません"'
t "the start of a session asks for the watches of the jobs written as running, and only then" '! "$ST" start "$JW" | grep -q "見張りだけを" && sed -i.bak "/ws:jobs/,/ws:next/s/^- なし/- train 3 \/ host-g \/ job wait two --on host-g \/ 2026-01-15 18:00/" "$JW/.ai/status.md" && "$ST" start "$JW" | grep -q "「動いている処理」に 1 件あります"'
rm -rf "$JW"; sed -i.bak "/^2026-01-15_job	/d" "$R/workspaces.txt"; rm -f "$R/workspaces.txt.bak"

echo "== what a work learns reaches the others"
"$WS" new loop example >/dev/null 2>&1
O=$R/workspaces/2026-01-15_loop
python3 -I - "$O/.ai/decisions.md" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding="utf-8").read()
i = s.index("\n", s.index("ws:unsorted")) + 1
open(p, "w", encoding="utf-8").write(s[:i] + "\n- one\n\n### about the tools\n- two\n\n```\n# a comment in an example\n```\n- three\n\n" + s[i:] + "\n- not this one\n")
PY
o=$("$WS" retro 2026-01-15_loop 2>/dev/null)
t "a heading or an example inside the unsorted entries does not end them" 'echo "$o" | grep -q "^未整理: 3 件$" && ! echo "$o" | grep -q "not this one"'
printf '2026-01-10T00:00:00Z\tok\t3\t0\t5\t3\tBash: npm test ¦ Bash: git push ¦ Bash: npm test\tdone\n2026-01-11T00:00:00Z\tok\t3\t0\t5\t0\t-\tdone\n' > "$O/.ai/runs.tsv"
o=$("$WS" retro 2>/dev/null)
t "ws retro shows what runs with nobody present were stopped from doing" 'echo "$o" | grep -A9 "^2026-01-15_loop$" | grep -q "^    Bash: npm test（2 回）$" && [ "$(echo "$o" | grep -c "（1 回）$")" = 1 ]'
mkdir -p "$R/roles/example/skills/shared-one"; printf -- '---\nname: shared-one\ndescription: d\n---\n\nbody\n' > "$R/roles/example/skills/shared-one/SKILL.md"
printf '| shared-one | d | roles/example/skills/shared-one |\n' >> "$R/roles/skills-catalog.md"
o=$("$WS" check 2>&1)
t "ws check says that a role's new skill has not reached a work" 'echo "$o" | grep -q "2026-01-15_loop: ロールのスキルが、作業に届いていません: shared-one"'
"$WS" link --all >/dev/null 2>&1; rc=$?; o=$("$WS" check 2>&1)
t "ws link --all brings it to every open work" '[ $rc = 0 ] && [ -f "$O/.claude/skills/shared-one/SKILL.md" ] && [ -f "$O/.agents/skills/shared-one/SKILL.md" ] && ! echo "$o" | grep -q "届いていません"'
t "ws check says nothing about instructions that fit" '! echo "$o" | grep -q "ロールの指示が長く"'
cp "$R/roles/example/instructions.md" "$TMP/ex.keep"; python3 -I -c 'print("あ" * 5000)' >> "$R/roles/example/instructions.md"
t "nor about those that fit in a further text" '! "$WS" check 2>&1 | grep -q "ロールの指示が長く"'
python3 -I -c 'print("あ" * 5000)' >> "$R/roles/example/instructions.md"
t "and names those too long to be told at the start of a session, once" '[ "$("$WS" check 2>&1 | grep -c "ロールの指示が長く.*\.roles/example/instructions.md（1[0-9]* 字）.*8,800 字")" = 1 ]'
cp "$TMP/ex.keep" "$R/roles/example/instructions.md"
rm -rf "$R/roles/example/skills/shared-one"; sed -i.bak '/^| shared-one /d' "$R/roles/skills-catalog.md"; rm -f "$R/roles/skills-catalog.md.bak"; "$WS" link --all >/dev/null 2>&1
sed -i.bak 's/^- 作業の種類:.*ws:kinds.*$/- 作業の種類：知識 <!-- ws:kinds -->/' "$O/AGENTS.md"; rm -f "$O/AGENTS.md.bak"
t "a kind after a full-width colon is read, whatever the locale" '(unset LANG LC_CTYPE; LC_ALL=C "$O/.roles/common/plugins/work-state" start "$O") | grep -q "^# 知識"'
printf '[init]\n\tdefaultBranch = main\n[user]\n\tuseConfigOnly = true\n' > "$TMP/noname"
o=$(unset GIT_AUTHOR_NAME GIT_AUTHOR_EMAIL GIT_COMMITTER_NAME GIT_COMMITTER_EMAIL EMAIL; GIT_CONFIG_GLOBAL=$TMP/noname "$WS" new noname example 2>&1); rc=$?
t "without a name for git, ws new says so and leaves nothing behind" '[ $rc -ne 0 ] && echo "$o" | grep -q "user.name" && [ ! -e "$R/workspaces/2026-01-15_noname" ]'
t "no variable stands right before a letter that is not ASCII (the bash of macOS takes it into the name)" 'python3 -I -c "import re,sys; sys.exit(any(re.search(r\"[\$][A-Za-z_][A-Za-z0-9_]*[^\\x00-\\x7f]\", open(f, encoding=\"utf-8\").read()) for f in sys.argv[1:]))" "$SRC/scripts/ws" "$SRC/roles/common/harness/hooklib.sh" $(find "$SRC/roles/common" -type f -perm -u+x)'
t "no sed takes \\t in a bracket for a tab (on macOS it is a backslash and a t)" '! grep -nE "sed[^|]*\[[^]]*\\\\t" "$SRC/scripts/ws" $(find "$SRC/roles/common" -type f -perm -u+x)'
( cd "$TMP" && rm -rf mg && git init -q mg && cd mg && mkdir roles && cp "$SRC/.gitattributes" . && printf 'a\n' > roles/skills-catalog.md && git add -A && git commit -qm base && git checkout -q -b env && printf 'env\n' >> roles/skills-catalog.md && git commit -qam env && git checkout -q main && printf 'up\n' >> roles/skills-catalog.md && git commit -qam up && git checkout -q env && git merge -q main -m m ) >/dev/null 2>&1
t "taking in abw's updates keeps the lines of both in the catalog" '[ "$(sort "$TMP/mg/roles/skills-catalog.md" | tr "\n" " ")" = "a env up " ]'

wait "$MEMORY_TESTS"; rc=$?
cat "$TMP/memory.out"
t "tests/memory.sh passes" '[ $rc -eq 0 ]'

echo "== syntax"
for f in "$SRC/scripts/ws" "$SRC"/roles/common/harness/claude/hook "$SRC"/roles/common/harness/claude/run "$SRC"/roles/common/harness/claude/link "$SRC"/roles/common/harness/codex/hook "$SRC"/roles/common/harness/codex/run "$SRC"/roles/common/harness/opencode/run "$SRC"/roles/common/harness/antigravity/hook "$SRC"/roles/common/harness/antigravity/link "$SRC"/roles/common/harness/hooklib.sh "$SRC"/roles/common/harness/opencode/link "$SRC"/roles/common/plugins/session-context "$SRC"/roles/common/plugins/redact "$SRC"/roles/common/plugins/split-save "$SRC"/roles/common/plugins/strip-attachments "$SRC"/roles/common/plugins/user-turns "$SRC"/roles/common/plugins/work-state "$SRC"/roles/common/plugins/job "$SRC"/roles/common/plugins/hooks/*.sh "$SRC/tests/run.sh"; do
  t "bash -n $(basename "$f")" 'bash -n "$f"'
done
t "JSON validity of settings.json" 'python3 -c "import json;json.load(open(\"$SRC/roles/common/harness/claude/files/.claude/settings.json\"));json.load(open(\"$SRC/.claude/settings.json\"))"'

echo
echo "passed: $PASS  failed: $FAIL"
[ $FAIL -eq 0 ]
