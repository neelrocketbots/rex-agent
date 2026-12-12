#!/bin/bash
. "$(dirname "$0")/lib.sh"
setup_env
trap teardown_env EXIT

cfg="$XDG_CONFIG_HOME/rex-agent/config.json"
brief="$TEST_DIR/brief.md"; echo "do it" > "$brief"

check_eq "version prints 0.2.0" "0.2.0" "$("$CLI" version 2>&1)"

check_eq "config path" "$cfg" "$("$CLI" config path 2>&1)"
check_eq "default mode" auto "$("$CLI" config get mode 2>&1)"
check_eq "default dir is ~/.rex-agent" "$HOME/.rex-agent" "$("$CLI" config get dir 2>&1)"
check_eq "show --json reports the default dir" "$HOME/.rex-agent" "$("$CLI" config show --json | jq -r .dir.value)"
check_exit "config set dir project is refused (relative)" 64 "$CLI" config set dir project
check_eq "default worktrees" on "$("$CLI" config get worktrees 2>&1)"
check_eq "default parallel" 3 "$("$CLI" config get parallel 2>&1)"
check_eq "default afterReview" leave "$("$CLI" config get afterReview 2>&1)"

"$CLI" config set mode off >/dev/null 2>&1
check_eq "config set then get" off "$("$CLI" config get mode 2>&1)"
check "config file is valid json" jq -e . "$cfg"

check_eq "env overrides file" always "$(REX_AGENT_MODE=always "$CLI" config get mode 2>&1)"
check_eq "show --json reports env source" env "$(REX_AGENT_MODE=always "$CLI" config show --json | jq -r .mode.source)"
check_eq "show --json reports file source" file "$("$CLI" config show --json | jq -r .mode.source)"
check_eq "show --json reports default source" default "$("$CLI" config show --json | jq -r .parallel.source)"
check_eq "show --json has six keys" 6 "$("$CLI" config show --json | jq 'length')"
check_eq "default lean" on "$("$CLI" config get lean 2>&1)"
check_exit "bad lean value" 64 "$CLI" config set lean maybe
check_eq "REX_AGENT_LEAN=off overrides" off "$(REX_AGENT_LEAN=off "$CLI" config get lean 2>&1)"
check_eq "REX_AGENT_LEAN=banana: default on" on "$(REX_AGENT_LEAN=banana "$CLI" config get lean 2>/dev/null)"
check "REX_AGENT_LEAN=banana: warns" bash -c "REX_AGENT_LEAN=banana '$CLI' config get lean 2>&1 >/dev/null | grep -q banana"

check_exit "bad mode value" 64 "$CLI" config set mode sometimes
check_exit "bad parallel value" 64 "$CLI" config set parallel 4
check_exit "unknown key set" 64 "$CLI" config set nope x
check_exit "unknown key get" 64 "$CLI" config get nope
check_exit "dir under /tmp" 64 "$CLI" config set dir /tmp/x
check_exit "dir under /private/tmp" 64 "$CLI" config set dir /private/tmp/x

check_exit "dir exactly /tmp" 64 "$CLI" config set dir /tmp
check_exit "dir exactly /private/tmp" 64 "$CLI" config set dir /private/tmp
check_exit "dir with doubled slash" 64 "$CLI" config set dir //tmp/x
check_exit "dir with .. into /tmp" 64 "$CLI" config set dir /var/../tmp/x
check_exit "dir with . and .. into /private/tmp" 64 "$CLI" config set dir /a/./b/../../private/tmp/x
check_exit "dir relative" 64 "$CLI" config set dir rel/x
check_exit "dir with single quote" 64 "$CLI" config set dir "/a/b'c"
check_exit "dir with double quote" 64 "$CLI" config set dir '/a/b"c'
check_exit "dir named like /tmp but not under it" 0 "$CLI" config set dir "$TEST_DIR/tmpfoo/x"
"$CLI" config set dir "$HOME/.local/state/rex-agent/tasks" >/dev/null 2>&1

mkdir -p "$(dirname "$cfg")"
echo "not json" > "$cfg"
check_eq "garbage file falls back to default" auto "$("$CLI" config get mode 2>&1)"
"$CLI" config set mode off >/dev/null 2>&1
check "set over garbage leaves valid json" jq -e . "$cfg"
rm -f "$cfg"

