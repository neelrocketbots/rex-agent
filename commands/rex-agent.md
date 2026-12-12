---
description: Rex pane subagents - status, mode, setup, a project run, or one task in a pane
argument-hint: '[status | auto|always|off | setup | run <plan> | <task>]'
allowed-tools: Bash("${CLAUDE_PLUGIN_ROOT}/bin/rex-agent":*), AskUserQuestion, Read
---

The CLI is `"${CLAUDE_PLUGIN_ROOT}/bin/rex-agent"` (called CLI below). The person's arguments are: $ARGUMENTS

Choose the case by the first word of the arguments.

## Nothing, or `status`

Run `CLI config show --json` and `CLI list`. Tell the person the mode and where it comes from (default, file or env) in one sentence, the other five settings (including `lean`) in one line, and the open panes (or that there are none). If `list` shows tasks that are `ended` or `pane-gone`, mention that `CLI clean` deletes their task folders (`CLI clean --dry-run` shows which).

## `auto`, `always` or `off`

Run `CLI config set mode <word>` and report the result. Say the new mode applies to new sessions, and to this one after the next clear or compact. If the command rejects the value, show its message.

## `setup`

Set up the rex-agent plugin. Follow these steps in order.

1. Run `CLI doctor --json`. If `rex` or `jq` is false, say what is missing and stop. If `inRex` is false, say setup can continue but the smoke test needs a Rex terminal.

2. Run `CLI config show --json` and ask with AskUserQuestion, one question each, showing the current value:
   - Mode: `auto` (recommended), `always`, `off`.
   - Do issues get their own worktrees: `on` (recommended), `off`.
   - How many issues run at once: 1, 2, 3.
   - After a task passes review: `leave` (recommended), or `draft-pr`, described as "pushes the branch and opens a draft pull request".

   - Lean panes: `on` (recommended), described as "panes start without skills, slash commands or MCP servers, which cuts their token use; `spawn --full` loads them for one task", or `off`.

   Then ask in plain text where task files go: they live in `<dir>/<project>/<task>`, outside the repositories, and `dir` defaults to `~/.rex-agent`. Offer the current `dir` as the default, or another absolute base folder. Write each answer with `CLI config set KEY VALUE` (keys: `mode`, `worktrees`, `parallel`, `afterReview`, `lean`, `dir`).

3. If `legacy` in the doctor output lists anything (a CLAUDE.md is listed only when its paragraph names the old skill and never mentions the plugin), show the change before you ask. Read each listed CLAUDE.md and print, per file, its path and the exact "Subagents in Rex panes" paragraph that would be removed (that paragraph only, as it stands in the file). Print the exact path of every skill folder and of the `binLink` symlink that would be removed. Then ask once, as a single yes/no question, whether to apply all of it. Only on yes:
   - delete that paragraph from each listed CLAUDE.md with Edit;
   - remove each listed skill folder;
   - remove the `binLink` symlink.

   The Edit and the removals are not pre-approved by this command, so the harness asks for permission on each; those prompts are expected. Show the person what each one is for and let them decide. Never do any of this without the yes.

4. If `inRex` is true, offer a smoke test. On yes: get the task folder with `CLI root`, write a brief file there saying "Write the single word ok to your report file." (that write is not pre-approved either, so it asks for permission like the removals), then run `CLI spawn --task setup-smoke --model haiku --brief FILE`, `CLI wait setup-smoke --timeout 120` and `CLI close setup-smoke`. Report pass or fail with the wait exit code (0 is a pass).

5. Finish with a three-line summary of the settings.

## `run <plan>`

The rest of the arguments is a plan file. If it is missing or does not exist, ask the person for it. Run `CLI guide` and `CLI guide project` and read both. Then execute the plan with superpowers:subagent-driven-development, following the project guide for where each implementer works. If that skill is not available, say so and stop.

## Anything else

The arguments are a task for one pane subagent. Run `CLI guide` and follow it: model and reason, brief file, spawn, wait, relay, close. Use a pane whatever the mode is, because the person asked for it by typing the command.
