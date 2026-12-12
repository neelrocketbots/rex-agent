---
description: Show or set how subagents run in Rex (auto, always, off)
argument-hint: '[auto|always|off]'
allowed-tools: Bash("${CLAUDE_PLUGIN_ROOT}/bin/rex-agent":*)
---

The person ran `/rex-agent:mode $ARGUMENTS`.

If the argument is empty, run `"${CLAUDE_PLUGIN_ROOT}/bin/rex-agent" config show --json` and tell the person the current mode and where it comes from (default, file or env) in one sentence.

Otherwise run `"${CLAUDE_PLUGIN_ROOT}/bin/rex-agent" config set mode $ARGUMENTS` and report the result. Say that the new mode applies to new sessions, and to this one after the next clear or compact. If the command rejects the value, show its message and the three valid modes.
