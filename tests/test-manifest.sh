#!/bin/bash
. "$(dirname "$0")/lib.sh"

pj="$REPO_ROOT/.claude-plugin/plugin.json"
mj="$REPO_ROOT/.claude-plugin/marketplace.json"

check "plugin.json parses" jq -e . "$pj"
check "marketplace.json parses" jq -e . "$mj"
check_eq "plugin name" rex-agent "$(jq -r .name "$pj" 2>/dev/null)"
check_eq "plugin version" 0.1.0 "$(jq -r .version "$pj" 2>/dev/null)"
check_eq "marketplace first plugin source" ./ "$(jq -r '.plugins[0].source' "$mj" 2>/dev/null)"

for c in setup mode; do
  f="$REPO_ROOT/commands/$c.md"
  check "commands/$c.md exists" test -f "$f"
  check_eq "commands/$c.md starts with ---" "---" "$(head -n 1 "$f" 2>/dev/null)"
  check_exit "commands/$c.md has no home path" 1 grep -q '/Users/' "$f"
done

check_eq "versions agree: plugin.json, marketplace.json and the CLI" "$(jq -r .version "$pj")" "$(jq -r '.plugins[0].version' "$mj")"
check_eq "versions agree: the CLI prints the plugin.json version" "$(jq -r .version "$pj")" "$("$CLI" version)"

check_exit "setup.md does not pre-approve Edit or bare Bash" 1 grep -Eq '^allowed-tools:.*(Edit|Bash,|Bash$)' "$REPO_ROOT/commands/setup.md"
check "setup.md allows only the CLI, AskUserQuestion and Read" grep -q '^allowed-tools: Bash("${CLAUDE_PLUGIN_ROOT}/bin/rex-agent":\*), AskUserQuestion, Read$' "$REPO_ROOT/commands/setup.md"
check "project-run gate names the mode" grep -q 'config get mode' "$REPO_ROOT/skills/project-run/SKILL.md"
check "rex-agent skill mentions report.prev.md" grep -q 'report.prev.md' "$REPO_ROOT/skills/rex-agent/SKILL.md"
check "help mentions report.prev.md" bash -c "'$CLI' help | grep -q report.prev.md"

check "LICENSE is Apache" grep -q 'Apache License' "$REPO_ROOT/LICENSE"
check "README mentions setup command" grep -q '/rex-agent:setup' "$REPO_ROOT/README.md"
