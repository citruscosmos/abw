#!/usr/bin/env bash
# May this path be written from a session in the work? The reason on stderr and exit 1 when
# it may not.
#   guard-paths.sh --check <path>
# The work folder is WS_PROJECT_DIR (the current directory when it is not set). A harness's own
# side (roles/common/harness/<name>/hook) asks this before a file is written and answers the
# harness in its own form; work-files asks it before it moves or removes a file.
#
# input/ is add-only. A new file may be written there; a file that is already there may not be
# changed (whoever put it there). input/refs/ is shared role material and is never written.
# (output/ is tracked by git, so it is not locked.)
# .knowledge/ (the knowledge of the environment) is read in a work and written only in the
# retrospective, so that one page has one writer. .roles/ (the roles) likewise: what is learned
# in a work goes to decisions.md, and from there into a role.
# A session with nobody present (scripts/ws run sets WS_UNATTENDED=1) writes in the work folder
# and in the directories WS_UNATTENDED_WRITE names (one per line), and nowhere else; in the work
# it does not change what decides what a session may do or what runs by itself (the settings of
# the harnesses - what each roles/common/harness/<name>/harness.conf lists as kept -, git's own
# files, the commit hooks, the links to the roles, the record of runs).
#
# Without --check it is the hook that works made before the harness layer name in their
# .claude/settings.json: the call goes on to roles/common/harness/claude/hook.
here=$(cd -P "$(dirname "$0")" && pwd)
[ "${1:-}" = --check ] || exec "$here/../../harness/claude/hook" guard
file=${2:-}
[ -n "$file" ] || exit 0
proj=${WS_PROJECT_DIR:-${CLAUDE_PROJECT_DIR:-$(pwd)}}

norm() { # lexical normalization of an absolute path
  local p=$1 out="" seg
  local IFS=/
  set -f
  for seg in $p; do
    case $seg in
      ''|.) ;;
      ..) out=${out%/*} ;;
      *) out="$out/$seg" ;;
    esac
  done
  echo "${out:-/}"
}

phys() { # normalize, follow the file when it is a link, then resolve symlinks of the deepest existing directory
  local p rest="" base t n=0
  p=$(norm "$1")
  while [ -L "$p" ] && [ "$n" -lt 20 ]; do
    t=$(readlink "$p")
    case $t in /*) p=$(norm "$t") ;; *) p=$(norm "$(dirname "$p")/$t") ;; esac
    n=$((n + 1))
  done
  while [ ! -d "$p" ] && [ "$p" != "/" ]; do
    rest="/$(basename "$p")$rest"
    p=$(dirname "$p")
  done
  base=$(cd -P "$p" 2>/dev/null && pwd -P) || base=$p
  echo "${base%/}$rest"
}

case $file in /*) abs=$file ;; *) abs=$proj/$file ;; esac
labs=$(norm "$abs")      # lexical (symlinks such as input/refs/* kept)
lproj=$(norm "$proj")
abs=$(phys "$abs")
projp=$(phys "$proj")

deny() { echo "$1" >&2; exit 1; }

if [ -e "$lproj/.knowledge" ]; then
  know=$(phys "$lproj/.knowledge")
  for p in "$labs" "$abs"; do
    case $p in
      "$lproj"/.knowledge|"$lproj"/.knowledge/*|"$know"|"$know"/*)
        deny "環境の知識（.knowledge/）は、作業の中からは変更できません。直したいこと・足したいことは .ai/decisions.md の「未整理」に書いてください（振り返りで反映されます）。" ;;
    esac
  done
fi

if [ "${WS_UNATTENDED:-}" = 1 ]; then
  under() { case $2 in "$1"/*) printf '%s\n' "${2#"$1"/}" ;; esac; }   # base path -> the path from the base
  # what the harnesses keep in a work (their settings, plugins, skills), lower case, one per line
  hkept=$(cat "$here"/../../harness/*/harness.conf 2>/dev/null | sed -n 's/^kept=//p' | tr '[:upper:]' '[:lower:]')
  kept() { # path from the work folder -> 0 when it is not a session's to change
    local low k
    low="/$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]')/"
    case $low in
      /.git/*|*/.git/*|/.roles/*|/.knowledge/*|/.ai/runs.tsv/) return 0 ;;
      # what the check of secrets passes over, and which conversations are not saved
      /.gitleaksignore/|/.ai/sessions/.skip/) return 0 ;;
      */.gitattributes/|*/.gitmodules/|*/.pre-commit-config.yaml/|*/.husky/*) return 0 ;;
    esac
    while IFS= read -r k; do
      [ -n "$k" ] || continue
      case $low in "/$k/"*) return 0 ;; esac
    done <<EOF
$hkept
EOF
    return 1
  }
  why="無人のセッションでは、ここは変更できません"
  ask="変更が要るなら、.ai/status.md の「ユーザー待ち」に書いてください。"
  r=$(under "$projp" "$abs")
  if [ -z "$r" ]; then
    ok=""
    while IFS= read -r d; do
      [ -n "$d" ] || continue
      case $abs in "$d"/*) ok=1 ;; esac
    done <<EOF
${WS_UNATTENDED_WRITE:-}
EOF
    [ -n "$ok" ] || deny "${why}（作業フォルダの外。書けるのは、作業フォルダの中と、あらかじめ許された場所だけ）。$ask"
  fi
  for r in "$r" "$(under "$lproj" "$labs")"; do
    [ -n "$r" ] && kept "$r" && deny "${why}（ハーネスや git の設定、コミット時のフック、ロールへのリンク、無人実行の記録）。$ask"
  done
fi

in_input() { case $1 in "$2"/input|"$2"/input/*) return 0 ;; esac; return 1; }
if in_input "$labs" "$lproj" || in_input "$abs" "$projp"; then
  case $labs in
    "$lproj"/input/refs|"$lproj"/input/refs/*)
      deny "input/refs/ はロールの共有資料のため、ここからは変更できません。" ;;
  esac
  if [ -e "$labs" ] || [ -L "$labs" ] || [ -e "$abs" ] || [ -L "$abs" ]; then
    deny "input/ に置いたファイルは変更できません（新しいファイルの追加はできます）。加工するときは work/ にコピーしてください。"
  fi
fi

if [ -e "$lproj/.roles/common" ]; then
  roles=$(cd -P "$lproj/.roles/common/.." 2>/dev/null && pwd -P) || roles=$lproj/.roles
  for p in "$labs" "$abs"; do
    case $p in
      "$lproj"/.roles|"$lproj"/.roles/*|"$roles"|"$roles"/*)
        deny "ロール（.roles/）は、作業の中からは変更できません。直したいこと・足したいことは .ai/decisions.md の「未整理」に書いてください（振り返りで反映されます）。" ;;
    esac
  done
fi
exit 0