# invalid values from the file or the env fall back to the default, with a warning, and never abort
mkdir -p "$(dirname "$cfg")"
echo '{"parallel":"abc","mode":"sometimes","worktrees":"maybe"}' > "$cfg"
check_eq "bad parallel in file: default" 3 "$("$CLI" config get parallel 2>/dev/null)"
check "bad parallel in file: warns on stderr" bash -c "'$CLI' config get parallel 2>&1 >/dev/null | grep -q 'parallel'"
check_eq "bad parallel in file: one-line warning" 1 "$("$CLI" config get parallel 2>&1 >/dev/null | wc -l | tr -d ' ')"
check_exit "show --json with bad file values exits 0" 0 "$CLI" config show --json
check_eq "show --json: bad parallel is the default" 3 "$("$CLI" config show --json 2>/dev/null | jq .parallel.value)"
check_eq "show --json: bad parallel source is default" default "$("$CLI" config show --json 2>/dev/null | jq -r .parallel.source)"
check_eq "show --json: bad worktrees is the default" on "$("$CLI" config show --json 2>/dev/null | jq -r .worktrees.value)"
check_eq "show --json: still six keys" 6 "$("$CLI" config show --json 2>/dev/null | jq length)"
echo '{"parallel":2}' > "$cfg"
check_eq "good file value still wins" 2 "$("$CLI" config get parallel 2>&1)"
rm -f "$cfg"
check_eq "REX_AGENT_MODE=banana: default" auto "$(REX_AGENT_MODE=banana "$CLI" config get mode 2>/dev/null)"
check "REX_AGENT_MODE=banana: warns" bash -c "REX_AGENT_MODE=banana '$CLI' config get mode 2>&1 >/dev/null | grep -q banana"
check_exit "REX_AGENT_MODE=banana: show --json exits 0" 0 env REX_AGENT_MODE=banana "$CLI" config show --json
check_eq "REX_AGENT_MODE=banana: source default" default "$(REX_AGENT_MODE=banana "$CLI" config show --json 2>/dev/null | jq -r .mode.source)"
check_eq "REX_AGENT_DIR=relative: default dir" "$HOME/.rex-agent" "$(REX_AGENT_DIR=rel "$CLI" config get dir 2>/dev/null)"

# cfg_set leaves no temp file when jq fails
realjq="$(command -v jq)"
mkdir -p "$TEST_DIR/failjq"
cat > "$TEST_DIR/failjq/jq" <<EOF
#!/bin/bash
[ "\$1" = -e ] && exec "$realjq" "\$@"
echo partial
exit 1
EOF
chmod +x "$TEST_DIR/failjq/jq"
check_exit "config set fails when jq fails" 1 env PATH="$TEST_DIR/failjq:$PATH" "$CLI" config set mode off
check "config set: no temp file after jq fails" test ! -e "$cfg.tmp"
check "config set: no config file after jq fails" test ! -e "$cfg"

