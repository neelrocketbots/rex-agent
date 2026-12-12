#!/bin/bash
. "$(dirname "$0")/lib.sh"
setup_env
trap teardown_env EXIT

HOOK="$REPO_ROOT/hooks/session-start"
ctx() { printf '%s' "$1" | jq -r '.hookSpecificOutput.additionalContext'; }

out="$(bash "$HOOK" 2>&1)"; rc=$?
check_eq "no REX_BLOCK: empty output" "" "$out"
check_eq "no REX_BLOCK: exit 0" 0 "$rc"

export REX_BLOCK=block:test
out="$(bash "$HOOK" 2>&1)"
check "default: valid json" jq -e . <<<"$out"
check_eq "default: event name" SessionStart "$(printf '%s' "$out" | jq -r .hookSpecificOutput.hookEventName)"
c="$(ctx "$out")"
check "default: mode auto" grep -q 'mode: auto' <<<"$c"
check "default: absolute CLI path" grep -qF "CLI: $REPO_ROOT/bin/rex-agent" <<<"$c"
check "default: mentions guide" grep -q 'guide' <<<"$c"
check "default: guide with absolute CLI path" grep -qF "$REPO_ROOT/bin/rex-agent guide" <<<"$c"
check "default: no rex-agent skill" bash -c '! grep -q "rex-agent skill" <<<"$1"' _ "$c"
check "default: guide project line" grep -qF 'guide project' <<<"$c"
check "default: run line" grep -qF '/rex-agent:rex-agent run' <<<"$c"

"$CLI" config set worktrees off >/dev/null 2>&1
out="$(bash "$HOOK")"
check "worktrees off: output is not empty" test -n "$out"
check "worktrees off: valid json" jq -e . <<<"$out"
check "worktrees off: context is not empty" test -n "$(ctx "$out")"
check "worktrees off: no guide project" bash -c '! grep -qF "guide project" <<<"$1"' _ "$(ctx "$out")"
check "worktrees off: no run line" bash -c '! grep -qF "/rex-agent:rex-agent run" <<<"$1"' _ "$(ctx "$out")"
"$CLI" config set worktrees on >/dev/null 2>&1

"$CLI" config set mode always >/dev/null 2>&1
ca="$(ctx "$(bash "$HOOK")")"
check "mode always" grep -q 'mode: always' <<<"$ca"
check "mode always: guide with absolute CLI path" grep -qF "$REPO_ROOT/bin/rex-agent guide" <<<"$ca"
check "mode always: no rex-agent skill" bash -c '! grep -q "rex-agent skill" <<<"$1"' _ "$ca"

"$CLI" config set mode off >/dev/null 2>&1
check_eq "mode off: empty output" "" "$(bash "$HOOK" 2>&1)"
check "child in mode off" grep -q 'Do not open panes' <<<"$(ctx "$(REX_AGENT_CHILD=1 bash "$HOOK")")"
"$CLI" config set mode auto >/dev/null 2>&1

# No jq on PATH
nojq="$TEST_DIR/nojq"; mkdir -p "$nojq"
for t in bash cat sed dirname; do ln -s "$(command -v $t)" "$nojq/$t"; done
out="$(PATH="$nojq" bash "$HOOK" 2>&1)"; rc=$?
check_eq "no jq: empty output" "" "$out"
check_eq "no jq: exit 0" 0 "$rc"

# Failing CLI, in a copy of the plugin
cp_root="$TEST_DIR/plugin-copy"; mkdir -p "$cp_root/bin" "$cp_root/hooks"
cp "$HOOK" "$cp_root/hooks/session-start"
printf '#!/bin/bash\nexit 1\n' > "$cp_root/bin/rex-agent"; chmod +x "$cp_root/bin/rex-agent"
out="$(bash "$cp_root/hooks/session-start" 2>&1)"; rc=$?
check_eq "failing CLI: empty output" "" "$out"
check_eq "failing CLI: exit 0" 0 "$rc"
