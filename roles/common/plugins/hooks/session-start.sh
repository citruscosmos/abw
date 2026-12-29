#!/usr/bin/env bash
# Kept for works made before the harness layer: their .claude/settings.json names this file.
# The hook itself is roles/common/harness/claude/hook.
exec "$(dirname "$0")/../../harness/claude/hook" start