check "doctor --json is valid json" bash -c "'$CLI' doctor --json | jq -e ."
mkdir -p "$HOME/.claude" "$HOME/.claude2"
printf '### Subagents in Rex panes\nUse the skills/rex-agent skill.\n' > "$HOME/.claude/CLAUDE.md"
ln -s "$HOME/.claude/CLAUDE.md" "$HOME/.claude2/CLAUDE.md"
check_eq "doctor de-duplicates legacy CLAUDE.md" 1 "$("$CLI" doctor --json | jq '.legacy.claudeMd | length')"
printf '### Subagents in Rex panes\nUse the `rex-agent` skill for panes.\n' > "$HOME/.claude/CLAUDE.md"
check_eq "doctor: old paragraph naming the skill is legacy" 1 "$("$CLI" doctor --json | jq '.legacy.claudeMd | length')"
printf '### Subagents in Rex panes\nPanes come from the rex-agent plugin (see skills/rex-agent docs).\n\nOther text.\n' > "$HOME/.claude/CLAUDE.md"
check_eq "doctor: paragraph pointing at the plugin is not legacy" 0 "$("$CLI" doctor --json | jq '.legacy.claudeMd | length')"
printf '### Subagents in Rex panes\nRun them in panes.\n\nSee skills/rex-agent elsewhere.\n' > "$HOME/.claude/CLAUDE.md"
check_eq "doctor: skill mention after the paragraph does not count" 0 "$("$CLI" doctor --json | jq '.legacy.claudeMd | length')"
printf '### Subagents in Rex panes\nSee ~/.claude/skills/rex-agent/SKILL.md\n' > "$HOME/.claude/CLAUDE.md"
mkdir -p "$HOME/.claude/skills/rex-agent"
check_eq "doctor finds legacy skill" 1 "$("$CLI" doctor --json | jq '.legacy.skill | length')"
check_eq "doctor binLink null" null "$("$CLI" doctor --json | jq -c '.legacy.binLink')"
mkdir -p "$HOME/.local/bin"
ln -s "$REPO_ROOT/bin/rex-agent" "$HOME/.local/bin/rex-agent"
check_eq "doctor: link to the plugin's own bin is not legacy" null "$("$CLI" doctor --json | jq -c '.legacy.binLink')"
rm -f "$HOME/.local/bin/rex-agent"
ln -s "$HOME/.claude/skills/rex-agent/bin/rex-agent" "$HOME/.local/bin/rex-agent"
check_eq "doctor: link into skills/rex-agent is legacy" "$HOME/.local/bin/rex-agent" "$("$CLI" doctor --json | jq -r '.legacy.binLink')"
rm -f "$HOME/.local/bin/rex-agent"

check_exit "spawn rejects bad task name" 64 "$CLI" spawn --task 'bad name' --model haiku --brief "$brief"

export REX_BLOCK=block:stub-1
check_exit "spawn succeeds" 0 "$CLI" spawn --task t1 --model haiku --brief "$brief"
check "split gets REX_AGENT_CHILD" grep -q 'split.*--env REX_AGENT_CHILD=1' "$REX_STUB_LOG"
check "task folder under config dir" test -f "$("$CLI" root)/t1/brief.md"
check_exit "second spawn of live task refused" 64 "$CLI" spawn --task t1 --model haiku --brief "$brief"

# lean panes: which claude flags reach the split
leanflags() { grep -c -e '--disable-slash-commands --strict-mcp-config' "$REX_STUB_LOG" | tr -d ' '; }
lcount=0
spawn_log() { lcount=$((lcount + 1)); lt="lt$lcount"; : > "$REX_STUB_LOG"; "$CLI" spawn --task "$lt" --model haiku --brief "$brief" "$@" >/dev/null 2>&1; }
spawn_log; check_eq "lean: default spawn passes both flags" 1 "$(leanflags)"
spawn_log --full; check_eq "lean: --full passes neither" 0 "$(grep -c -e '--disable-slash-commands\|--strict-mcp-config' "$REX_STUB_LOG" | tr -d ' ')"
"$CLI" config set lean off >/dev/null 2>&1
spawn_log; check_eq "lean: config off passes neither" 0 "$(grep -c -e '--disable-slash-commands\|--strict-mcp-config' "$REX_STUB_LOG" | tr -d ' ')"
spawn_log --lean; check_eq "lean: config off plus --lean passes both" 1 "$(leanflags)"
"$CLI" config set lean on >/dev/null 2>&1
: > "$REX_STUB_LOG"; REX_AGENT_LEAN=off "$CLI" spawn --task lt-e1 --model haiku --brief "$brief" >/dev/null 2>&1
check_eq "lean: REX_AGENT_LEAN=off passes neither" 0 "$(grep -c -e '--disable-slash-commands\|--strict-mcp-config' "$REX_STUB_LOG" | tr -d ' ')"
: > "$REX_STUB_LOG"; REX_AGENT_LEAN=banana "$CLI" spawn --task lt-e2 --model haiku --brief "$brief" >/dev/null 2>&1
check_eq "lean: invalid value falls back to on" 1 "$(leanflags)"
spawn_log -- --effort low
check "lean: args after -- still pass through" grep -q -e '--strict-mcp-config --effort low' "$REX_STUB_LOG"
words="$(wc -w < "$REX_STUB_LOG.prompt" | tr -d ' ')"
check "launch prompt is at most 60 words ($words)" test "$words" -le 60
check "launch prompt names the default report file" grep -qF "$("$CLI" root)/$lt/report.md" "$REX_STUB_LOG.prompt"
check "launch prompt names the brief" grep -qF "$("$CLI" root)/$lt/brief.md" "$REX_STUB_LOG.prompt"
check "launch prompt says not to open panes" grep -qi 'pane' "$REX_STUB_LOG.prompt"

