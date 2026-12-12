# Subagents in Rex panes

A pane subagent is a full `claude` session in its own Rex pane. The person can watch
it work, type to it, and see its permission prompts; an in-process subagent offers
none of that. The price is time and turns, not much money. On one benchmark (the same plan run
each way, one run each, so allow about 10% for noise), lean panes took about 20%
longer than in-process subagents (141 s against 117 s) and 34 turns against 25. They
read less new input (108k tokens against 153k) but re-read twice the cached input
(922k against 463k), which comes to about the same input cost. With `--full` the
same run cost about 40% more input than in-process.
Panes pay off when an agent may need to ask something or be watched.

Panes start lean by default: no skills or slash commands and no MCP servers
(CLAUDE.md, hooks and permissions still load). Pass `--full` to `spawn` when the
task needs a skill or an MCP server; `rex-agent config set lean off` turns lean off
for every spawn.

The `rex-agent` command does the plumbing; the session-start note and the /rex-agent:rex-agent command give its absolute path. Do not hand-write `rex split ... claude`:
the command installs the hooks that tell you when the subagent stopped, why, and
whether it is waiting on the person.

## Pane or in-process?

The mode (`rex-agent config get mode`) decides, and a request that says "in a pane" or
"natively" overrides it once.

| Mode | Use a pane for | Use the in-process Agent tool for |
|---|---|---|
| `auto` (default) | implementers, reviewers, long-running work, anything that may need to ask the person something | a quick lookup; a fan-out of more than three agents |
| `always` | every subagent | only when the person says "natively" |
| `off` | only when the person asks for a pane | everything else |

Two cases are always in-process, whatever the mode: you are a pane subagent yourself
(nested panes multiply and nobody can follow them), and you are not in Rex.

Say which you used and why, in one line. The person is paying for the difference.

## Steps

1. **Pick the model** and say it with a one-line reason. `--model` is required because
   an omitted model silently inherits the most expensive one. Follow the person's own
   tier rules if they have them.
2. **Write the brief to a file**, never under `/tmp` and never as a command-line
   argument. The brief describes only the work; `spawn` tells the subagent where its
   report goes.
3. **Spawn**: `rex-agent spawn --task <name> --model <tier> --brief <file> --cwd <folder>`.
   Tell the person the block id it prints, so they can find the pane.
4. **Wait**: `rex-agent wait <name> --timeout <seconds>`. Do not poll the pane or
   guess. Each `wait` returns the next thing that happened. `--timeout` (default 3600)
   must be shorter than the calling tool's own time limit, or the Bash call is cut off
   with `wait` still running: pick a `--timeout` under that limit, or run the `wait`
   in the background and read its output when it ends. `--rearm` skips events that
   already happened, so use it only to ignore what is already in the log.
   A long report costs your own context: when the agent's report is more than a
   short status, wait with `--head 12`, which prints the first 12 lines and the path
   of the rest, and read the file only if you need it.
5. **Act on the exit code** (below) and relay the report.
6. **Close**: `rex-agent close <name>`, from the folder you spawned from (it exits 1
   and says so when this project has no such task), unless the person is talking to that pane or
   asked to keep it. `close` also deletes the task's folder (brief, report, events), so
   read or relay the report first; use `close <name> --keep` when the report is still needed.

## `wait` exit codes

| Exit | Meaning | What to do |
|---|---|---|
| 0 | Report written; it is printed | Relay it, then close |
| 2 | It needs someone: it stopped without a report (usually a question) or it is on a permission prompt. The pane's last lines are printed | See "When it asks something" |
| 3 | Timed out, still working | Wait again |
| 4 | The session ended or the pane is gone | Read whatever report it left and say so |
| 5 | The session never started (login, a bad flag) | Show the person the printed pane |

`spawn` itself exits 6, without opening a pane, when the target folder is not trusted
by Claude Code: a session there would sit on the trust prompt. Tell the person the
folder and the fix the message names (`rex-agent trust <folder>`, which they should
ask for, or starting `claude` there once). Do not run `trust` on your own judgement.

## What to say

Use these formats word for word, filling only the bracketed parts.

- When spawning:

      Running it in a pane so you can watch (<model>: <one-line reason>). Pane: <block id>

- When a subagent asks something: the line `The subagent has a question for you:`,
  then the question as a blockquote, and nothing else in that reply. After the person
  answers, forward it and wait again.
- When it reports: one line with the status and the task name, then the report.

## When it asks something

The subagent's question is only visible in its pane, so the person will not see it
unless you put it in your own reply. Do that first, before waiting again, and say
they can answer in either pane.

- A plain question: forward their words with `rex-agent answer <name> <text>`.
- An option picker: ask the same options with AskUserQuestion, then
  `rex-agent pick <name> <n>`.
- A permission prompt: show it and let the person decide in the pane. Approving a
  tool on their behalf is not yours to do.

Then `wait` again. Do not choose for them: the reason the agent is in a pane is that
its questions go to a person.

## With another skill's dispatch template

Skills such as superpowers' subagent-driven-development give you a prompt template
written for the in-process Agent tool ("report back", "your final message is the
report"). Fill it into the brief as written, then append:

    ## How reporting works in this setup
    You are running in your own terminal pane. Write your report to the file your
    launch prompt named. If you have a question, ask it in your reply and stop without
    writing the report.

Spawn with `--report <the template's report file>` (an absolute path whose folder
exists) so the agent writes one report; `wait` prints that file. `close` and `clean`
never delete a report outside the task folder.

- **Fix rounds go back to the same pane.** Keep an implementer's pane open until its
  review is clean. Write the findings to a file and send one line naming it:
  `rex-agent answer <name> "Read <file> and fix it as it says."` A multi-line answer
  would be submitted at its first newline. The agent rewrites its report and the next
  `wait` returns it.
- **Parallel panes.** Spawn the first normally and chain the rest off it with
  `--split right --block <previous agent's block>`, so the person's own pane is split
  only once. Run one `wait` per task concurrently.
- **Names.** Name tasks after the role (`t3-impl`, `t3-review`) and close each once
  read. `rex-agent list` shows what is still open.
- **Project runs.** When the tasks are a project's issues, run
  `rex-agent guide project` and follow it: each implementer works in its issue's own worktree.

## Reference

- `rex-agent help` lists every command and flag. Extra `claude` flags go after `--`.
- By default task files live in `~/.rex-agent/<project>/<task>`, outside your repositories. The
  base folder is configurable and `REX_AGENT_DIR` is used exactly, so `rex-agent root` prints
  the real folder for the current project. Run every task command (`wait`, `answer`, `pick`,
  `status`, `list`, `close`) from the same project as the `spawn`: the task folder is found
  from the current folder. Each task folder holds `brief.md`, `report.md`
  (or `reportpath`, naming the file given to `--report`), `block` (the pane's id) and `events` (one line per start, prompt, stop, attention
  and end).
- `answer` first moves the task's `report.md` to `report.prev.md` (replacing an older
  one), so a fix round that stops without writing a new `report.md` makes `wait` exit
  2, not 0. Read `report.prev.md` if you need the earlier round.
- A task name can be reused once its pane is closed; its old report (and `report.prev.md`) is cleared.
- `rex-agent clean` deletes the folders of every task in this project whose pane is gone or
  whose session ended, and leaves tasks with an open pane; `clean --dry-run` only lists them.
- `/rex-agent:rex-agent auto|always|off` changes the mode; `/rex-agent:rex-agent setup` checks the install.
