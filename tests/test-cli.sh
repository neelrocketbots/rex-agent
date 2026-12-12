#!/bin/bash
. "$(dirname "$0")/lib.sh"
setup_env
trap teardown_env EXIT

cfg="$XDG_CONFIG_HOME/rex-agent/config.json"
brief="$TEST_DIR/brief.md"; echo "do it" > "$brief"

check_eq "version prints 0.1.0" "0.1.0" "$("$CLI" version 2>&1)"

check_eq "config path" "$cfg" "$("$CLI" config path 2>&1)"
check_eq "default mode" auto "$("$CLI" config get mode 2>&1)"
check_eq "default dir" "$HOME/.local/state/rex-agent/tasks" "$("$CLI" config get dir 2>&1)"
check_eq "default worktrees" on "$("$CLI" config get worktrees 2>&1)"
check_eq "default parallel" 3 "$("$CLI" config get parallel 2>&1)"
check_eq "default afterReview" leave "$("$CLI" config get afterReview 2>&1)"

"$CLI" config set mode off >/dev/null 2>&1
check_eq "config set then get" off "$("$CLI" config get mode 2>&1)"
check "config file is valid json" jq -e . "$cfg"

check_eq "env overrides file" always "$(REX_AGENT_MODE=always "$CLI" config get mode 2>&1)"
check_eq "show --json reports env source" env "$(REX_AGENT_MODE=always "$CLI" config show --json | jq -r .mode.source)"
check_eq "show --json reports file source" file "$("$CLI" config show --json | jq -r .mode.source)"
check_eq "show --json reports default source" default "$("$CLI" config show --json | jq -r .parallel.source)"
check_eq "show --json has five keys" 5 "$("$CLI" config show --json | jq 'length')"

check_exit "bad mode value" 64 "$CLI" config set mode sometimes
check_exit "bad parallel value" 64 "$CLI" config set parallel 4
check_exit "unknown key set" 64 "$CLI" config set nope x
check_exit "unknown key get" 64 "$CLI" config get nope
check_exit "dir under /tmp" 64 "$CLI" config set dir /tmp/x
check_exit "dir under /private/tmp" 64 "$CLI" config set dir /private/tmp/x

mkdir -p "$(dirname "$cfg")"
echo "not json" > "$cfg"
check_eq "garbage file falls back to default" auto "$("$CLI" config get mode 2>&1)"
"$CLI" config set mode off >/dev/null 2>&1
check "set over garbage leaves valid json" jq -e . "$cfg"
rm -f "$cfg"

check "doctor --json is valid json" bash -c "'$CLI' doctor --json | jq -e ."
mkdir -p "$HOME/.claude" "$HOME/.claude2"
printf '### Subagents in Rex panes\n' > "$HOME/.claude/CLAUDE.md"
ln -s "$HOME/.claude/CLAUDE.md" "$HOME/.claude2/CLAUDE.md"
check_eq "doctor de-duplicates legacy CLAUDE.md" 1 "$("$CLI" doctor --json | jq '.legacy.claudeMd | length')"
mkdir -p "$HOME/.claude/skills/rex-agent"
check_eq "doctor finds legacy skill" 1 "$("$CLI" doctor --json | jq '.legacy.skill | length')"
check_eq "doctor binLink null" null "$("$CLI" doctor --json | jq -c '.legacy.binLink')"

check_exit "spawn rejects bad task name" 64 "$CLI" spawn --task 'bad name' --model haiku --brief "$brief"

export REX_BLOCK=block:stub-1
check_exit "spawn succeeds" 0 "$CLI" spawn --task t1 --model haiku --brief "$brief"
check "split gets REX_AGENT_CHILD" grep -q 'split.*--env REX_AGENT_CHILD=1' "$REX_STUB_LOG"
check "task folder under config dir" test -f "$("$CLI" config get dir)/t1/brief.md"
check_exit "second spawn of live task refused" 64 "$CLI" spawn --task t1 --model haiku --brief "$brief"

# doctor must still answer when jq is missing (it is the tool that reports that)
nojq_bin="$TEST_DIR/nojq-bin"; mkdir -p "$nojq_bin"
for tool in dirname basename readlink grep sed cat; do ln -sf "$(command -v $tool)" "$nojq_bin/$tool"; done
nojq() { PATH="$nojq_bin" "$CLI" doctor --json; }
check_exit "doctor without jq exits 0" 0 nojq
check_eq "doctor without jq reports jq false" false "$(nojq 2>/dev/null | jq -r .jq)"
check_eq "doctor without jq keeps shape" true "$(nojq 2>/dev/null | jq '(.config.path | type) == "string" and (.legacy.claudeMd | type) == "array" and (.legacy | has("binLink"))')"
