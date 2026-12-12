#!/bin/bash
. "$(dirname "$0")/lib.sh"
setup_env
trap teardown_env EXIT

# the rex stub reports only block:stub-1 as an open pane
export REX_AGENT_DIR="$TEST_DIR/tasks"
t="$REX_AGENT_DIR"
mk() {  # NAME BLOCK [LASTEVENT]
  mkdir -p "$t/$1"; echo brief > "$t/$1/brief.md"; echo "$2" > "$t/$1/block"
  printf 'T start\nT %s\n' "${3:-prompt}" > "$t/$1/events"; echo r > "$t/$1/report.md"
}

# close deletes the folder, close --keep does not
mk c1 block:stub-1
check_exit "close exits 0" 0 "$CLI" close c1
check "close removes the task folder" test ! -e "$t/c1"
check "close closed the pane" grep -q 'block close block:stub-1' "$REX_STUB_LOG"
mk c2 block:stub-1
check_exit "close --keep exits 0" 0 "$CLI" close c2 --keep
check "close --keep leaves the folder" test -f "$t/c2/report.md"
check_exit "close of a task that is gone exits 0" 0 "$CLI" close c1
check "close of a gone task says so" grep -qi 'no such task\|nothing to close' <<<"$("$CLI" close c1 2>&1)"
check_eq "close of a gone task is one line" 1 "$("$CLI" close c1 2>&1 | wc -l | tr -d ' ')"

# close only ever deletes <root>/<NAME>
mkdir -p "$TEST_DIR/outside"; echo keep > "$TEST_DIR/outside/f"
check_exit "close refuses a slash" 64 "$CLI" close ../outside
check_exit "close refuses a nested name" 64 "$CLI" close a/b
check_exit "close refuses .." 64 "$CLI" close ..
check_exit "close refuses ." 64 "$CLI" close .
check "refused closes deleted nothing" test -f "$TEST_DIR/outside/f" -a -d "$t/c2"

# clean
rm -rf "$t"
mk live block:stub-1
mk gone block:other-9
mk done block:stub-1 end
mk noblock block:x; rm "$t/noblock/block"
out="$("$CLI" clean --dry-run 2>&1)"; rc=$?
check_eq "clean --dry-run exits 0" 0 "$rc"
check "dry run names gone" grep -q 'gone' <<<"$out"
check "dry run names done" grep -q 'done' <<<"$out"
check "dry run does not name live" bash -c '! grep -q "live" <<<"$1"' _ "$out"
check "dry run removed nothing" test -d "$t/gone" -a -d "$t/done" -a -d "$t/live"
out="$("$CLI" clean 2>&1)"; rc=$?
check_eq "clean exits 0" 0 "$rc"
check "clean removed the pane-gone task" test ! -e "$t/gone"
check "clean removed the ended task" test ! -e "$t/done"
check "clean removed the task with no pane" test ! -e "$t/noblock"
check "clean kept the live task" test -f "$t/live/brief.md"
check "clean prints a count" grep -q '3' <<<"$(tail -1 <<<"$out")"
check "clean prints a line per task" grep -q 'gone' <<<"$out"
check "root kept while a task remains" test -d "$t"
rm -rf "$t/live"
mk last block:other-9
"$CLI" clean >/dev/null 2>&1
check "clean removes an emptied root" test ! -e "$t"
check_exit "clean with no root exits 0" 0 "$CLI" clean

# spawn reuse clears report.prev.md
spawn_bin="$TEST_DIR/sbin"; mkdir -p "$spawn_bin"
printf '#!/bin/bash\nexit 0\n' > "$spawn_bin/claude"; chmod +x "$spawn_bin/claude"
mk reuse block:other-9
echo old > "$t/reuse/report.prev.md"
echo b > "$TEST_DIR/b.md"
PATH="$spawn_bin:$PATH" REX_BLOCK=block:stub-1 "$CLI" spawn --task reuse --model haiku --brief "$TEST_DIR/b.md" --no-trust-check >/dev/null 2>&1
check "spawn reuse clears report.prev.md" test ! -e "$t/reuse/report.prev.md"
check "spawn reuse clears report.md" test ! -e "$t/reuse/report.md"