# --report FILE: one report file chosen by the caller
rdir="$TEST_DIR/reports"; mkdir -p "$rdir"; rfile="$rdir/r1.md"
out="$("$CLI" spawn --task rp --model haiku --brief "$brief" --report "$rfile" 2>&1)"; rc=$?
check_eq "report: spawn exits 0" 0 "$rc"
check "report: spawn output names the file" grep -qF "report: $rfile" <<<"$out"
check "report: launch prompt names the file" grep -qF "$rfile" "$REX_STUB_LOG.prompt"
words="$(wc -w < "$REX_STUB_LOG.prompt" | tr -d ' ')"
check "report: launch prompt at most 60 words ($words)" test "$words" -le 60
check "report: reportpath remembered" grep -qxF "$rfile" "$("$CLI" root)/rp/reportpath"
check "report: status shows none before it is written" bash -c "'$CLI' status rp | grep -qF 'report: none'"
rt="$("$CLI" root)/rp"
printf 'T start\nT prompt\nT stop\n' > "$rt/events"
check_exit "report: stop with the file missing exits 2" 2 "$CLI" wait rp --timeout 5
echo "the report" > "$rfile"
printf 'T stop\n' >> "$rt/events"
check_exit "report: stop with the file written exits 0" 0 "$CLI" wait rp --timeout 5
check "report: wait prints it" bash -c "'$CLI' wait rp --rearm --timeout 1 >/dev/null 2>&1; printf 'T stop\n' >> '$rt/events'; '$CLI' wait rp --timeout 5 | grep -q 'the report'"
check "report: status names the file once written" bash -c "'$CLI' status rp | grep -qF 'report: $rfile'"
check_exit "report: answer exits 0" 0 "$CLI" answer rp "go on"
check "report: answer moved it to report.prev.md in the task folder" grep -q 'the report' "$rt/report.prev.md"
check "report: answer left no report at the path" test ! -e "$rfile"
echo "keep me" > "$rfile"
"$CLI" close rp >/dev/null 2>&1
check "report: close removes the task folder" test ! -e "$rt"
check "report: close leaves a report outside it" test -f "$rfile"
"$CLI" spawn --task rp --model haiku --brief "$brief" >/dev/null 2>&1
check "report: reuse without --report clears reportpath" test ! -e "$rt/reportpath"
"$CLI" close rp >/dev/null 2>&1
before="$(ls "$("$CLI" root)" | tr '\n' ' ')"
check_exit "report: relative path exits 64" 64 "$CLI" spawn --task rq --model haiku --brief "$brief" --report rel/r.md
check_exit "report: /tmp path exits 64" 64 "$CLI" spawn --task rq --model haiku --brief "$brief" --report /tmp/r.md
check_exit "report: /private/tmp path exits 64" 64 "$CLI" spawn --task rq --model haiku --brief "$brief" --report /private/tmp/r.md
check_exit "report: quote path exits 64" 64 "$CLI" spawn --task rq --model haiku --brief "$brief" --report "$rdir/it's.md"
check_exit "report: missing parent exits 64" 64 "$CLI" spawn --task rq --model haiku --brief "$brief" --report "$rdir/nope/r.md"
check_eq "report: refusals created nothing" "$before" "$(ls "$("$CLI" root)" | tr '\n' ' ')"

# doctor must still answer when jq is missing (it is the tool that reports that)
nojq_bin="$TEST_DIR/nojq-bin"; mkdir -p "$nojq_bin"
for tool in dirname basename readlink grep sed cat; do ln -sf "$(command -v $tool)" "$nojq_bin/$tool"; done
nojq() { PATH="$nojq_bin" "$CLI" doctor --json; }
check_exit "doctor without jq exits 0" 0 nojq
check_eq "doctor without jq reports jq false" false "$(nojq 2>/dev/null | jq -r .jq)"
check_eq "doctor without jq keeps shape" true "$(nojq 2>/dev/null | jq '(.config.path | type) == "string" and (.legacy.claudeMd | type) == "array" and (.legacy | has("binLink"))')"

