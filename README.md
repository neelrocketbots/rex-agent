# rex-agent

[![CI](https://github.com/neelrocketbots/rex-agent/actions/workflows/ci.yml/badge.svg)](https://github.com/neelrocketbots/rex-agent/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/neelrocketbots/rex-agent)](https://github.com/neelrocketbots/rex-agent/releases)
[![License](https://img.shields.io/github/license/neelrocketbots/rex-agent)](LICENSE)

A Claude Code plugin that runs subagents as their own Claude Code sessions in [Rex](https://www.superlogical.com/rex) panes, so you can watch them work, answer their questions and steer them. On a project branch, each issue gets its own worktree and pane.

![Three subagents, each in its own pane](docs/images/panes.png)

<sub>The images on this page are text captured from real runs in a demo repo and re-rendered, with paths shortened.</sub>

## Install

Needs Rex, Claude Code, `jq` and `git`, on macOS. `wt` and `gh` are optional (worktree setup and draft pull requests).

```
/plugin marketplace add neelrocketbots/rex-agent
/plugin install rex-agent@rex-agent
/rex-agent:rex-agent setup
```

`setup` checks the prerequisites, asks for your settings and can run a smoke test.

## Use

Inside a Rex terminal the plugin tells each session when a subagent belongs in a pane, so most of the time you just ask for a subagent. There is one slash command for everything else:

| You type | What happens |
| --- | --- |
| `/rex-agent:rex-agent` | Shows the mode, the settings and the open panes |
| `/rex-agent:rex-agent auto\|always\|off` | Switches the mode |
| `/rex-agent:rex-agent setup` | Checks the install and asks for settings |
| `/rex-agent:rex-agent run <plan>` | Runs a plan as a project run |
| `/rex-agent:rex-agent <task>` | Runs one task in a pane |

When a pane subagent asks something, the question comes back to your main session and your answer is passed on. You can also type straight into its pane.

![The commands the main session runs when a subagent asks something, and the subagent's pane](docs/images/question.png)

## Modes

| Mode | Behaviour |
| --- | --- |
| `auto` (default) | Panes for implementers, reviewers, long work and anything that may ask you something. In-process for quick lookups and fan-outs of more than three. |
| `always` | Every subagent runs in a pane. |
| `off` | Never, unless you ask. |

"In a pane" or "natively" in a request overrides the mode for that request.

![rex-agent summary in a terminal](docs/images/status.png)

`/rex-agent:rex-agent` shows the same block inside Claude, without the colours.

## Project runs

`/rex-agent:rex-agent run <plan>`, or subagent-driven development started from a project branch (`flight/…` by default), runs each task as one issue:

- each issue gets its own worktree at `<repo>/.worktrees/<ISSUE>`, with its implementer and reviewers in panes there;
- independent issues run side by side, up to `parallel` at once; a dependent issue waits for its parent and branches from it;
- after a clean review the branch is left alone, or pushed with a draft pull request (`afterReview`);
- the final review runs on a throwaway branch that merges all the issue branches. Nothing is merged for you.

The session shows this table when the run starts and each time a task changes state:

```
Task  Issue    Depends on  Base branch               State
1     SHOP-41  -           flight/checkout-redesign  review clean
2     SHOP-42  -           flight/checkout-redesign  fix round 1
3     SHOP-43  Task 1      SHOP-41                   implementing
```

## Settings

Stored in `~/.config/rex-agent/config.json`; change them with `setup` or `rex-agent config set KEY VALUE`.

| Key | Values | Default |
| --- | --- | --- |
| `mode` | `auto`, `always`, `off` | `auto` |
| `worktrees` | `on`, `off` | `on` |
| `parallel` | `1`, `2`, `3` | `3` |
| `afterReview` | `leave`, `draft-pr` | `leave` |
| `lean` | `on`, `off`: panes start without skills, slash commands or MCP servers (`spawn --full` loads them) | `on` |
| `dir` | base folder for task files | `~/.rex-agent` |

Task files (brief, report, event log) live in `~/.rex-agent/<project>/<task>`, outside your repositories, and are deleted when a task's pane is closed.

## CLI

Claude drives the `rex-agent` CLI for you; `rex-agent help` lists every command. The ones worth knowing:

| Command | What it does |
| --- | --- |
| `rex-agent list` | Tasks in the current project and their state |
| `rex-agent summary` | The settings and open tasks, as `/rex-agent:rex-agent status` shows them |
| `rex-agent close NAME` | Close a task's pane and delete its files (`--keep` keeps them) |
| `rex-agent clean` | Delete the files of tasks whose pane is gone |
| `rex-agent trust DIR` | Mark a folder trusted, so a pane started there does not stop at Claude Code's trust prompt |
| `rex-agent doctor` | Check the install |
| `rex-agent guide`, `rex-agent guide project` | The instructions Claude follows |

## Development

```
bash tests/run.sh
```

The tests use a stub `rex`, so they open no panes and make no model calls.

## Licence

Apache-2.0. See `LICENSE`.
