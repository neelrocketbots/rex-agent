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
commit_in() { git -C "$1" -c user.name=t -c user.email=t@t commit -q --allow-empty -m more; }

export WT_STUB_LOG="$TEST_DIR/wt.log"; : > "$WT_STUB_LOG"
export WT_STUB_PATH="$TEST_DIR/stub-wt-path"

# wt path
r="$(mkrepo r1)"
check_eq "wt: prints WT_STUB_PATH" "$WT_STUB_PATH" "$("$CLI" worktree X-1 --base main --repo "$r" 2>/dev/null)"
check "wt: stub log has create args" grep -q 'create X-1 --base main --no-agent --json' "$WT_STUB_LOG"
check "wt: --repo is passed on" grep -q -e '--repo' "$WT_STUB_LOG"
check_eq "wt: --json via wt" wt "$("$CLI" worktree X-1 --base main --repo "$r" --json 2>/dev/null | jq -r .via)"
check_eq "wt: --json branch from wt" stub-branch "$("$CLI" worktree X-1 --base main --repo "$r" --json 2>/dev/null | jq -r .branch)"

# wt fails -> git
r="$(mkrepo r2)"
out="$(WT_STUB_EXIT=1 "$CLI" worktree X-1 --base main --repo "$r" --json 2>/dev/null)"
check_eq "fallback: via git" git "$(echo "$out" | jq -r .via)"
check "fallback: folder exists" test -d "$r/.worktrees/X-1"
check_eq "fallback: on branch X-1" X-1 "$(git -C "$r/.worktrees/X-1" rev-parse --abbrev-ref HEAD)"
check "fallback: warns on stderr" bash -c "WT_STUB_EXIT=1 '$CLI' worktree X-9 --base main --repo '$r' 2>&1 >/dev/null | grep -q ."

# wt exits 0 but prints no path -> git
r="$(mkrepo r2b)"
out="$(WT_STUB_NOPATH=1 "$CLI" worktree X-1 --base main --repo "$r" --json 2>/dev/null)"
check_eq "wt without path: via git" git "$(echo "$out" | jq -r .via)"
check "wt without path: git worktree exists" test -d "$r/.worktrees/X-1"
check "wt without path: warns on stderr" bash -c "WT_STUB_NOPATH=1 '$CLI' worktree X-8 --base main --repo '$r' 2>&1 >/dev/null | grep -q ."

# created is always a boolean, even when wt omits it
cat > "$TEST_DIR/wt-nocreated" <<'EOF'
#!/bin/bash
echo '{"path":"/x/y","branch":"b","base":"main"}'
EOF
mkdir -p "$TEST_DIR/wtbin"; cp "$TEST_DIR/wt-nocreated" "$TEST_DIR/wtbin/wt"; chmod +x "$TEST_DIR/wtbin/wt"
check_eq "wt: created defaults to false" false "$(PATH="$TEST_DIR/wtbin:$PATH" "$CLI" worktree X-1 --base main --repo "$r" --json 2>/dev/null | jq -c .created)"

# NO_WT
export REX_AGENT_NO_WT=1
r="$(mkrepo r3)"
a="$("$CLI" worktree X-1 --base main --repo "$r" --json 2>/dev/null)"
b="$("$CLI" worktree X-1 --base main --repo "$r" --json 2>/dev/null)"
check_eq "no-wt: via git" git "$(echo "$a" | jq -r .via)"
check_eq "no-wt: created first time" true "$(echo "$a" | jq -r .created)"
check_eq "no-wt: not created second time" false "$(echo "$b" | jq -r .created)"
check_eq "no-wt: same path" "$(echo "$a" | jq -r .path)" "$(echo "$b" | jq -r .path)"
check_eq "no-wt: plain output is the path" "$(echo "$a" | jq -r .path)" "$("$CLI" worktree X-1 --base main --repo "$r" 2>/dev/null)"
check "no-wt: cwd is used without --repo" bash -c "cd '$r' && '$CLI' worktree X-5 --base main >/dev/null 2>&1 && test -d .worktrees/X-5"

# existing local branch
r="$(mkrepo r4)"
git -C "$r" branch X-2
commit_in "$r"
p="$("$CLI" worktree X-2 --base main --repo "$r" 2>/dev/null)"
check_eq "existing branch checked out" X-2 "$(git -C "$p" rev-parse --abbrev-ref HEAD)"
check_eq "existing branch not recreated" "$(git -C "$r" rev-parse main~1)" "$(git -C "$r" rev-parse X-2)"

# local-only base
r="$(mkrepo r5)"
git -C "$r" branch parent; git -C "$r" checkout -q parent; commit_in "$r"; git -C "$r" checkout -q main
p="$("$CLI" worktree X-3 --base parent --repo "$r" 2>/dev/null)"
check "local-only base is an ancestor" git -C "$p" merge-base --is-ancestor parent HEAD

# usage errors
r="$(mkrepo r6)"
check_exit "issue a/b" 64 "$CLI" worktree a/b --base main --repo "$r"
check_exit "issue with space" 64 "$CLI" worktree "a b" --base main --repo "$r"
check_exit "issue -x" 64 "$CLI" worktree -x --base main --repo "$r"
check_exit "base starting with -" 64 "$CLI" worktree X-1 --base --orphan --repo "$r"
check_exit "base -x" 64 "$CLI" worktree X-1 --base -x --repo "$r"
check_exit "missing --base" 64 "$CLI" worktree X-1 --repo "$r"
check "nothing created on usage errors" test ! -e "$r/.worktrees"

# not a repo
mkdir -p "$TEST_DIR/plain"
# the bench folder sits inside this repo, so stop git's upward search at it
export GIT_CEILING_DIRECTORIES="$TEST_DIR"
check_exit "outside a repo" 1 "$CLI" worktree X-1 --base main --repo "$TEST_DIR/plain"
