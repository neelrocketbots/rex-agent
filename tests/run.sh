#!/bin/bash
# Run every tests/test-*.sh; print one ok / not ok line per check and a total.
here="$(cd "$(dirname "$0")" && pwd)"
out="$(for f in "$here"/test-*.sh; do bash "$f" 2>&1; done)"
printf '%s\n' "$out"
pass="$(printf '%s\n' "$out" | grep -c '^ok - ')"
fail="$(printf '%s\n' "$out" | grep -c '^not ok - ')"
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ] && [ "$pass" -gt 0 ]