# no jq: the trust field is unknown, not an error, even when a state file says the folder is trusted
here="$(pwd -P)"
jq -n --arg p "$here" '{projects: {($p): {hasTrustDialogAccepted: true}}}' > "$HOME/.claude.json"
check_eq "doctor without jq: trust.cwd is null" null "$(nojq 2>/dev/null | jq -c '.trust.cwd')"
check_eq "doctor without jq: trust.file is a string" string "$(nojq 2>/dev/null | jq -r '.trust.file | type')"
check_eq "doctor with jq: same folder is trusted" true "$("$CLI" doctor --json | jq -c '.trust.cwd')"
rm -f "$HOME/.claude.json"

# spawn refuses a task root under /tmp, relative or with quotes, before any mkdir.
# This PATH has no claude, so even a broken check could not get as far as creating a folder;
# the message tells a refusal by the check from the later "claude is not on PATH".
spawn_bin="$TEST_DIR/spawn-bin"; mkdir -p "$spawn_bin"
for tool in jq grep cat tail cut wc tr date dirname basename rex; do ln -sf "$(command -v $tool)" "$spawn_bin/$tool"; done
spawn_in() {  # ROOT: run spawn with REX_AGENT_DIR=ROOT and no claude; stderr+stdout captured
  REX_AGENT_DIR="$1" PATH="$spawn_bin" REX_BLOCK=block:stub-1 "$CLI" spawn --task rt --model haiku --brief "$brief" 2>&1
}
for bad in /tmp /private/tmp /tmp/x /private/tmp/x //tmp/x /tmp/ /var/../tmp/x /a/./b/../../private/tmp/x "$TEST_DIR/../../../../../../../../../../../../tmp/x"; do
  out="$(spawn_in "$bad")"; rc=$?
  check_eq "spawn refuses root $bad: exit 64" 64 "$rc"
  check "spawn refuses root $bad: says /tmp" grep -q 'under /tmp' <<<"$out"
done
out="$(spawn_in rel/dir)"; check "spawn refuses a relative root" grep -q 'absolute' <<<"$out"
out="$(spawn_in "$TEST_DIR/q'x")"; check "spawn refuses a quote in the root" grep -q 'quotes' <<<"$out"
check "spawn refusals created nothing in the bench" test ! -e "$TEST_DIR/q'x" -a ! -e "$TEST_DIR/rel" -a ! -e "$TEST_DIR/tasks"
out="$(spawn_in "$TEST_DIR/tmpfoo/tasks")"
check "spawn accepts a root merely named like /tmp (stops at the missing claude)" grep -q 'claude is not on PATH' <<<"$out"

# a fix round: answer moves report.md aside, so a stop without a new report is a question
tasks="$TEST_DIR/fix-tasks"; fx="$tasks/fix"; mkdir -p "$fx"
echo block:stub-1 > "$fx/block"; echo brief > "$fx/brief.md"
printf 'T start\nT prompt\nT stop\n' > "$fx/events"; echo "round-1 report" > "$fx/report.md"
export REX_AGENT_DIR="$tasks"
check_exit "wait: round 1 report exits 0" 0 "$CLI" wait fix --timeout 5
check_exit "answer: exits 0" 0 "$CLI" answer fix "Read findings.md and fix it as it says."
check "answer: old report moved to report.prev.md" grep -q 'round-1 report' "$fx/report.prev.md"
check "answer: no report.md left" test ! -e "$fx/report.md"
printf 'T prompt\nT stop\n' >> "$fx/events"
check_exit "wait: stop with no new report exits 2, not 0" 2 "$CLI" wait fix --timeout 5
check "wait: it says stopped-without-report" bash -c "'$CLI' wait fix --rearm --timeout 1 >/dev/null 2>&1; echo 'T prompt' >> '$fx/events'; echo 'T stop' >> '$fx/events'; '$CLI' wait fix --timeout 5 | grep -q stopped-without-report"
echo "round-2 report" > "$fx/report.md"
printf 'T prompt\nT stop\n' >> "$fx/events"
check_exit "wait: a new report exits 0" 0 "$CLI" wait fix --timeout 5
"$CLI" answer fix "again" >/dev/null 2>&1
check "answer: an older report.prev.md is overwritten" grep -q 'round-2 report' "$fx/report.prev.md"
check "answer: send and Enter reached the pane" grep -q 'send-key -b block:stub-1 enter' "$REX_STUB_LOG"
unset REX_AGENT_DIR

