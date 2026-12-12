# rex-agent Plugin Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Package the hand-made rex-agent script and skill as a Claude Code plugin with modes, setup, a session-start hook and an issue-worktree helper.

**Architecture:** One repo that is both plugin and marketplace. `bin/rex-agent` (bash) is the only executable; the hook and the commands call it for every config read or write. Tests are plain bash scripts run against stub `rex`, `wt` and `claude` executables on PATH, with HOME and XDG_CONFIG_HOME pointed at a temp folder inside the repo's `.worktrees/_bench/`.

**Tech Stack:** bash 3.2, jq, git. No other dependencies.

**Spec:** `docs/specs/2026-12-12-rex-agent-plugin-design.md`

## Global Constraints

- bash 3.2 compatible: no associative arrays, no `mapfile`, no `${var,,}`, no `&>>`.
- Dependencies: `jq`, `git`, `rex`, `claude`; `wt` and `gh` are optional.
- Never write, run or create task folders under `/tmp` or `/private/tmp`. Test temp folders go in `<repo>/.worktrees/_bench/<name>/`.
- Usage errors exit 64 with a one-line message on stderr.
- Commits are GPG-signed (plain `git commit`), Conventional Commits subject of 50 characters or fewer, no AI attribution lines.
- Existing behaviour and exit codes of spawn, wait, answer, pick, status, list and close do not change (wait: 0 report, 2 needs you, 3 timeout, 4 ended, 5 never started).

## Review Focus

- A config file that is missing, empty or not valid JSON: every command behaves as if all defaults apply, and `config set` repairs it (Task 1).
- `config set dir` with a path under `/tmp` or `/private/tmp` is refused (Task 1).
- The hook with `jq` missing, or with the CLI failing: no output, exit 0 (Task 3).
- `worktree` when the worktree folder already exists: reused, nothing created, same path printed (Task 2).
- An issue name with a slash, a space or a leading dash: usage error, nothing created (Task 2).

---

### Task 1: CLI in the repo, config, doctor, version

**Files:**
- Create: `bin/rex-agent` (start from `~/.claude/skills/rex-agent/scripts/rex-agent`, copied as is, then changed)
- Create: `tests/run.sh`, `tests/lib.sh`, `tests/test-cli.sh`, `tests/stubs/rex`, `tests/stubs/claude`

**Interfaces:**
- Consumes: nothing.
- Produces:
  - `tests/run.sh`: runs every `tests/test-*.sh`, prints one `ok` or `not ok` line per check and a final `N passed, M failed`; exits 1 if any failed.
  - `tests/lib.sh`: `setup_env` (makes `.worktrees/_bench/test-$$/`, exports HOME and XDG_CONFIG_HOME inside it, puts `tests/stubs` first on PATH, unsets REX_AGENT_MODE, REX_AGENT_DIR, REX_AGENT_CHILD), `check NAME CMD...` (ok when CMD exits 0), `check_eq NAME EXPECTED ACTUAL`, `check_exit NAME CODE CMD...`, `teardown_env`.
  - `tests/stubs/rex`: appends its arguments, one call per line, to `$REX_STUB_LOG`; for `split` prints `{"block_ids":["block:stub-1"]}`; for `block ls` prints `{"blocks":[{"block_id":"block:stub-1"}]}`; exits 0.
  - `rex-agent config path` prints `${XDG_CONFIG_HOME:-$HOME/.config}/rex-agent/config.json`.
  - `rex-agent config get KEY` prints the effective value. Keys, defaults and allowed values: `mode` auto (auto, always, off); `dir` `$HOME/.local/state/rex-agent/tasks`; `worktrees` on (on, off); `parallel` 3 (1, 2, 3); `afterReview` leave (leave, draft-pr). `REX_AGENT_MODE` and `REX_AGENT_DIR` override the file.
  - `rex-agent config show --json` prints `{"mode":{"value":"auto","source":"default"},...}` for all five keys; source is `env`, `file` or `default`.
  - `rex-agent config set KEY VALUE` validates, creates the folder, writes the file, prints `KEY = VALUE`.
  - `rex-agent version` prints `0.1.0`.
  - `rex-agent doctor --json` prints `{"version","rex","jq","claude","wt","gh"` (booleans: on PATH)`,"inRex"` (REX_BLOCK set)`,"config":{"path","exists"},"legacy":{"claudeMd":[...],"skill":[...],"binLink":PATH or null}}`; always exits 0. `legacy.claudeMd` lists each `$HOME/.claude*/CLAUDE.md` containing the text `Subagents in Rex panes`, de-duplicated by real path; `legacy.skill` lists each `$HOME/.claude*/skills/rex-agent` folder, de-duplicated by real path; `binLink` is `$HOME/.local/bin/rex-agent` when that is a symlink.

