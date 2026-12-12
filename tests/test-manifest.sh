#!/bin/bash
. "$(dirname "$0")/lib.sh"

pj="$REPO_ROOT/.claude-plugin/plugin.json"
mj="$REPO_ROOT/.claude-plugin/marketplace.json"

check "plugin.json parses" jq -e . "$pj"
check "marketplace.json parses" jq -e . "$mj"
check_eq "plugin name" rex-agent "$(jq -r .name "$pj" 2>/dev/null)"
check_eq "plugin version" 0.2.0 "$(jq -r .version "$pj" 2>/dev/null)"
check_eq "marketplace first plugin source" ./ "$(jq -r '.plugins[0].source' "$mj" 2>/dev/null)"

f="$REPO_ROOT/commands/rex-agent.md"
check "commands/rex-agent.md exists" test -f "$f"
check_eq "commands/rex-agent.md starts with ---" "---" "$(head -n 1 "$f" 2>/dev/null)"
check "commands/rex-agent.md has a description" grep -q '^description:' "$f"
check "commands/rex-agent.md allows only the CLI, AskUserQuestion and Read" grep -q '^allowed-tools: Bash("${CLAUDE_PLUGIN_ROOT}/bin/rex-agent":\*), AskUserQuestion, Read$' "$f"
check_exit "commands/rex-agent.md does not pre-approve Edit or bare Bash" 1 grep -Eq '^allowed-tools:.*(Edit|Bash,|Bash$)' "$f"
for w in status setup run "guide project"; do
  check "commands/rex-agent.md mentions $w" grep -qF "$w" "$f"
done
check_exit "commands/rex-agent.md has no home path" 1 grep -q '/Users/' "$f"
for gone in commands/setup.md commands/mode.md skills evals; do
  check "$gone is gone" test ! -e "$REPO_ROOT/$gone"
done
for g in panes project; do check "guide/$g.md exists" test -s "$REPO_ROOT/guide/$g.md"; done

check_eq "versions agree: plugin.json, marketplace.json and the CLI" "$(jq -r .version "$pj")" "$(jq -r '.plugins[0].version' "$mj")"
check_eq "versions agree: the CLI prints the plugin.json version" "$(jq -r .version "$pj")" "$("$CLI" version)"

check "project guide gate names the mode" grep -q 'config get mode' "$REPO_ROOT/guide/project.md"
check "panes guide mentions report.prev.md" grep -q 'report.prev.md' "$REPO_ROOT/guide/panes.md"
check "help mentions report.prev.md" bash -c "'$CLI' help | grep -q report.prev.md"
check "panes guide mentions --full and --report" bash -c "grep -qF -e '--full' '$REPO_ROOT/guide/panes.md' && grep -qF -e '--report' '$REPO_ROOT/guide/panes.md'"
check "panes guide no longer claims 10-25% more input" bash -c "! grep -q '10-25%' '$REPO_ROOT/guide/panes.md'"
check "help mentions lean" bash -c "'$CLI' help | grep -q lean"
check "README settings table lists lean" grep -q '^| `lean`' "$REPO_ROOT/README.md"
check "panes guide has What to say" grep -q '^## What to say' "$REPO_ROOT/guide/panes.md"
check "panes guide has the spawn line format" grep -qF 'Running it in a pane so you can watch (' "$REPO_ROOT/guide/panes.md"
check "project guide has the task table" grep -q '^### The task table' "$REPO_ROOT/guide/project.md"
check "project guide table header" grep -qF 'Task  Issue    Depends on  Base branch               State' "$REPO_ROOT/guide/project.md"
check "status case runs CLI summary" grep -qF 'CLI summary' "$REPO_ROOT/commands/rex-agent.md"
check "help mentions summary" bash -c "'$CLI' help | grep -q 'rex-agent summary'"
check "help mentions guide" bash -c "'$CLI' help | grep -q 'rex-agent guide'"

check "LICENSE is Apache" grep -q 'Apache License' "$REPO_ROOT/LICENSE"
check "README mentions /rex-agent:rex-agent setup" grep -qF '/rex-agent:rex-agent setup' "$REPO_ROOT/README.md"
check "README mentions rex-agent guide" grep -qF 'rex-agent guide' "$REPO_ROOT/README.md"
ci="$REPO_ROOT/.github/workflows/ci.yml"
check "CI workflow exists" test -f "$ci"
check "CI workflow names the job tests" grep -qE '^    name: tests$' "$ci"
check "README has the CI badge" grep -qF 'actions/workflows/ci.yml/badge.svg' "$REPO_ROOT/README.md"
