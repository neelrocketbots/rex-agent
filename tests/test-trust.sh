#!/bin/bash
. "$(dirname "$0")/lib.sh"
setup_env
trap teardown_env EXIT
unset CLAUDE_CONFIG_DIR

P="$(cd "$TEST_DIR" && pwd -P)"
mkdir -p "$P/proj/sub" "$P/other"
STATE="$HOME/.claude.json"
trusts() { jq -n --arg p "$1" --argjson v "$2" '{numStartups: 7, projects: {($p): {hasTrustDialogAccepted: $v}}}'; }

# no state file
check_exit "no state file: unknown" 3 "$CLI" trusted "$P/proj"
check_eq "no state file: prints unknown" unknown "$("$CLI" trusted "$P/proj" 2>/dev/null)"

# parent trusted
trusts "$P/proj" true > "$STATE"
check_exit "parent trusted: exit 0" 0 "$CLI" trusted "$P/proj/sub"
check_eq "parent trusted: names the parent" "trusted ($P/proj)" "$("$CLI" trusted "$P/proj/sub" 2>/dev/null)"
check_exit "sibling not trusted" 1 "$CLI" trusted "$P/other"
check_eq "not trusted text" "not trusted" "$("$CLI" trusted "$P/other" 2>/dev/null)"

# explicit false
trusts "$P/proj/sub" false > "$STATE"
check_exit "false flag: exit 1" 1 "$CLI" trusted "$P/proj/sub"

# not JSON
echo 'not json' > "$STATE"
check_exit "not JSON: unknown" 3 "$CLI" trusted "$P/proj"

# CLAUDE_CONFIG_DIR
mkdir -p "$P/cfg"
trusts "$P/proj" true > "$P/cfg/.claude.json"
trusts "$P/other" true > "$STATE"
check_exit "config dir: file under it is read" 0 env CLAUDE_CONFIG_DIR="$P/cfg" "$CLI" trusted "$P/proj"
check_exit "config dir: HOME file ignored" 1 env CLAUDE_CONFIG_DIR="$P/cfg" "$CLI" trusted "$P/other"

# trust
cat > "$STATE" <<EOF
{"numStartups": 7, "projects": {"/elsewhere": {"hasTrustDialogAccepted": false, "x": 1}}}
EOF
"$CLI" trust "$P/proj" > "$TEST_DIR/out" 2>&1; rc=$?
check_eq "trust: exit 0" 0 "$rc"
check_eq "trust: message" "trusted $P/proj in $STATE" "$(cat "$TEST_DIR/out")"
check_exit "trust: then trusted" 0 "$CLI" trusted "$P/proj"
check_eq "trust: top-level key kept" 7 "$(jq -r .numStartups "$STATE")"
check_eq "trust: other project kept" '{"hasTrustDialogAccepted":false,"x":1}' "$(jq -c '.projects["/elsewhere"]' "$STATE")"
check "trust: valid JSON" jq -e . "$STATE"
check_eq "trust: mode 600" 600 "$(stat -f %Lp "$STATE" 2>/dev/null || stat -c %a "$STATE")"
check "trust: no temp file left" test -z "$(ls -A "$HOME" | grep -v '^\.claude\.json$' | grep -v '^\.config$')"

# a symlinked state file stays a symlink; the real file is the one rewritten
REAL="$P/real-state.json"
cat > "$REAL" <<EOF
{"numStartups": 9, "projects": {}}
EOF
chmod 644 "$REAL"
rm -f "$STATE"; ln -s "$REAL" "$STATE"
"$CLI" trust "$P/proj" > "$TEST_DIR/out" 2>&1; rc=$?
check_eq "symlinked state: exit 0" 0 "$rc"
check "symlinked state: still a symlink" test -L "$STATE"
check_eq "symlinked state: same target" "$REAL" "$(readlink "$STATE")"
check_eq "symlinked state: real file rewritten" true "$(jq --arg p "$P/proj" '.projects[$p].hasTrustDialogAccepted' "$REAL")"
check_eq "symlinked state: key kept" 9 "$(jq -r .numStartups "$REAL")"
check_exit "symlinked state: then trusted" 0 "$CLI" trusted "$P/proj"
check "symlinked state: no temp file beside the real file" test "$(ls "$P" | grep -c '^real-state.json\.')" = 0
check "symlinked state: no temp file beside the link" test "$(ls -A "$HOME" | grep -c '^\.claude\.json\.')" = 0
rm -f "$STATE" "$REAL"

# trust failures
rm -f "$STATE"
check_exit "trust: no state file exits 1" 1 "$CLI" trust "$P/proj"
check "trust: no state file creates none" test ! -e "$STATE"
printf 'not json' > "$STATE"
check_exit "trust: bad JSON exits 1" 1 "$CLI" trust "$P/proj"
check_eq "trust: bad JSON untouched" "not json" "$(cat "$STATE")"

# missing folder
check_exit "trusted: missing folder" 64 "$CLI" trusted "$P/nope"
check_exit "trust: missing folder" 64 "$CLI" trust "$P/nope"

# spawn
echo brief > "$TEST_DIR/brief.md"
export REX_AGENT_DIR="$TEST_DIR/tasks"
spawn() { "$CLI" spawn --task "t$RANDOM" --model sonnet --brief "$TEST_DIR/brief.md" --block block:stub-1 --cwd "$P/proj" "$@"; }
trusts "$P/other" true > "$STATE"
: > "$REX_STUB_LOG"
check_exit "spawn untrusted: exit 6" 6 spawn
check "spawn untrusted: no split" test -z "$(grep '^split' "$REX_STUB_LOG")"
check "spawn untrusted: names folder, file and fix" bash -c "'$CLI' spawn --task t1 --model sonnet --brief '$TEST_DIR/brief.md' --block block:stub-1 --cwd '$P/proj' 2>&1 | grep -q \"$P/proj.*$STATE.*rex-agent trust\""
check "spawn untrusted: no task folder" test ! -e "$REX_AGENT_DIR/t1"
: > "$REX_STUB_LOG"
check_exit "spawn --no-trust-check: exit 0" 0 spawn --no-trust-check
check "spawn --no-trust-check: reaches split" grep -q '^split' "$REX_STUB_LOG"
rm -f "$STATE"; : > "$REX_STUB_LOG"
check_exit "spawn unknown: exit 0" 0 spawn
check "spawn unknown: reaches split" grep -q '^split' "$REX_STUB_LOG"
trusts "$P/proj" true > "$STATE"; : > "$REX_STUB_LOG"
check_exit "spawn trusted: exit 0" 0 spawn
check "spawn trusted: reaches split" grep -q '^split' "$REX_STUB_LOG"

# doctor
out="$("$CLI" doctor --json)"
check "doctor: trust.file" test -n "$(echo "$out" | jq -r '.trust.file // empty')"
check_eq "doctor: trust.cwd is a boolean or null" true "$(echo "$out" | jq '.trust.cwd | (. == true or . == false or . == null)')"
check_eq "doctor: trust.cwd true when trusted" true "$(cd "$P/proj" && "$CLI" doctor --json | jq '.trust.cwd')"
check_eq "doctor: trust.cwd false when not" false "$(cd "$P/other" && "$CLI" doctor --json | jq '.trust.cwd')"
rm -f "$STATE"
check_eq "doctor: trust.cwd null when unknown" null "$(cd "$P/other" && "$CLI" doctor --json | jq -c '.trust.cwd')"
