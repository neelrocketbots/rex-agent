# rex-agent

[![CI](https://github.com/neelrocketbots/rex-agent/actions/workflows/ci.yml/badge.svg)](https://github.com/neelrocketbots/rex-agent/actions/workflows/ci.yml)

A Claude Code plugin that runs subagents as their own Claude Code sessions in Rex panes, so you can watch them work, answer their questions and steer them. For project runs it gives each issue its own worktree and can open a draft pull request when a task passes review.

## Requirements

Rex, jq and Claude Code, on macOS.

- The Rex terminal, with the `rex` command on PATH
- `jq`, `git` and `claude`
- Optional: `wt` (worktree creation) and `gh` (draft pull requests)
- bash 3.2 or newer (the macOS default works)

## Install

```
/plugin marketplace add neelrocketbots/rex-agent
/plugin install rex-agent@rex-agent
/rex-agent:rex-agent setup
```

To develop against a local checkout, add the marketplace by path instead:

```
/plugin marketplace add /path/to/rex-agent
/plugin install rex-agent@rex-agent
```

`/rex-agent:rex-agent setup` checks prerequisites, asks for your settings, offers to remove an older hand-made install and can run a smoke test. Before the single yes/no question about the old install it prints the exact paragraph it would remove from each `CLAUDE.md` and the exact path of each folder and symlink it would remove. Only the `rex-agent` CLI is pre-approved for the command, so the edit and the removals each get a permission prompt from Claude Code; those prompts are expected.

## The command

One slash command, `/rex-agent:rex-agent`, chosen by its first argument:

| You type | What happens |
| --- | --- |
| `/rex-agent:rex-agent` or `/rex-agent:rex-agent status` | Shows the mode and where it comes from, the other settings, and the open panes |
| `/rex-agent:rex-agent auto`, `always` or `off` | Sets the mode. It applies to new sessions, and to the current one after the next clear or compact |
| `/rex-agent:rex-agent setup` | Checks the install, asks for settings, migrates an old install, offers a smoke test |
| `/rex-agent:rex-agent run <plan>` | Runs a plan as a project run: subagent-driven-development with one worktree and one pane per issue |
| `/rex-agent:rex-agent <task>` | Runs the task as one pane subagent, whatever the mode is |

The instructions for Claude live in the CLI: `rex-agent guide` prints how to run and supervise a pane subagent, and `rex-agent guide project` prints how a project run works. Both ship in `guide/`, so they cannot drift from the CLI they describe. The session-start note and the command both point at them.

## Modes

Saying "in a pane" or "natively" in a request overrides the mode for that request.

| Mode | Behaviour |
| --- | --- |
| `auto` (default) | Panes for implementers, reviewers, long-running work and anything that may need to ask you something. In-process for quick lookups and for fan-outs of more than three agents. |
| `always` | Every subagent runs in a pane. |
| `off` | Never, unless you ask. |

The rule reaches a session through a SessionStart hook, only inside a Rex terminal and only when the mode is not `off`.

## Configuration

Settings live in `${XDG_CONFIG_HOME:-~/.config}/rex-agent/config.json`, shared by every Claude config directory. `REX_AGENT_MODE` and `REX_AGENT_DIR` in the environment override the file.

| Key | Values | Default |
| --- | --- | --- |
| `mode` | `auto`, `always`, `off` | `auto` |
| `dir` | absolute base folder for task files, no quote characters (never `/tmp` or `/private/tmp` or under them; `..` and doubled slashes are resolved first) | `~/.rex-agent` |
| `worktrees` | `on`, `off` | `on` |
| `parallel` | `1`, `2`, `3` | `3` |
| `afterReview` | `leave`, `draft-pr` | `leave` |

A value in the file or the environment that is not allowed (`parallel` "abc", `REX_AGENT_MODE=banana`) is ignored with a one-line warning on stderr and the default is used, so `config show --json` always answers. `spawn` still refuses a task folder under `/tmp`, a relative one or one with a quote character, before it creates anything.

## Where task files live

Task files live in `~/.rex-agent/<project>/<task>`, outside your repositories; nothing is written inside a repo. `<project>` is the main checkout root with every character that is not a letter or digit replaced by `-` (`/Users/me/Dev/shop` becomes `-Users-me-Dev-shop`), so every worktree of a project shares one folder; outside a repository it is `_global`. `dir` changes the base folder. `REX_AGENT_DIR` is the exact folder, with no project added. `rex-agent root` prints the folder for the current directory.

## CLI

Run `bin/rex-agent help` for the full usage.

| Command | What it does |
| --- | --- |
| `spawn --task NAME --model TIER --brief FILE` | Start a subagent in a new pane |
| `wait NAME [--timeout S]` | Wait for the next event: report, question, timeout or end. Keep `--timeout` (default 3600) under the calling tool's own time limit, or run it in the background; `--rearm` skips events that already happened |
| `answer NAME TEXT` | Type a reply into the pane and press Enter. First moves the task's `report.md` to `report.prev.md`, so a stop without a new report is read as a question (`wait` exit 2), not as the old report |
| `pick NAME N` | Choose option N in an open option picker |
| `status NAME` | Show a task's state |
| `list` | List tasks |
| `close NAME [--keep]` | Close the pane and delete the task's folder, so read or relay the report first; `--keep` leaves the folder |
| `clean [--dry-run]` | Delete the folders of tasks whose pane is gone or whose session ended; tasks with an open pane stay. `--dry-run` only lists them |
| `config path\|get\|set\|show` | Read and write settings |
| `trusted DIR` | Is DIR (or a parent) trusted by Claude Code? Exit 0 yes, 1 no, 3 unknown |
| `trust DIR` | Mark DIR trusted in Claude Code's state file; a symlinked state file is written through, so the link stays |
| `worktree ISSUE --base BRANCH` | Print the path of ISSUE's worktree, creating it if needed (`--base` may not start with `-`) |
| `guide [project]` | Print the pane-subagent guide, or the project-run guide |
| `root` | Print the task folder for the current project |
| `doctor [--json]` | Check dependencies, config and leftovers of the old setup; `legacy.binLink` appears only for a symlink into an old hand-made install |
| `version` | Print the version |

### Wait exit codes

| Code | Meaning |
| --- | --- |
| 0 | Report written |
| 2 | Needs you: it stopped without a report (usually a question), or waits on a permission prompt |
| 3 | Timed out, still working |
| 4 | The session ended or the pane is gone |
| 5 | The session never started (trust prompt, login, bad flag) |

## Trust prompt

A pane started in a folder Claude Code does not trust stops at the trust prompt. `spawn` checks first: it reads `$CLAUDE_CONFIG_DIR/.claude.json` (else `~/.claude.json`) and, when the pane's folder and its parents are not trusted, exits 6 without opening a pane. Fix it with `rex-agent trust DIR` or by starting `claude` in that folder once. If the state file is missing or unreadable the check is skipped; `--no-trust-check` skips it too. `doctor --json` reports the result for the current folder as `trust.cwd`.

## Project runs

`/rex-agent:rex-agent run <plan>`, or a session on a project branch that runs subagent-driven-development, follows `rex-agent guide project`. A project branch starts with `flight/` or with a prefix in `~/.config/rex-mods/config.json`, key `linear.projectBranchPrefixes`. The guide does not apply when the mode is `off`, unless you ask for a project run or for panes.

1. Map each task to its issue once, before any dispatch, and confirm the table with you.
2. Work out the order: independent tasks branch from the project branch, dependent tasks wait for their parent. A task with two parents is created from the first parent's branch and the second is merged in, in the child's worktree, before the implementer starts. Dependent tasks use `REX_AGENT_NO_WT=1 rex-agent worktree ...`, because basing a worktree on a local, unpushed parent branch needs plain git.
3. Give each issue its own worktree at `<repo>/.worktrees/<ISSUE>`; the implementer and reviewers run in panes there.
4. Run up to `parallel` implementers at once, one per worktree.
5. After a clean review, `afterReview` decides: `draft-pr` pushes the branch and opens a draft PR, `leave` does nothing.
6. Merge the issue branches into a throwaway integration worktree (named after the project, not its branch) for the final whole-branch review. A finding is fixed by a new implementer pane in the owning issue's worktree; with `draft-pr` the fixed branch is pushed so the draft PR updates, and the branch is merged into the integration worktree again before the re-review.

## How it differs from Rex's `rex` skill

Rex's built-in `rex` skill teaches Claude the `rex` commands: sessions, tabs, panes and terminal output. This plugin sits on top: it supervises Claude Code agents running in those panes, with briefs, reports, question relay and worktrees.

## Testing

```
bash tests/run.sh
```

The tests put a stub `rex` first on PATH; no real pane or model call is made. `run.sh` fails when a test file exits non-zero or prints no checks. Test folders live under `.worktrees/_bench/`, never `/tmp`.

## Licence

Apache-2.0. See `LICENSE`.
