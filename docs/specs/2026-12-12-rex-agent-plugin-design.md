# rex-agent plugin: design

Date: 2026-12-12

## Intent

Turn the hand-made `rex-agent` skill and script into a Claude Code plugin that anyone
running Claude Code inside Rex can install, set up with one command, and switch off.

The use it is built for: a session in a project worktree (for example
`shop/.worktrees/checkout-redesign`, on
`flight/checkout-redesign`) runs superpowers'
subagent-driven-development, and every task is one of the project's issues,
implemented by a pane subagent in that issue's own worktree. Superpowers itself is
not changed; the plugin tells the controller where each implementer works.

Why: the current version lives in one person's `~/.claude` (a skill folder, a symlink
in `~/.local/bin` and a paragraph in the global CLAUDE.md), so it is on for every
session and cannot be shared. A benchmark on 2026-12-12 showed pane subagents give
the same results at about the same speed as in-process ones but cost 10-25% more
input tokens, so they should be used where watching, steering or question relay
matters, not everywhere.

## Goals

- One repo, `~/Dev/rex-agent`, that is both a plugin and its own marketplace.
- `/rex-agent:setup` checks prerequisites, sets the mode, migrates the old hand-made
  install and runs a smoke test.
- Three modes, default `auto`:
  - `auto`: panes for implementers, reviewers, long-running work and anything that may
    need to ask the person something; in-process for quick lookups and for fan-outs of
    more than three agents.
  - `always`: every subagent in a pane.
  - `off`: never, unless the person asks.
  - "in a pane" or "natively" in a request overrides the mode for that request.
- The rule reaches a session through a SessionStart hook, only when `REX_BLOCK` is
  set and the mode is not `off`. Nothing is needed in CLAUDE.md.
- **Project runs:** when subagent-driven-development runs from a project worktree,
  each task gets its issue's worktree (`<repo>/.worktrees/<ISSUE>`), its implementer
  and reviewers run in panes there, independent issues run in parallel (up to three),
  and a task that passes review is pushed and opened as a draft PR into the project
  branch.
- The CLI keeps its current behaviour and exit codes (spawn, wait, answer, pick,
  status, list, close).
- The skill is run through skill-creator: trigger evals for its description and at
  least three task evals (spawn-and-report, relay a question, fix round by file).

## Non-goals

- Blocking the in-process Agent tool with a PreToolUse hook. The mode is guidance.
- Support for multiplexers other than Rex (tmux, Herdr).
- Replacing or forking superpowers' subagent-driven-development, or changing the
  company `flight-dev` skill. The plugin is an adapter beside them.
- Creating Linear issues, changing issue status, or merging PRs.
- Publishing: no GitHub repo, push, release or Release Please in this work.
- Choosing model tiers. `--model` stays required at spawn; tier policy is the
  person's own (theirs is in CLAUDE.md).

## Anti-goals

- A session outside Rex, or with mode `off`, must get no injected text and no error.
- A pane subagent must never be told to open panes of its own.
- Two implementers must never work in the same worktree at the same time.
- Nothing is pushed and no PR is opened unless `afterReview` is `draft-pr`, which
  setup only sets when the person picks it.
- Setup must not edit CLAUDE.md, delete the old skill or change settings without
  showing the change and getting a yes.

## Constraints

- bash 3.2 (macOS default), `jq`, `rex`, `claude`. No other dependencies.
- Task folders are never under `/tmp` or `/private/tmp` (the script already refuses).
- The hook must be fast and must not fail a session start: any error exits 0 silently.

## Approaches

1. **Plugin with a hook-injected rule and a config file (picked).** The plugin carries
   the CLI, the skill, a SessionStart hook and two commands. The mode lives in a config
   file the hook reads. Portable, switchable, nothing in CLAUDE.md.
2. **Keep the skill plus a CLAUDE.md paragraph, add an environment switch.** Smallest
   change, but still not installable by anyone else and still always loaded.
3. **Enforce with a PreToolUse hook on the Agent tool.** Guarantees panes in `always`,
   but blocks legitimate in-process use and breaks skills that fan out. Could be added
   later as a strict option; not now.

For the project layer specifically:

1. **An adapter skill in this plugin (picked).** A second skill, `project-run`, read by
   the controller alongside subagent-driven-development. Small, and it survives
   superpowers updates.
2. **A forked subagent-driven-development.** Full control of scheduling, but it
   duplicates a skill that changes often.
3. **Changing flight-dev's parallel mode.** It is another team's plugin and the flow
   wanted here is plain superpowers.

## Layout

```
rex-agent/
  .claude-plugin/plugin.json        name rex-agent, version 0.1.0
  .claude-plugin/marketplace.json   marketplace rex-agent, one plugin, source "./"
  bin/rex-agent                     the CLI (moved from the skill's scripts/)
  skills/rex-agent/SKILL.md         how to spawn, wait, relay, fix-loop, parallel
  skills/project-run/SKILL.md       issues as tasks: worktree per issue, parallel, draft PRs
  hooks/hooks.json                  SessionStart (startup|clear|compact|resume)
  hooks/session-start               prints the rule for the current mode
  commands/setup.md                 /rex-agent:setup
  commands/mode.md                  /rex-agent:mode [auto|always|off]
  tests/run.sh                      shell tests with a stub rex on PATH
  docs/specs/                       this file
  README.md  LICENSE (Apache-2.0)
```