- [ ] **Step 1: Copy the script to `bin/rex-agent`, make it executable, and write the test harness** (`tests/lib.sh`, `tests/run.sh`, the two stubs).
- [ ] **Step 2: Write the failing tests** in `tests/test-cli.sh`, one `check` each:
  - `version` prints `0.1.0`
  - `config get` returns each of the five defaults when no file exists
  - `config set mode off` then `config get mode` gives `off`; the file is valid JSON
  - `REX_AGENT_MODE=always` overrides a file value of `off`; `config show --json` reports source `env`
  - `config set mode sometimes`, `config set parallel 4`, `config set nope x`, `config get nope` each exit 64
  - `config set dir /tmp/x` and `config set dir /private/tmp/x` exit 64
  - a config file containing `not json`: `config get mode` gives `auto`, and `config set mode off` leaves valid JSON
  - `doctor --json` is valid JSON; with a fake `$HOME/.claude/CLAUDE.md` containing the heading and `$HOME/.claude2/CLAUDE.md` symlinked to it, `legacy.claudeMd` has length 1
  - `spawn --task 'bad name' --model haiku --brief FILE` exits 64
  - with REX_BLOCK set and the stub `rex`: `spawn --task t1 --model haiku --brief FILE` exits 0, the stub log's `split` line contains `--env REX_AGENT_CHILD=1`, and the task folder is under `config get dir`
  - a second `spawn --task t1` while its pane is listed by the stub is refused (non-zero)
- [ ] **Step 3: Run `bash tests/run.sh`.** Expected: the new checks fail.
- [ ] **Step 4: Implement.** In `spawn`, pass `--env REX_AGENT_CHILD=1` to `rex split` next to the existing `--env CLAUDE_CONFIG_DIR`; the default task root becomes `config get dir` (REX_AGENT_DIR still wins). Update the header comment and `help` for the new subcommands.
- [ ] **Step 5: Run `bash tests/run.sh`.** Expected: all pass, 0 failed.
- [ ] **Step 6: Commit** with subject `feat: add cli with config, doctor and tests`.

### Task 2: `rex-agent worktree`

**Files:**
- Modify: `bin/rex-agent` (add the `worktree` subcommand and its help line only)
- Create: `tests/test-worktree.sh`, `tests/stubs/wt`

**Interfaces:**
- Consumes: `tests/lib.sh` and `tests/run.sh` from Task 1.
- Produces: `rex-agent worktree ISSUE --base BRANCH [--repo PATH] [--json]`. Prints the worktree's absolute path; with `--json`, `{"path","branch","base","created","via"}` where `via` is `wt` or `git`. ISSUE must match `^[A-Za-z0-9][A-Za-z0-9._-]*$`, otherwise exit 64. `--base` is required.

Behaviour:
- When `wt` is on PATH and `REX_AGENT_NO_WT` is unset: run `wt create ISSUE --base BRANCH --no-agent --json` with `--repo PATH` when given, and read `path`, `branch`, `base`, `created` from its JSON. If `wt` exits non-zero or prints no `path`, write one line to stderr and fall through to git.
- git: the repo root is the first entry of `git worktree list --porcelain` (run in `--repo` or the current folder). The path is `<root>/.worktrees/ISSUE`. If that folder is already a worktree: reuse it, `created` false. Else if a local branch ISSUE exists: `git worktree add <path> ISSUE`. Else: `git worktree add -b ISSUE <path> BRANCH`.
- Not in a git repository: exit 1 with a message.

