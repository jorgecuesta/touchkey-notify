#!/usr/bin/env bash
# Tests for bin/touchkey-gpg with stub gpg and helper. Runs on any Linux.
set -u
repo="$(cd "$(dirname "$0")/.." && pwd)"
wrapper="$repo/bin/touchkey-gpg"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
fail=0

# Stub gpg: logs its arguments, copies stdin to stdout, exits with $STUB_RC.
cat >"$tmp/gpg" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$@" >"$STUB_DIR/gpg.args"
echo $$ >"$STUB_DIR/gpg.pid"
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
chmod +x "$tmp/gpg" "$tmp/helper"
export STUB_DIR="$tmp" TOUCHKEY_GPG="$tmp/gpg" TOUCHKEY_HELPER="$tmp/helper"

check() { # name, condition...
  local name="$1"; shift
  if "$@"; then echo "ok   $name"; else echo "FAIL $name"; fail=1; fi
}
# The helper outlives the wrapper by design; let the previous one finish first.
reset() {
  for _ in $(seq 40); do pgrep -f "$tmp/helper" >/dev/null || break; sleep 0.1; done
  rm -f "$tmp/gpg.args" "$tmp/helper.log"
}
helper_log() { cat "$tmp/helper.log" 2>/dev/null; }
# The helper finishes on its own after gpg exits; wait for it (max 3 s).
# shellcheck disable=SC2317,SC2329 # called through check()
helper_done() { for _ in $(seq 30); do [ "$(tail -1 "$tmp/helper.log" 2>/dev/null)" = end ] && return 0; sleep 0.1; done; return 1; }

reset; echo data | "$wrapper" --status-fd=1 --verify sig.asc - >/dev/null
check "verify does not notify" test -z "$(helper_log)"
check "verify passes args" test "$(cat "$tmp/gpg.args")" = $'--status-fd=1\n--verify\nsig.asc\n-'

reset; echo data | "$wrapper" --status-fd=2 -bsau ABCD >/dev/null
check "git sign notifies with op sign" test "$(head -1 "$tmp/helper.log" | cut -d' ' -f1-4)" = "start notify --op sign"
check "context names the key" grep -q -- "key …ABCD" "$tmp/helper.log"

# A repository name with quotes and separators must reach the helper as plain text.
mkdir -p "$tmp/evil\" --op decrypt · x"
(cd "$tmp/evil\" --op decrypt · x" && git init -q . && echo data | "$wrapper" -bsau 'AB"CD' >/dev/null)
check "context drops quotes and separators" grep -q -- ' · evil__--op_decrypt___x · key …AB_CD' "$tmp/helper.log"
reset

reset; echo data | "$wrapper" --decrypt secret.gpg >/dev/null
check "decrypt notifies with op decrypt" test "$(head -1 "$tmp/helper.log" | cut -d' ' -f1-4)" = "start notify --op decrypt"

reset; echo data | "$wrapper" -d secret.gpg >/dev/null
check "short -d notifies with op decrypt" test "$(head -1 "$tmp/helper.log" | cut -d' ' -f1-4)" = "start notify --op decrypt"

reset; head -c 4096 /dev/urandom >"$tmp/in"; "$wrapper" -bsau K <"$tmp/in" >"$tmp/out"
check "stdin reaches gpg byte for byte" cmp -s "$tmp/in" "$tmp/out"

reset; echo data | STUB_RC=2 "$wrapper" -bsau K >/dev/null; rc=$?
check "gpg exit code is propagated" test "$rc" = 2
check "notification removed after gpg exits" helper_done

reset; echo data | STUB_SLEEP=0 STUB_RC=2 "$wrapper" -bsau K >/dev/null; sleep 0.5
check "instant failure shows no notification" test -z "$(helper_log)"

reset; echo data | "$wrapper" -e -rbob -uabc >/dev/null
check "option values are not read as options" test -z "$(helper_log)"
check "attached -u value is the key" test "$(sed -n 3p "$tmp/gpg.args")" = "-uabc"

reset; echo data | "$wrapper" --detach-sig -u K >/dev/null
check "abbreviated --detach-sig notifies" test "$(head -1 "$tmp/helper.log" | cut -d' ' -f1-4)" = "start notify --op sign"

reset; echo data | "$wrapper" --quick-sign-key FPR >/dev/null
check "key certification notifies" test "$(head -1 "$tmp/helper.log" | cut -d' ' -f1-4)" = "start notify --op sign"

reset; echo data | "$wrapper" --verify -- -s.sig >/dev/null
check "-- ends options" test -z "$(helper_log)"

reset; STUB_SLEEP=5 "$wrapper" -bsau K </dev/null >/dev/null & pid=$!
sleep 0.3; check "gpg runs as the wrapper's own process" test "$(cat "$tmp/gpg.pid")" = "$pid"
kill -TERM "$pid"; wait "$pid" 2>/dev/null; rc=$?
check "a signal ends gpg like a direct call" test "$rc" = 143

reset; echo data | TOUCHKEY_HELPER="$tmp/missing" "$wrapper" -bsau K >/dev/null; rc=$?
check "missing helper still signs" test "$rc" = 0 -a -s "$tmp/gpg.args"

reset; echo data | "$wrapper" --local-user "Name With Spaces" -bs >/dev/null
check "arguments with spaces survive" test "$(sed -n 2p "$tmp/gpg.args")" = "Name With Spaces"

reset; echo data | "$wrapper" --list-keys --with-colons >/dev/null
check "list keys does not notify" test -z "$(helper_log)"

cat >"$tmp/stuck-helper" <<'STUB'
#!/usr/bin/env bash
exec sleep 30
STUB
chmod +x "$tmp/stuck-helper"
reset; start=$SECONDS; echo data | TOUCHKEY_HELPER="$tmp/stuck-helper" "$wrapper" -bsau K >/dev/null; rc=$?
check "stuck helper cannot block the caller" test "$rc" = 0 -a $((SECONDS - start)) -lt 10

reset; echo data | "$wrapper" --verify "$tmp/gpg" - >/dev/null
check "paths are untouched outside /mnt/<drive>" test "$(sed -n 2p "$tmp/gpg.args")" = "$tmp/gpg"

if command -v wslpath >/dev/null 2>&1 && [ -d /mnt/c ]; then
  cd /mnt/c || exit 1
  reset; echo data | "$wrapper" --verify "$tmp/gpg" - >/dev/null
  check "existing Linux path is passed as a Windows path" test "$(sed -n 2p "$tmp/gpg.args")" = "$(wslpath -w "$tmp/gpg")"
  reset; echo data | "$wrapper" --output="$tmp/new.sig" -bs >/dev/null
  check "--opt=/path output is translated" test "$(sed -n 1p "$tmp/gpg.args")" = "--output=$(wslpath -w "$tmp")\\new.sig"
  reset; echo data | "$wrapper" -o"$tmp/new.sig" -bs >/dev/null
  check "attached -o/path is translated" test "$(sed -n 1p "$tmp/gpg.args")" = "-o$(wslpath -w "$tmp")\\new.sig"
  reset; echo data | "$wrapper" --passphrase /tmp --comment=/etc -c >/dev/null
  check "non-path values starting with / are untouched" test "$(sed -n 2p "$tmp/gpg.args"),$(sed -n 3p "$tmp/gpg.args")" = "/tmp,--comment=/etc"
  cd - >/dev/null || exit 1
else
  echo "skip path translation tests (no wslpath)"
fi

exit "$fail"
