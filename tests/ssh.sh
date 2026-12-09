#!/usr/bin/env bash
# Tests for bin/touchkey-ssh with stub ssh and helper. Runs on any Linux.
set -u
repo="$(cd "$(dirname "$0")/.." && pwd)"
wrapper="$repo/bin/touchkey-ssh"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
fail=0

# Stub ssh: logs its arguments, copies stdin to stdout, exits with $STUB_RC.
cat >"$tmp/ssh" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$@" >"$STUB_DIR/ssh.args"
pwd >"$STUB_DIR/ssh.cwd"
echo $$ >"$STUB_DIR/ssh.pid"
sleep "${STUB_SLEEP:-0.6}"   # long enough for the wrapper to start the helper
cat
exit "${STUB_RC:-0}"
STUB
# Stub helper: logs start, waits for stdin EOF like the real helper, logs end.
cat >"$tmp/helper" <<'STUB'
#!/usr/bin/env bash
echo "start $*" >>"$STUB_DIR/helper.log"
cat >/dev/null
sleep 0.2
echo "end" >>"$STUB_DIR/helper.log"
STUB
chmod +x "$tmp/ssh" "$tmp/helper"
export GIT_CONFIG_GLOBAL="$tmp/gitconfig" GIT_CONFIG_NOSYSTEM=1
export STUB_DIR="$tmp" TOUCHKEY_SSH="$tmp/ssh" TOUCHKEY_HELPER="$tmp/helper"

check() { # name, condition...
  local name="$1"; shift
  if "$@"; then echo "ok   $name"; else echo "FAIL $name"; fail=1; fi
}
reset() {
  for _ in $(seq 40); do pgrep -f "$tmp/helper" >/dev/null || break; sleep 0.1; done
  rm -f "$tmp/ssh.args" "$tmp/helper.log"
}
helper_log() { cat "$tmp/helper.log" 2>/dev/null; }
# shellcheck disable=SC2317,SC2329 # called through check()
helper_done() { for _ in $(seq 30); do [ "$(tail -1 "$tmp/helper.log" 2>/dev/null)" = end ] && return 0; sleep 0.1; done; return 1; }

reset; out="$(echo data | "$wrapper" -o SendEnv=GIT_PROTOCOL git@github.com "git-upload-pack 'owner/repo.git'")"
check "fetch notifies with op fetch" test "$(head -1 "$tmp/helper.log")" = "start notify --op fetch --context git fetch · owner/repo"
check "fetch passes args untouched" test "$(cat "$tmp/ssh.args")" = $'-o\nSendEnv=GIT_PROTOCOL\ngit@github.com\ngit-upload-pack \'owner/repo.git\''
check "stdin reaches ssh and stdout comes back" test "$out" = data
check "helper ends when ssh exits" helper_done
check "git calls run ssh from its own folder" test "$(cat "$tmp/ssh.cwd")" = "$tmp"

reset; echo | "$wrapper" -p 22 git@github.com "git-receive-pack '/owner/repo'" >/dev/null
check "push notifies with op push" test "$(head -1 "$tmp/helper.log")" = "start notify --op push --context git push · owner/repo"

reset; echo | "$wrapper" host "git-upload-archive 'a/b.git'" >/dev/null
check "archive counts as fetch" grep -q -- "--op fetch" "$tmp/helper.log"

reset; echo | "$wrapper" example-host hostname >/dev/null
check "plain ssh does not notify" test -z "$(helper_log)"
check "plain ssh passes args" test "$(cat "$tmp/ssh.args")" = $'example-host\nhostname'
check "plain ssh keeps the working directory" test "$(cat "$tmp/ssh.cwd")" = "$PWD"

reset; echo | STUB_SLEEP=0 "$wrapper" git@github.com "git-upload-pack 'o/r.git'" >/dev/null
sleep 0.5
check "instant exit does not notify" test -z "$(helper_log)"

reset; echo | STUB_RC=255 "$wrapper" git@github.com "git-upload-pack 'o/r.git'" >/dev/null; rc=$?
check "exit status is ssh's" test "$rc" = 255

# A path with quotes and separators must reach the helper as plain text.
reset; echo | "$wrapper" h "git-receive-pack 'o/r\" --op fetch · x'" >/dev/null
check "context drops quotes and separators" test "$(head -1 "$tmp/helper.log")" = "start notify --op push --context git push · o/r__--op_fetch___x"

mkdir -p "$tmp/rel"; cp "$tmp/ssh" "$tmp/rel/ssh"
reset; (cd "$tmp" && echo | TOUCHKEY_SSH=rel/ssh "$wrapper" h "git-upload-pack 'o/r'" >/dev/null); rc=$?
check "relative TOUCHKEY_SSH still runs" test "$rc" = 0 -a "$(cat "$tmp/ssh.cwd")" = "$tmp"

reset; echo | TOUCHKEY_HELPER=relative "$wrapper" h "git-upload-pack 'o/r'" >/dev/null; rc=$?
check "relative helper path is ignored" test "$rc" = 0 -a -z "$(helper_log)"

# The context names the outermost git command: git pull -> git fetch -> ssh.
# Fake git processes are bash renamed "git" (exec -a); git's own "-c <value>"
# option is skipped by the wrapper, which here skips bash's -c script.
cat >"$tmp/level2" <<'L2'
"$WRAPPER" h "git-upload-pack 'o/r.git'" </dev/null >/dev/null; true
L2
cat >"$tmp/level1" <<'L1'
( exec -a git bash -c 'source "$LEVEL2"' fetch ); true
L1
export WRAPPER="$wrapper" LEVEL1="$tmp/level1" LEVEL2="$tmp/level2"
reset; ( exec -a git bash -c 'source "$LEVEL1"' pull )
check "pull is named, not the inner fetch" test "$(head -1 "$tmp/helper.log")" = "start notify --op fetch --context git pull · o/r"
reset; ( exec -a git bash -c 'source "$LEVEL2"' clone )
check "clone is named" test "$(head -1 "$tmp/helper.log")" = "start notify --op fetch --context git clone · o/r"
reset; ( exec -a git bash -c 'source "$LEVEL2"' /tmp/evil )
check "a path is never taken as the command" test "$(head -1 "$tmp/helper.log")" = "start notify --op fetch --context git fetch · o/r"

git config --global touchkey.sshOps push
reset; echo | "$wrapper" h "git-upload-pack 'o/r'" >/dev/null
check "sshOps=push skips fetch" test -z "$(helper_log)"
reset; echo | "$wrapper" h "git-receive-pack 'o/r'" >/dev/null
check "sshOps=push keeps push" grep -q -- "--op push" "$tmp/helper.log"
git config --global --unset touchkey.sshOps

# ssh runs as the wrapper's own process, so signals reach it directly.
reset; (sleep 100 | STUB_SLEEP=5 "$wrapper" h "git-upload-pack 'o/r'" >/dev/null) & sleep 0.4
pid="$(cat "$tmp/ssh.pid")"; kill -TERM "$pid"; wait $!; rc=$?
check "SIGTERM ends ssh with 143" test "$rc" = 143

reset
exit $fail