## Behaviour

**Config.** One JSON file shared by every Claude config directory:
`~/.config/rex-agent/config.json` (`$XDG_CONFIG_HOME` respected), with
`{"mode", "dir", "worktrees", "parallel", "afterReview"}`. Defaults when the file or a
key is missing: mode `auto`, dir `~/.local/state/rex-agent/tasks`, worktrees `on`,
parallel `3`, afterReview `leave` (the other value is `draft-pr`). `REX_AGENT_MODE` and `REX_AGENT_DIR` in the
environment override the file. `rex-agent config get|set KEY [VALUE]` reads and
writes it; the commands and the hook go through that, never through their own parsing.

**Hook.** `hooks/session-start`:
- exits silently unless `REX_BLOCK` is set;
- if `REX_AGENT_CHILD=1` (set by `spawn` in the pane's environment), prints one line:
  this session is a pane subagent, use the in-process Agent tool, open no panes;
- otherwise reads the mode; `off` prints nothing; `auto` and `always` print a rule of
  at most 8 lines naming the mode, when to use a pane, the `rex-agent` skill, and the
  absolute path of `bin/rex-agent`;
- output is `hookSpecificOutput.additionalContext` JSON.

**CLI.** As today, plus: `config` subcommand; `spawn` exports `REX_AGENT_CHILD=1`
into the pane; default task root comes from config; `rex-agent version`.

**/rex-agent:setup.** Runs `rex-agent doctor --json` (new: reports rex, jq, claude,
REX_BLOCK, config, and leftovers of the old install), then:
1. shows what is missing and stops if `rex` or `jq` is absent;
2. asks for the mode (auto recommended), the task folder root, whether issues get
   their own worktrees, how many run at once, and what happens after review
   (leave recommended; draft PR says plainly that it pushes);
3. if it finds the old install (a "Subagents in Rex panes" paragraph in a CLAUDE.md,
   `~/.claude/skills/rex-agent`, a `~/.local/bin/rex-agent` symlink), shows each and
   asks once whether to remove them;
4. offers a smoke test: spawn a Haiku pane that writes "ok", wait, close.

**Project runs (`project-run` skill).** Applies when the controller is about to run
subagent-driven-development, `worktrees` is `on`, and the session's branch is a
project branch: it starts with a prefix from rex-mods' `projectBranchPrefixes`
(default `flight/`), or the person says this is a project run.

1. *Map tasks to issues, once, before any dispatch.* A task names its issue in its
   heading (`### Task 3: SHOP-62 ...`). Where the plan has no IDs, match task titles
   to the project's open issues (`wt suggest --json`, or the Linear tools) and show
   the person the table to confirm. A task with no issue stops the run with a question.
2. *Work out the order.* A task that consumes something an earlier task produces (the
   plan's Interfaces block) depends on it. Independent tasks branch from the project
   branch. A dependent task waits until its parent has passed review, then branches
   from the parent's branch. With two parents it branches from the first and merges
   the second in before dispatch; a conflict there stops the run with a question.
3. *Per task.* `rex-agent worktree <ISSUE> --base <branch>` prints the worktree path
   (it runs `wt create <ISSUE> --base <branch> --no-agent --json`, or plain
   `git worktree add <repo>/.worktrees/<ISSUE>` when `wt` is absent; an existing
   worktree is reused). Record BASE there. The implementer pane is spawned with that
   path as its directory; the task reviewer and any fix rounds use the same worktree.
   The ledger, briefs and reports stay in the project worktree's SDD workspace.
4. *Concurrency.* Up to `parallel` implementers at once, one per worktree. This is the
   one place the adapter overrides subagent-driven-development ("never dispatch
   implementers in parallel"), and it says why: each has its own worktree and branch.
   Reviewers do not count toward the limit.
5. *After a clean review*, by `afterReview`: `draft-pr` pushes the issue branch and
   opens a draft PR into the branch it was based on (the project branch, or the
   parent issue's branch for a dependent task), with the PR URL written to the
   ledger; `leave` does nothing. The run stops at draft PRs: it never retargets,
   rebases or merges one.
   The pane is closed; the worktree stays.
6. *Final review.* The issue branches are merged, unpushed, into a throwaway
   integration worktree (`<repo>/.worktrees/_integration-<project>`), the suite runs
   there, and the whole-branch reviewer reads that diff. Each finding goes back to the
   issue that owns the code, as one fix round in that issue's worktree.

**/rex-agent:mode.** No argument: print the mode and where it came from. With an
argument: set it, and say it applies to new sessions (this session re-reads it at the
next compact or clear).

**Skill.** The current SKILL.md content, with paths changed to the plugin's CLI, the
mode section added, and measured facts kept short. Reviewed and evaluated with
skill-creator; its description is tuned so it triggers when a subagent is about to be
spawned in Rex and not otherwise.

**Tests.** `tests/run.sh` puts a stub `rex` first on PATH and checks: argument
guards, `/tmp` refusal, duplicate task, config get/set and environment override, the
hook's output in each of: no REX_BLOCK, off, auto, always, child; and
`rex-agent worktree` with a stub `wt`, without `wt`, and for an existing worktree.
A live project run is rehearsed in the throwaway repo `~/Dev/_scratch/rex-flow-test`
with made-up issue names and `afterReview: leave`, before it is used on real work. No real pane or
model call in the shell tests; the smoke test covers the live path.

## Install on this machine (after the build, each step confirmed)

- `claude plugin marketplace add ~/Dev/rex-agent` and install `rex-agent@rex-agent`
  for `~/.claude2` first; `~/.claude` and `~/.claude3` after it is proven.
- Run `/rex-agent:setup`, keep the task root `~/Dev/_scratch/rex-agents`, and set
  parallel `3` and afterReview `draft-pr` (the person's choices on 2026-12-12).

## Left to the builder

- Exact wording of the injected rule and of the README.
- Whether `bin/` is put on the Bash tool's PATH by Claude Code for an enabled plugin.
  Verify; if not, the hook's absolute path is how the skill finds the CLI.
- Internal structure of `tests/run.sh`.
- For a dependent issue's draft PR: whether to use `gh stack` (the person's rule for
  dependent PRs) or a plain PR whose base is the parent's branch. Verify that
  `gh stack` works across worktrees; fall back to the plain PR and say so.
- PR title and body format, following the repo's own conventions; no AI attribution.

## Calls made after the builder check (mine, not yet confirmed)

- A pane subagent gets its one-line "no panes" notice in every mode, `off` included.
- When the mode is `off` the hook prints nothing, so the skill finds the CLI through
  `${CLAUDE_PLUGIN_ROOT}/bin/rex-agent`, not through the hook's text.
- `REX_AGENT_CHILD=1` is passed with `rex split --env`; verify it arrives in the pane.
- skill-creator eval files live in `evals/` at the repo root.
- Paths: every brief and report path handed to a pane is absolute, so a pane's
  directory (the issue worktree) and its files (the project worktree's SDD workspace)
  are independent. The CLI's task folder keeps its copy of the brief, the events and
  the short status `report.md`; the full report goes where the brief says.
- A pane subagent never opens panes, in project runs too.
- No local-merge option in 0.1.0: `afterReview` is `leave` or `draft-pr` only.
- The three "stop with a question" cases in project runs (task with no issue, table
  not confirmed, two-parent merge conflict) deliberately override
  subagent-driven-development's no-stall rule. The controller asks in its own reply.
- `rex-agent worktree` reads `path` and `branch` from `wt create --json`. If `wt`
  cannot base a worktree on a local, unpushed parent branch, that case uses plain git.
- The integration worktree is made with plain git and removed by the controller once
  the final review is clean; with open findings it is left in place and named.
- Setup finds the old rule by its heading, "Subagents in Rex panes", in the CLAUDE.md
  of every `~/.claude*` directory, de-duplicated by real path.
- The rule is re-injected on clear and compact, on purpose.

## Revision 2026-12-12: one command, no skills

Decided by the person after the first build: skills that trigger on the model's own
judgement are the least predictable part, so there are none.

- **One slash command, `/rex-agent`**, with sub-actions:
  - no argument or `status`: the mode, where it came from, and the open panes;
  - `auto`, `always`, `off`: switch the mode;
  - `setup`: checks, options, migration of the old install, smoke test;
  - `run <plan>`: a project run of that plan (issue worktrees, panes, reviews, and
    draft PRs when configured);
  - anything else is taken as a task to run in a pane subagent.
- **The instructions live in the CLI.** `rex-agent guide` prints how to run and
  supervise a pane subagent; `rex-agent guide project` prints how a project run
  works. The text ships in `guide/panes.md` and `guide/project.md`, so it cannot
  drift from the CLI it describes. The command and the session-start note both
  point at it.
- **The session-start note stays** (unless the mode is `off`), now saying "run
  `<cli> guide` and follow it" in place of naming a skill.
- `skills/`, `commands/setup.md`, `commands/mode.md` and the skill-creator eval
  cases are removed. With no skill descriptions there is nothing for skill-creator
  to tune; the guide is checked by a live rehearsal instead.
- Open: whether a plugin command file named `rex-agent.md` is typed as `/rex-agent`
  or `/rex-agent:rex-agent`. Verify at install.

## Revision 2026-12-12: per-project task folders in one global place

Decided with the person: one global folder, not a folder inside each repository,
but with a subfolder per project so that task names from different projects and
sessions cannot clash.

- `dir` is the global base folder: an absolute path, default `~/.rex-agent`.
- The effective task root is `<dir>/<project-slug>`. Inside a git repository the
  slug is the main checkout root with every character that is not a letter or digit
  replaced by `-`, so every worktree of a project shares it. Outside a repository
  the slug is `_global`.
- `REX_AGENT_DIR`, when set, is the exact root, with no slug.
- `rex-agent root` prints the effective root for the current folder; every task
  command resolves it the same way.
- Nothing is written inside a repository and no ignore file is touched.
