# Shared test helpers. Source this from a test-*.sh file.
TESTS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$TESTS_DIR/.." && pwd)"
CLI="$REPO_ROOT/bin/rex-agent"

setup_env() {
  TEST_DIR="$REPO_ROOT/.worktrees/_bench/test-$$"
  rm -rf "$TEST_DIR"
  mkdir -p "$TEST_DIR/home"
  export HOME="$TEST_DIR/home"
  export XDG_CONFIG_HOME="$TEST_DIR/home/.config"
  export REX_STUB_LOG="$TEST_DIR/rex.log"
  : > "$REX_STUB_LOG"
  export PATH="$TESTS_DIR/stubs:$PATH"
  unset REX_AGENT_MODE REX_AGENT_DIR REX_AGENT_CHILD REX_BLOCK
}

teardown_env() { rm -rf "$TEST_DIR"; }

check() {
  local name="$1"; shift
  if "$@" >/dev/null 2>&1; then echo "ok - $name"; else echo "not ok - $name"; fi
}

check_eq() {
  if [ "$2" = "$3" ]; then echo "ok - $1"; else echo "not ok - $1 (expected '$2', got '$3')"; fi
}

check_exit() {
  local name="$1" want="$2" got; shift 2
  "$@" >/dev/null 2>&1 && got=0 || got=$?
  if [ "$got" = "$want" ]; then echo "ok - $name"; else echo "not ok - $name (expected exit $want, got $got)"; fi
}
