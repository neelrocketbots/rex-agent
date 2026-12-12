# Project runs: one worktree and one pane per issue

Subagent-driven development assumes every implementer works in the same checkout,
which is why it runs them one at a time. In a project run each task is one of the
project's issues and gets its own worktree and branch, so implementers cannot step
on each other, independent issues can run side by side, and each issue ends as its
own reviewable branch.

This applies to `/rex-agent:rex-agent run <plan>` and to any subagent-driven-development run from a project branch. It changes only *where* each implementer works and *when* it is dispatched.
Everything else stays as the plan-execution skill says: the ledger, the briefs, the
task review, the fix loop, the final review. Read that skill too, and use
`rex-agent guide` for the panes.

## Does it apply?

All four must hold, otherwise run the plan the ordinary way:

- `rex-agent config get worktrees` is `on`;
- you are in a Rex terminal;
- the current branch is a project branch (it starts with `flight/`, or with a prefix
  listed under `linear.projectBranchPrefixes` in `~/.config/rex-mods/config.json`;
  the default is `flight/`), or the person said this is a project run;
- the mode (`rex-agent config get mode`) is not `off`, or the person asked for a
  project run or for panes.

Read the settings once: `rex-agent config show --json` gives `parallel` (how many
implementers at once) and `afterReview` (`leave` or `draft-pr`).

## 1. Match tasks to issues, before any dispatch

Each task needs exactly one issue, because the issue names the worktree and branch.

- A task whose heading carries an issue ID (`### Task 3: SHOP-62 ...`) is matched.
- Otherwise match task titles to the project's open issues (`wt suggest --json`, or
  the Linear tools) and show the person the table to confirm. Guessing here puts
  work on the wrong issue's branch, which is tedious to undo once pushed.
- A task with no issue: stop and ask. Do not invent a name and do not create issues.

Write the confirmed table to the ledger.

## 2. Work out the order

A task that consumes something an earlier task produces (the plan's Interfaces
block) depends on that task. Everything else is independent.

| Task | Branches from | Dispatched |
|---|---|---|
| Independent | the project branch | as soon as a slot is free |
| One parent | the parent's branch | after the parent passes review |
| Two parents | the first parent's branch, with the second merged in | after both pass review; a merge conflict stops the run with a question |

The two-parent merge happens in the child's own worktree: create it with
`rex-agent worktree` from the first parent's branch, merge the second parent's branch
there, and only then dispatch the implementer.

Write the order to the ledger as a table: task, issue, depends on, base branch.

## 3. Per task

    rex-agent worktree <ISSUE> --base <branch> --json

prints the worktree's path and branch. It uses `wt create` when available (so the
repo's own setup applies) and plain git otherwise, and it reuses a worktree that
already exists. Record BASE with `git -C <path> rev-parse HEAD`.

A dependent task is based on a parent branch that is local and not pushed, and `wt`
may base the worktree on a remote ref instead. For those tasks call
`REX_AGENT_NO_WT=1 rex-agent worktree <ISSUE> --base <parent branch> --json`, which
uses plain git and so bases it on the local branch.

Then dispatch as the plan-execution skill says, with these differences:

- The implementer pane's `--cwd` is the worktree path, and so is "Work from:" in
  its brief. Name the pane after the issue (`shop-62-impl`).
- Every file path you hand over is absolute. The brief, the report file and the
  ledger stay in the project worktree's plan workspace (pass the report file as
  `rex-agent spawn --report <file>`); only the code lives in the
  issue worktree.
- The task reviewer, the review package and any fix round use the same worktree.
- Two implementers never share a worktree. One issue, one implementer.

## 4. Several at once

Run up to `parallel` implementers at the same time, one per worktree; reviewers do
not count toward that number. This is the one place a project run departs from
"never dispatch implementers in parallel", and it is safe only because each has its
own worktree and branch. Chain the panes as `rex-agent guide` describes, and
keep one `wait` per pane running.

Update the ledger each time a task changes state. With several in flight it is the
only reliable record of which issue is where.

### The task table

Show this table when the run starts and again each time a task changes state,
followed by one line per change:

    Task  Issue    Depends on  Base branch               State
    1     SHOP-41  -           flight/checkout-redesign  review clean
    2     SHOP-42  -           flight/checkout-redesign  fix round 1
    3     SHOP-43  Task 1      SHOP-41                   implementing

State is one of: waiting, implementing, in review, fix round N, review clean,
PR opened. A change line names the issue, what happened, the model and the pane, for
example "SHOP-43 started in its own worktree, branched from SHOP-41 (haiku: the task
is fully specified)."

## 5. When a task's review is clean

Close its panes, leave its worktree, and act on `afterReview`:

- `leave`: nothing more. Record the branch and head in the ledger.
- `draft-pr`: push the issue branch and open a draft pull request into the branch
  it was based on (the project branch, or its parent's branch), then record the PR
  URL in the ledger. The person chose this in setup, so it does not need asking
  again, but say each time that you pushed and give the URL. Follow the repo's PR
  conventions. For a dependent issue, use the person's stacked-PR tooling if they
  have a rule for it, otherwise a plain PR whose base is the parent's branch.

The run stops at draft PRs. Do not merge, rebase or retarget one, and do not change
issue status: those are the person's decisions.

## 6. Final review

There is no single branch holding everything, so make one, unpushed:

    git worktree add <repo>/.worktrees/_integration-<project> -b integration/<project> <project branch>

`<project>` is the project's name (for example `voice`), not its branch: a branch
such as `flight/voice` would put a slash in the folder name.

Merge each issue branch into it in dependency order, run the suite there, and give
the whole-branch reviewer that diff. Send each finding back to the issue that owns
the code. That issue's panes are already closed, so a fix is a new implementer pane
spawned in the owning issue's worktree, with the findings file as its brief. When the
fix is done:

- with `afterReview` `draft-pr`, push the fixed branch so the existing draft PR
  updates, and say so in your reply (branch, PR URL);
- merge the issue branch into the integration worktree again, and run the suite,
  before the re-review.

When the review is clean, remove the integration worktree and its branch; with
findings still open, leave it and tell the person where it is.

## Stop and ask, do not guess

Three situations stop the run, even though the plan-execution skill prefers rulings
to questions, because a wrong guess lands on a real issue's branch:

- a task has no issue;
- the task-to-issue table has not been confirmed;
- merging a second parent conflicts.

Ask in your own reply and carry on with the tasks that are not affected.
