---
description: Check prerequisites, choose the mode and options, and migrate an older hand-made install
allowed-tools: Bash("${CLAUDE_PLUGIN_ROOT}/bin/rex-agent":*), AskUserQuestion, Read
---

Set up the rex-agent plugin. The CLI is `"${CLAUDE_PLUGIN_ROOT}/bin/rex-agent"`. Follow these steps in order.

1. Run `"${CLAUDE_PLUGIN_ROOT}/bin/rex-agent" doctor --json`. If `rex` or `jq` is false, say what is missing and stop. If `inRex` is false, say setup can continue but the smoke test needs a Rex terminal.

2. Run `"${CLAUDE_PLUGIN_ROOT}/bin/rex-agent" config show --json` and ask with AskUserQuestion, one question each, showing the current value:
   - Mode: `auto` (recommended), `always`, `off`.
   - Do issues get their own worktrees: `on` (recommended), `off`.
   - How many issues run at once: 1, 2, 3.
   - After a task passes review: `leave` (recommended), or `draft-pr`, described as "pushes the branch and opens a draft pull request".

   Then ask in plain text where task folders go, offering the current `dir` as the default. Write each answer with `"${CLAUDE_PLUGIN_ROOT}/bin/rex-agent" config set KEY VALUE` (keys: `mode`, `worktrees`, `parallel`, `afterReview`, `dir`).

3. If `legacy` in the doctor output lists anything, show the change before you ask. Read each listed CLAUDE.md and print, per file, its path and the exact "Subagents in Rex panes" paragraph that would be removed (that paragraph only, as it stands in the file). Print the exact path of every skill folder and of the `binLink` symlink that would be removed. Then ask once, as a single yes/no question, whether to apply all of it. Only on yes:
   - delete that paragraph from each listed CLAUDE.md with Edit;
   - remove each listed skill folder;
   - remove the `binLink` symlink.

   The Edit and the removals are not pre-approved by this command, so the harness asks for permission on each; those prompts are expected. Show the person what each one is for and let them decide. Never do any of this without the yes.

4. If `inRex` is true, offer a smoke test. On yes: get the task folder with `config get dir`, write a brief file there saying "Write the single word ok to your report file.", then run `spawn --task setup-smoke --model haiku --brief FILE`, `wait setup-smoke --timeout 120` and `close setup-smoke` (all through the CLI above). Report pass or fail with the wait exit code (0 is a pass).

5. Finish with a three-line summary of the settings.
