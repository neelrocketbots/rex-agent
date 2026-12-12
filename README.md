# rex-agent

A Claude Code plugin that runs subagents as their own Claude Code sessions in Rex panes, so you can watch them work, answer their questions and steer them. For project runs it gives each issue its own worktree and can open a draft pull request when a task passes review.

## Requirements

- The Rex terminal, with the `rex` command on PATH
- `jq`, `git` and `claude`
- Optional: `wt` (worktree creation) and `gh` (draft pull requests)
- bash 3.2 or newer (the macOS default works)

## Install

```
/plugin marketplace add <path or repo>
/plugin install rex-agent@rex-agent
/rex-agent:setup
```

`/rex-agent:setup` checks prerequisites, asks for your settings, offers to remove an older hand-made install and can run a smoke test.

## Modes

Set with `/rex-agent:mode [auto|always|off]`. A new mode applies to new sessions, and to the current one after the next clear or compact. Saying "in a pane" or "natively" in a request overrides the mode for that request.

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
| `dir` | folder for task folders (never under `/tmp`) | `~/.local/state/rex-agent/tasks` |
| `worktrees` | `on`, `off` | `on` |
| `parallel` | `1`, `2`, `3` | `3` |
| `afterReview` | `leave`, `draft-pr` | `leave` |

## CLI

Run `bin/rex-agent help` for the full usage.

| Command | What it does |
| --- | --- |
| `spawn --task NAME --model TIER --brief FILE` | Start a subagent in a new pane |
| `wait NAME` | Wait for the next event: report, question, timeout or end |
| `answer NAME TEXT` | Type a reply into the pane and press Enter |
| `pick NAME N` | Choose option N in an open option picker |
| `status NAME` | Show a task's state |
| `list` | List tasks |
| `close NAME` | Close the pane |
| `config path\|get\|set\|show` | Read and write settings |
| `trusted DIR` | Is DIR (or a parent) trusted by Claude Code? Exit 0 yes, 1 no, 3 unknown |
| `trust DIR` | Mark DIR trusted in Claude Code's state file |
| `doctor [--json]` | Check dependencies, config and leftovers of the old setup |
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

When a session on a project branch (default prefix `flight/`) runs subagent-driven-development, the `project-run` skill adapts it:

1. Map each task to its issue once, before any dispatch, and confirm the table with you.
2. Work out the order: independent tasks branch from the project branch, dependent tasks wait for their parent.
3. Give each issue its own worktree at `<repo>/.worktrees/<ISSUE>`; the implementer and reviewers run in panes there.
4. Run up to `parallel` implementers at once, one per worktree.
5. After a clean review, `afterReview` decides: `draft-pr` pushes the branch and opens a draft PR, `leave` does nothing.
6. Merge the issue branches into a throwaway integration worktree for the final whole-branch review.

## How it differs from Rex's `rex` skill

Rex's built-in `rex` skill teaches Claude the `rex` commands: sessions, tabs, panes and terminal output. This plugin sits on top: it supervises Claude Code agents running in those panes, with briefs, reports, question relay and worktrees.

## Testing

```
bash tests/run.sh
```

The tests put a stub `rex` first on PATH; no real pane or model call is made.

## Licence

Apache-2.0. See `LICENSE`.