- [ ] **Step 1: Write `tests/stubs/wt`**: for `create` it prints `{"path":"$WT_STUB_PATH","branch":"stub-branch","base":"main","created":true}` and appends its arguments to `$WT_STUB_LOG`; it exits `${WT_STUB_EXIT:-0}`.
- [ ] **Step 2: Write the failing tests** in `tests/test-worktree.sh` (each makes a fresh git repo under the test's bench folder with one commit on `main`):
  - with the stub `wt`: prints `$WT_STUB_PATH`; the stub log contains `create X-1 --base main --no-agent --json`; `--json` has `"via":"wt"`
  - `WT_STUB_EXIT=1`: falls back to git, the folder `.worktrees/X-1` exists on branch `X-1`, `--json` has `"via":"git"`
  - `REX_AGENT_NO_WT=1`: git path; `created` true the first time and false the second, same path both times
  - a local branch `X-2` that already exists is checked out, not recreated
  - `--base` naming a local-only branch works (create `parent`, commit on it, `worktree X-3 --base parent`: `git -C <path> merge-base --is-ancestor parent HEAD` succeeds)
  - ISSUE `a/b`, `"a b"`, `-x`, and a missing `--base` each exit 64 and create nothing
  - outside a git repository: exit 1
- [ ] **Step 3: Run `bash tests/run.sh`.** Expected: the new checks fail.
- [ ] **Step 4: Implement the subcommand.**
- [ ] **Step 5: Run `bash tests/run.sh`.** Expected: all pass.
- [ ] **Step 6: Commit** with subject `feat: add worktree subcommand`.

### Task 3: Session-start hook

**Files:**
- Create: `hooks/hooks.json`, `hooks/session-start`, `tests/test-hook.sh`

**Interfaces:**
- Consumes: `rex-agent config get mode` and `config get worktrees` from Task 1; `tests/lib.sh`.
- Produces: a SessionStart hook. `hooks/hooks.json` registers `"${CLAUDE_PLUGIN_ROOT}/hooks/session-start"` as a `command` hook with matcher `startup|clear|compact|resume`. The script finds the plugin root from its own path (`${0%/*}/..`), so tests run it directly.

Behaviour of `hooks/session-start`:
- `REX_BLOCK` unset or empty: no output, exit 0.
- `jq` not on PATH, or `bin/rex-agent` missing or failing: no output, exit 0. The script never exits non-zero.
- `REX_AGENT_CHILD=1`: the child text, in every mode.
- mode `off`: no output.
- mode `auto` or `always`: the rule text for that mode, with `{CLI}` replaced by the absolute path of `bin/rex-agent`, and the project line appended only when `worktrees` is `on`.
- Output, when there is any, is exactly one JSON object: `{"hookSpecificOutput":{"hookEventName":"SessionStart","additionalContext":TEXT}}`, built with `jq -n --arg`.

Texts (verbatim):

```text
[child]
You are a subagent running in a Rex pane (rex-agent plugin). Do not open panes and do not run rex-agent spawn. If you need a subagent yourself, use the in-process Agent tool.

[auto]
Rex pane subagents (rex-agent plugin, mode: auto). You are in a Rex terminal. When you are about to spawn a subagent, run it as its own claude session in a Rex pane, following the rex-agent skill, if it is an implementer, a reviewer, long-running work, or anything that may need to ask the person a question. Use the in-process Agent tool for a quick lookup and for a fan-out of more than three agents. Say which you used and why. "In a pane" or "natively" in the person's request overrides this for that request. CLI: {CLI}

[always]
Rex pane subagents (rex-agent plugin, mode: always). You are in a Rex terminal. Run every subagent as its own claude session in a Rex pane, following the rex-agent skill, unless the person says "natively" in the request. Say that you did. CLI: {CLI}

[project line]
Before running subagent-driven-development from a project branch, read the rex-agent:project-run skill: each task's implementer works in its issue's own worktree.
```

- [ ] **Step 1: Write the failing tests** in `tests/test-hook.sh`:
  - no REX_BLOCK: output is empty, exit 0
  - REX_BLOCK set, default config: output is valid JSON, `.hookSpecificOutput.hookEventName` is `SessionStart`, the context contains `mode: auto`, the absolute CLI path, and `project-run`
  - `config set worktrees off`: the context has no `project-run`
  - `config set mode always`: the context contains `mode: always`
  - `config set mode off`: output is empty
  - `REX_AGENT_CHILD=1` with mode `off`: the context contains `Do not open panes`
  - PATH without `jq` (a PATH holding only a folder with symlinks to `bash`, `cat`, `sed` and `dirname`): output is empty, exit 0
  - `bin/rex-agent` replaced, in a copy of the plugin under the bench folder, by a script that exits 1: output is empty, exit 0
- [ ] **Step 2: Run `bash tests/run.sh`.** Expected: the new checks fail.
- [ ] **Step 3: Implement `hooks/hooks.json` and `hooks/session-start`** (executable).
- [ ] **Step 4: Run `bash tests/run.sh`.** Expected: all pass.
- [ ] **Step 5: Commit** with subject `feat: add session-start hook for modes`.

### Task 4: Plugin manifest, commands, README, licence

**Files:**
- Create: `.claude-plugin/plugin.json`, `.claude-plugin/marketplace.json`, `commands/setup.md`, `commands/mode.md`, `README.md`, `LICENSE`, `tests/test-manifest.sh`

**Interfaces:**
- Consumes: the CLI subcommands of Task 1 (`config get|set|show`, `doctor --json`) by name; `tests/lib.sh`.
- Produces: an installable plugin `rex-agent` in a marketplace `rex-agent`.

Contents:
- `plugin.json`: `name` rex-agent, `version` 0.1.0, `description` "Run Claude Code subagents as their own sessions in Rex panes: watch them, answer their questions, one worktree per issue.", `license` Apache-2.0, `keywords` ["rex", "subagents", "worktrees"]. No author email.
- `marketplace.json`: `name` rex-agent, `owner` {"name": "rex-agent"}, `plugins` [{"name": "rex-agent", "source": "./", "description": same, "version": "0.1.0"}].
- `LICENSE`: copy `~/Dev/rex-mods/LICENSE` (Apache-2.0) unchanged.
- `commands/mode.md`: frontmatter `description: Show or set how subagents run in Rex (auto, always, off)`, `argument-hint: '[auto|always|off]'`, `allowed-tools: Bash("${CLAUDE_PLUGIN_ROOT}/bin/rex-agent":*)`. Body: with no argument run `"${CLAUDE_PLUGIN_ROOT}/bin/rex-agent" config show --json` and tell the person the mode and its source in one sentence; with an argument run `config set mode $ARGUMENTS`, report the result, and say it applies to new sessions and to this one after the next clear or compact.
- `commands/setup.md`: frontmatter `description: Check prerequisites, choose the mode and options, and migrate an older hand-made install`, `allowed-tools: Bash, AskUserQuestion, Read, Edit`. Body, as numbered steps:
  1. Run `"${CLAUDE_PLUGIN_ROOT}/bin/rex-agent" doctor --json`. If `rex` or `jq` is false, say what is missing and stop. If `inRex` is false, say setup can continue but the smoke test needs a Rex terminal.
  2. Ask with AskUserQuestion, one question each, showing the current value from `config show --json`: mode (auto recommended, always, off); issues get their own worktrees (on recommended, off); how many issues run at once (1, 2, 3); after a task passes review (leave recommended; draft PR, described as "pushes the branch and opens a draft pull request"). Then ask in plain text where task folders go, offering the current `dir`. Write each answer with `config set`.
  3. If `legacy` lists anything, show each item and ask once whether to remove them. Only on yes: delete the "Subagents in Rex panes" paragraph from each listed CLAUDE.md with Edit (that paragraph only), remove each listed skill folder, and remove the symlink. Never do this without the yes.
  4. Offer a smoke test (needs `inRex`): write a brief saying "Write the single word ok to your report file." under `config get dir`, `spawn --task setup-smoke --model haiku --brief FILE`, `wait setup-smoke --timeout 120`, `close setup-smoke`, and report pass or fail with the wait exit code.
  5. Finish with a three-line summary of the settings.
- `README.md`: what it is (two sentences), requirements, install (`/plugin marketplace add <path or repo>`, `/plugin install rex-agent@rex-agent`, `/rex-agent:setup`), the three modes as a table, the five config keys as a table with defaults, the CLI commands as a table, the wait exit codes, how project runs work (six short steps from the spec), how it differs from Rex's built-in `rex` skill (that skill teaches the `rex` commands; this plugin supervises agents in panes), testing (`bash tests/run.sh`), licence. Sentence-case headings, no emoji.

- [ ] **Step 1: Write the failing tests** in `tests/test-manifest.sh`: both JSON files parse with `jq`; `plugin.json` name is `rex-agent` and version `0.1.0`; the marketplace's first plugin has source `./`; `commands/setup.md` and `commands/mode.md` exist and start with `---`; neither command file contains a home-directory path (`/Users/`); `LICENSE` contains `Apache License`; `README.md` mentions `/rex-agent:setup`.
- [ ] **Step 2: Run `bash tests/run.sh`.** Expected: the new checks fail.
- [ ] **Step 3: Write the files.**
- [ ] **Step 4: Run `bash tests/run.sh`.** Expected: all pass.
- [ ] **Step 5: Commit** with subject `feat: add plugin manifest, commands and readme`.

### Task 7: Trust check before spawning

Added 2026-12-12 at the person's request: a pane started in a folder Claude Code does not trust stops at the trust prompt.

**Files:**
- Modify: `bin/rex-agent` (new `trusted` and `trust` subcommands, a pre-check in `spawn`, one field in `doctor`, help lines)
- Create: `tests/test-trust.sh`
- Modify: `README.md` (CLI table rows for `trusted` and `trust`, and a short "Trust prompt" section)

**Interfaces:**
- Consumes: the CLI and test harness from Tasks 1-2.
- Produces:
  - The state file is `$CLAUDE_CONFIG_DIR/.claude.json` when `CLAUDE_CONFIG_DIR` is set, else `$HOME/.claude.json`. A folder is trusted when `.projects[P].hasTrustDialogAccepted` is `true` for P equal to the folder's physical absolute path (`cd DIR && pwd -P`) or any parent of it.
  - `rex-agent trusted DIR`: exit 0 and print `trusted (PATH)` naming the folder that carries the flag; exit 1 and print `not trusted`; exit 3 and print `unknown` when the state file is missing, unreadable, not JSON, or `jq` is absent. A DIR that does not exist: exit 64.
  - `rex-agent trust DIR`: sets the flag for DIR's physical path, keeping every other key of the file, by writing a temp file beside it and renaming it over the original with mode 600. Prints `trusted DIR in FILE`. Exit 1 when the state file does not exist ("start claude once first") or is not valid JSON; the file is then left untouched. Exit 64 when DIR does not exist.
  - `spawn`: before `rex split`, checks the pane's directory (`--cwd`, else the current folder). On `not trusted` it exits 6 without creating a pane, with one stderr line naming the folder, the state file and the fix (`rex-agent trust DIR`, or start claude there once). `unknown` and `trusted` continue. `--no-trust-check` skips the check.
  - `doctor --json` gains `"trust":{"file":PATH,"cwd":true|false|null}` (null for unknown), in both the jq and the no-jq path.

- [ ] **Step 1: Write the failing tests** in `tests/test-trust.sh` (state files are written under the test's HOME):
  - no state file: `trusted .` exits 3
  - a state file trusting the parent of DIR: `trusted DIR` exits 0 and names the parent
  - a state file with `hasTrustDialogAccepted: false` for DIR and nothing for its parents: exits 1
  - `CLAUDE_CONFIG_DIR` set: the file under it is read, not `$HOME/.claude.json`
  - `trust DIR`: afterwards `trusted DIR` exits 0, an unrelated top-level key and an unrelated project entry in the file are unchanged, and the file is valid JSON
  - `trust DIR` with no state file exits 1 and creates no file; with a file containing `not json` exits 1 and leaves the bytes unchanged
  - `trusted` and `trust` on a missing folder exit 64
  - `spawn` into an untrusted `--cwd` exits 6 and the stub `rex` log has no `split` line; with `--no-trust-check` it reaches `split`; with no state file it reaches `split`
  - `doctor --json` has `.trust.file` and a `.trust.cwd` that is true, false or null
- [ ] **Step 2: Run `bash tests/run.sh`.** Expected: the new checks fail.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run `bash tests/run.sh`.** Expected: all pass. The existing spawn tests must still pass (their HOME has no state file, so the check is `unknown`).
- [ ] **Step 5: Commit** with subject `feat: check folder trust before spawning`.

### Task 5: Skills, with skill-creator (controller, not delegated)

**Files:**
- Create: `skills/rex-agent/SKILL.md`, `skills/project-run/SKILL.md`, `evals/`

Port the existing SKILL.md to the plugin CLI and add the mode section; write `project-run` from the spec's six steps; evaluate both with skill-creator (trigger evals and three task evals) and record the results in `evals/`.

### Task 6: Install, set up, rehearse (controller, each step confirmed by the person)

Install into `~/.claude2`, run `/rex-agent:setup`, then rehearse a project run in `~/Dev/_scratch/rex-flow-test` with made-up issue names and `afterReview` `leave`.
