#!/usr/bin/env bash
# Tests for install.sh / uninstall.sh in a throwaway HOME.
set -u
repo="$(cd "$(dirname "$0")/.." && pwd)"
home="$(mktemp -d)"
trap 'rm -rf "$home"' EXIT
export HOME="$home" XDG_CONFIG_HOME="$home/.config" GIT_CONFIG_NOSYSTEM=1
fail=0
check() { local n="$1"; shift; if "$@"; then echo "ok   $n"; else echo "FAIL $n"; fail=1; fi; }
gp() { git config --global --get gpg.program || true; }

git config --global gpg.program /previous/signer
"$repo/install.sh" --gpg-shim >/dev/null 2>&1
check "install sets gpg.program" test "$(gp)" = "$home/.local/bin/touchkey-gpg"
check "install copies the wrapper" test -x "$home/.local/bin/touchkey-gpg"
check "shim links gpg" test "$(readlink "$home/.local/bin/gpg")" = "$home/.local/bin/touchkey-gpg"

"$repo/install.sh" >/dev/null 2>&1
check "reinstall keeps the original previous value" test "$(cat "$home/.config/touchkey-notify/previous-gpg-program")" = /previous/signer

"$repo/uninstall.sh" >/dev/null
check "uninstall restores gpg.program" test "$(gp)" = /previous/signer
check "uninstall removes wrapper and shim" test ! -e "$home/.local/bin/touchkey-gpg" -a ! -L "$home/.local/bin/gpg"

git config --global --unset gpg.program
"$repo/install.sh" >/dev/null 2>&1; "$repo/uninstall.sh" >/dev/null
check "uninstall unsets when there was nothing before" test -z "$(gp)"

touch "$home/.local/bin/gpg"
"$repo/install.sh" --gpg-shim >/dev/null 2>&1; rc=$?
check "shim refuses to overwrite a foreign gpg" test "$rc" = 1 -a ! -L "$home/.local/bin/gpg"
git config --global gpg.program /previous/signer
TOUCHKEY_BIN_DIR="$home/a" "$repo/install.sh" >/dev/null 2>&1
TOUCHKEY_BIN_DIR="$home/b" "$repo/install.sh" >/dev/null 2>&1
TOUCHKEY_BIN_DIR="$home/b" "$repo/uninstall.sh" >/dev/null 2>&1
check "reinstall elsewhere still restores the original signer" test "$(gp)" = /previous/signer

touch "$home/.local/bin/gpg"; git config --global gpg.program /previous/signer
"$repo/install.sh" --gpg-shim >/dev/null 2>&1
check "refused shim leaves gpg.program untouched" test "$(gp)" = /previous/signer

git config --global gpg.program /orig/signer
TOUCHKEY_BIN_DIR="$home/custom" "$repo/install.sh" >/dev/null 2>&1
"$repo/uninstall.sh" >/dev/null 2>&1; rc=$?
check "uninstall refuses another install's wrapper" test "$rc" = 1 -a "$(cat "$home/.config/touchkey-notify/previous-gpg-program")" = /orig/signer
TOUCHKEY_BIN_DIR="$home/custom" "$repo/uninstall.sh" >/dev/null 2>&1

sc() { git config --global --get core.sshCommand || true; }
git config --global core.sshCommand ssh.exe
"$repo/install.sh" >/dev/null 2>&1
check "install without --ssh leaves core.sshCommand alone" test "$(sc)" = ssh.exe
"$repo/install.sh" --ssh >/dev/null 2>&1
check "--ssh sets core.sshCommand" test "$(sc)" = "$home/.local/bin/touchkey-ssh" -a -x "$home/.local/bin/touchkey-ssh"
"$repo/install.sh" --ssh >/dev/null 2>&1
"$repo/uninstall.sh" >/dev/null
check "uninstall restores core.sshCommand" test "$(sc)" = ssh.exe -a ! -e "$home/.local/bin/touchkey-ssh"
git config --global --unset core.sshCommand
"$repo/install.sh" --ssh >/dev/null 2>&1; "$repo/uninstall.sh" >/dev/null
check "uninstall unsets core.sshCommand when there was nothing before" test -z "$(sc)"
TOUCHKEY_BIN_DIR="$home/other" "$repo/install.sh" --ssh >/dev/null 2>&1
git config --global gpg.program /orig/signer
"$repo/uninstall.sh" >/dev/null 2>&1; rc=$?
check "uninstall refuses another install's ssh wrapper" test "$rc" = 1 -a "$(sc)" = "$home/other/touchkey-ssh"
TOUCHKEY_BIN_DIR="$home/other" "$repo/uninstall.sh" >/dev/null 2>&1
git config --global core.sshCommand 'ssh.exe -i C:/keys/work'
"$repo/install.sh" --ssh >/dev/null 2>&1; rc=$?
check "--ssh refuses a core.sshCommand with options" test "$rc" = 1 -a "$(sc)" = 'ssh.exe -i C:/keys/work' -a ! -e "$home/.local/bin/touchkey-ssh"
git config --global --unset core.sshCommand
TOUCHKEY_BIN_DIR="$home/my bin" "$repo/install.sh" --ssh >/dev/null 2>&1; rc=$?
check "--ssh refuses a bin dir with spaces" test "$rc" = 1 -a -z "$(sc)"

TOUCHKEY_BIN_DIR=relative/bin "$repo/install.sh" >/dev/null 2>&1; rc=$?
check "relative bin dir is refused" test "$rc" = 2 -a ! -e relative
exit "$fail"