# a stale report must not pass for this run's report
sfile="$rdir/stale.md"; echo "old run" > "$sfile"; touch -t 202001010000 "$sfile"
"$CLI" spawn --task st --model haiku --brief "$brief" --report "$sfile" >/dev/null 2>&1
st="$("$CLI" root)/st"
printf 'T start\nT prompt\nT stop\n' > "$st/events"
check_exit "stale: pre-existing report plus a stop exits 2" 2 "$CLI" wait st --timeout 5
check "stale: status says none" bash -c "'$CLI' status st | grep -qF 'report: none'"
echo "fresh" > "$sfile"
printf 'T stop\n' >> "$st/events"
check_exit "stale: written after spawn exits 0" 0 "$CLI" wait st --timeout 5
"$CLI" answer st "again" >/dev/null 2>&1
echo "round 2 stale" > "$st/report.md"; touch -t 202001010000 "$st/report.md"
printf 'T stop\n' >> "$st/events"
export REX_AGENT_DIR="$(dirname "$st")"
check "stale: default report older than the answer does not pass" bash -c "'$CLI' wait st --timeout 5 | grep -q stopped-without-report"
unset REX_AGENT_DIR
"$CLI" close st >/dev/null 2>&1

# guide
g="$("$CLI" guide 2>&1)"; rc=$?
check_eq "guide exits 0" 0 "$rc"
check "guide has the wait exit codes" grep -qi 'needs' <<<"$g"
check "guide names spawn" grep -qF 'rex-agent spawn' <<<"$g"
gp="$("$CLI" guide project 2>&1)"; rc=$?
check_eq "guide project exits 0" 0 "$rc"
check "guide project names worktree" grep -qF 'rex-agent worktree' <<<"$gp"
check "guide project names REX_AGENT_NO_WT=1" grep -qF 'REX_AGENT_NO_WT=1' <<<"$gp"
check_exit "guide nope exits 64" 64 "$CLI" guide nope
check_exit "guide project extra exits 64" 64 "$CLI" guide project more
mkdir -p "$TEST_DIR/link"
ln -s "$CLI" "$TEST_DIR/link/rex-agent"
check "guide through a symlink prints the guide" grep -qF 'rex-agent spawn' <<<"$("$TEST_DIR/link/rex-agent" guide 2>&1)"
check "guide project through a symlink" grep -qF 'REX_AGENT_NO_WT=1' <<<"$("$TEST_DIR/link/rex-agent" guide project 2>&1)"
check "guides do not name the rex-agent skill" bash -c '! grep -qF "the \`rex-agent\` skill" <<<"$1"' _ "$g$gp"
check "guides do not name the project-run skill" bash -c '! grep -qF "\`project-run\` skill" <<<"$1"' _ "$g$gp"
check "guides do not say 'this skill'" bash -c '! grep -qi "this skill" <<<"$1"' _ "$g$gp"

# spawn makes --cwd absolute: Rex resolves a relative -c against its server's folder, not the caller's
mkdir -p "$TEST_DIR/proj/sub"
( cd "$TEST_DIR/proj" && : > "$REX_STUB_LOG" && "$CLI" spawn --task cwd-rel --model haiku --brief "$brief" --cwd sub --no-trust-check >/dev/null 2>&1 )
check "spawn: relative --cwd reaches rex as an absolute path" grep -qF -- "-c $(cd "$TEST_DIR/proj/sub" && pwd -P) " "$REX_STUB_LOG"
( cd "$TEST_DIR/proj/sub" && : > "$REX_STUB_LOG" && "$CLI" spawn --task cwd-dot --model haiku --brief "$brief" --cwd . --no-trust-check >/dev/null 2>&1 )
check "spawn: --cwd . reaches rex as an absolute path" grep -qF -- "-c $(cd "$TEST_DIR/proj/sub" && pwd -P) " "$REX_STUB_LOG"
