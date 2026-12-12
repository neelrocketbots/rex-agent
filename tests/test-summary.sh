#!/bin/bash
. "$(dirname "$0")/lib.sh"
setup_env
trap teardown_env EXIT
cfg="$XDG_CONFIG_HOME/rex-agent/config.json"

# no tasks, default mode
out="$("$CLI" summary 2>&1)"
check_eq "summary: default auto sentence" "Pane subagents are on auto (the default): implementers, reviewers and long work
run in panes; quick lookups stay in-process." "$(printf '%s\n' "$out" | sed -n 1,2p)"
check "summary: settings line with ~ folder" grep -qE '^worktrees on · parallel 3 · afterReview leave · lean on · task files in ~/\.rex-agent$' <<<"$out"
check "summary: no tasks" grep -qxF 'No panes open.' <<<"$out"
check "summary: no clean hint without tasks" bash -c '! grep -q "rex-agent clean" <<<"$1"' _ "$out"
check "summary: switch line last" test "$(printf '%s\n' "$out" | tail -1)" = 'Switch with /rex-agent:rex-agent auto|always|off'

# modes and sources
mkdir -p "$(dirname "$cfg")"
echo '{"mode":"always"}' > "$cfg"
check_eq "summary: always, file" "Pane subagents are on always (set in the config file): every subagent runs in a pane." "$("$CLI" summary | sed -n 1p)"
echo '{"mode":"off"}' > "$cfg"
check_eq "summary: off, file" "Pane subagents are off (set in the config file): subagents run in-process unless you ask for a pane." "$("$CLI" summary | sed -n 1p)"
check_eq "summary: off, env" "Pane subagents are off (set by REX_AGENT_MODE): subagents run in-process unless you ask for a pane." "$(REX_AGENT_MODE=off "$CLI" summary | sed -n 1p)"
check_eq "summary: always, env" "Pane subagents are on always (set by REX_AGENT_MODE): every subagent runs in a pane." "$(REX_AGENT_MODE=always "$CLI" summary | sed -n 1p)"
check_eq "summary: auto, env" "Pane subagents are on auto (set by REX_AGENT_MODE): implementers, reviewers and long work" "$(REX_AGENT_MODE=auto "$CLI" summary | sed -n 1p)"
echo '{"mode":"auto"}' > "$cfg"
check_eq "summary: auto, file" "Pane subagents are on auto (set in the config file): implementers, reviewers and long work" "$("$CLI" summary | sed -n 1p)"
rm -f "$cfg"

# tasks: the rex stub shows only block:stub-1 as open
t="$TEST_DIR/tasks"; export REX_AGENT_DIR="$t"
mk() { mkdir -p "$t/$1"; echo b > "$t/$1/brief.md"; echo "$2" > "$t/$1/block"; printf 'T start\nT %s\n' "$3" > "$t/$1/events"; }
mk shop-42-impl block:stub-1 prompt
out="$("$CLI" summary)"
check "summary: header row" grep -qE '^Task +State +Pane$' <<<"$out"
check "summary: working row, short block id" grep -qE '^shop-42-impl +working +block:stub-1$' <<<"$out"
check "summary: no hint while all panes are open" bash -c '! grep -q "rex-agent clean" <<<"$1"' _ "$out"
mk a-review block:01a2688f-70cd-789b-8546-43f855973d72 stop
out="$("$CLI" summary)"
check "summary: long id cut to 8 characters" grep -qE '^a-review +pane-gone +block:…55973d72$' <<<"$out"
check "summary: columns align" test "$(printf '%s\n' "$out" | grep -E '^(Task|a-review|shop-42-impl) ' | awk '{print index($0,$2)}' | sort -u | wc -l | tr -d ' ')" = 1
check "summary: clean hint when a pane is gone" grep -qxF 'Run rex-agent clean to remove finished tasks.' <<<"$out"
check "summary: hint before the switch line" test "$(printf '%s\n' "$out" | tail -3 | head -1)" = 'Run rex-agent clean to remove finished tasks.'
check_exit "summary rejects arguments" 64 "$CLI" summary x
unset REX_AGENT_DIR
 <<<"$out"
check "summary: columns align" test "$(printf '%s\n' "$out" | grep -E '^(Task|a-review|shop-42-impl) ' | awk '{print index($0,$2)}' | sort -u | wc -l | tr -d ' ')" = 1
check "summary: clean hint when a pane is gone" grep -qxF 'Run rex-agent clean to remove finished tasks.' <<<"$out"
check "summary: hint before the switch line" test "$(printf '%s\n' "$out" | tail -3 | head -1)" = 'Run rex-agent clean to remove finished tasks.'
check_exit "summary rejects arguments" 64 "$CLI" summary x
unset REX_AGENT_DIR

# colour: only for a terminal, or when forced
esc="$(printf '\033')"
export REX_AGENT_DIR="$t"; mk col-1 block:stub-1 prompt
check "summary: no colour codes when piped" bash -c '! grep -q "$2" <<<"$1"' _ "$("$CLI" summary)" "$esc"
check "summary: REX_AGENT_COLOR=always colours the state" grep -q "$esc\[" <<<"$(REX_AGENT_COLOR=always "$CLI" summary)"
check "summary: columns keep their width with colour" grep -qE '^Task +State +Pane$' <<<"$(REX_AGENT_COLOR=always "$CLI" summary)"
