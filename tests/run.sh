#!/bin/bash
# Run every tests/test-*.sh; print one ok / not ok line per check and a total.
# A test file that exits non-zero, or prints no checks, counts as a failure.
here="$(cd "$(dirname "$0")" && pwd)"
pass=0; fail=0
for f in "$here"/test-*.sh; do
  out="$(bash "$f" 2>&1)"; rc=$?
  printf '%s\n' "$out"
  p="$(printf '%s\n' "$out" | grep -c '^ok - ')"
  n="$(printf '%s\n' "$out" | grep -c '^not ok - ')"
  pass=$((pass + p)); fail=$((fail + n))
  if [ "$rc" -ne 0 ]; then echo "not ok - $(basename "$f") exited $rc"; fail=$((fail + 1)); fi
  if [ $((p + n)) -eq 0 ]; then echo "not ok - $(basename "$f") printed no checks"; fail=$((fail + 1)); fi
done
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ] && [ "$pass" -gt 0 ]
