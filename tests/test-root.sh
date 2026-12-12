#!/bin/bash
. "$(dirname "$0")/lib.sh"
setup_env
trap teardown_env EXIT

mkrepo() {  # fresh repo with one commit on main; prints its path
  local r="$TEST_DIR/$1"
  mkdir -p "$r"
  git -C "$r" init -q -b main
  git -C "$r" -c user.name=t -c user.email=t@t commit -q --allow-empty -m init
  echo "$r"
}
real="$(cd "$TEST_DIR" && pwd -P)"
brief="$TEST_DIR/brief.md"; echo "do it" > "$brief"
base="$HOME/.rex-agent"
slug() { printf '%s' "$1" | sed 's/[^A-Za-z0-9]/-/g'; }

# the bench sits inside the plugin's own repo, so outside-a-repo tests stop git at the bench
plain="$TEST_DIR/plain"; mkdir -p "$plain"
check_eq "outside a repo: root is <base>/_global" "$base/_global" "$(cd "$plain" && GIT_CEILING_DIRECTORIES="$real" "$CLI" root 2>&1)"

export GIT_CEILING_DIRECTORIES="$real"
ra="$(mkrepo ra)"; ra="$(cd "$ra" && pwd -P)"
check_eq "in a repo: root is <base>/<slug>" "$base/$(slug "$ra")" "$(cd "$ra" && "$CLI" root 2>&1)"
mkdir -p "$ra/sub/deep"
check_eq "in a subfolder: same root" "$base/$(slug "$ra")" "$(cd "$ra/sub/deep" && "$CLI" root 2>&1)"
git -C "$ra" worktree add -q "$TEST_DIR/ra-wt1" -b wt1 2>/dev/null
check_eq "in a linked worktree: same root" "$base/$(slug "$ra")" "$(cd "$TEST_DIR/ra-wt1" && "$CLI" root 2>&1)"

check_eq "REX_AGENT_DIR is the exact root" "$TEST_DIR/fixed" "$(cd "$ra" && REX_AGENT_DIR="$TEST_DIR/fixed" "$CLI" root 2>&1)"
"$CLI" config set dir "$TEST_DIR/cfgdir" >/dev/null 2>&1
check_eq "config dir path gets the slug added" "$TEST_DIR/cfgdir/$(slug "$ra")" "$(cd "$ra" && "$CLI" root 2>&1)"
check_eq "config dir outside a repo: _global" "$TEST_DIR/cfgdir/_global" "$(cd "$plain" && "$CLI" root 2>&1)"
check_eq "REX_AGENT_DIR wins over config dir" "$TEST_DIR/fixed" "$(cd "$ra" && REX_AGENT_DIR="$TEST_DIR/fixed" "$CLI" root 2>&1)"
"$CLI" config set dir "$base" >/dev/null 2>&1

# stubbed spawns
export REX_BLOCK=block:stub-1
excl="$ra/.git/info/exclude"; before="$(cat "$excl" 2>/dev/null; ls "$ra/.git/info" 2>&1)"
sp() { (cd "$1" && "$CLI" spawn --task "$2" --model haiku --brief "$brief" --no-trust-check "${@:3}" >/dev/null 2>&1); }
sp "$ra" t1
ga="$base/$(slug "$ra")"
check "spawn in repo: task folder is under the global root" test -f "$ga/t1/brief.md"
sp "$ra" t2
check "second spawn: t2 beside t1" test -f "$ga/t2/brief.md"
check "the repo has no .rex-agent entry" test ! -e "$ra/.rex-agent"
check_eq "git status --porcelain is empty" "" "$(git -C "$ra" status --porcelain)"
check_eq "info/exclude is unchanged" "$before" "$(cat "$excl" 2>/dev/null; ls "$ra/.git/info" 2>&1)"
sp "$TEST_DIR/ra-wt1" t3 --cwd "$plain"
check "from a linked worktree with another --cwd: same root" test -f "$ga/t3/brief.md"

# list and status are per project
rb="$(mkrepo rb)"; rb="$(cd "$rb" && pwd -P)"
sp "$rb" only-b
check "list in repo B shows its task" grep -q 'only-b' <<<"$(cd "$rb" && "$CLI" list 2>&1)"
check "list in repo B hides repo A's tasks" bash -c '! grep -q "^t1 " <<<"$1"' _ "$(cd "$rb" && "$CLI" list 2>&1)"
check "list in repo A hides repo B's task" bash -c '! grep -q "only-b" <<<"$1"' _ "$(cd "$ra" && "$CLI" list 2>&1)"
check "list in repo A shows t1" grep -q '^t1 ' <<<"$(cd "$ra" && "$CLI" list 2>&1)"
check_exit "status in repo B of repo A's task fails" 64 bash -c "cd '$rb' && '$CLI' status t1"
nt="$(cd "$rb" && "$CLI" status t1 2>&1)"
check "no such task: hint names rex-agent root" grep -qF 'rex-agent root' <<<"$nt"
check "no such task: hint names the folder looked in" grep -qF "$base/$(slug "$rb")" <<<"$nt"
check_exit "spawn still refuses a /tmp root" 64 env REX_AGENT_DIR=/tmp/x "$CLI" spawn --task z --model haiku --brief "$brief" --no-trust-check
