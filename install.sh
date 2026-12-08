#!/usr/bin/env bash
# Install the WSL side of Touchkey Notify.
#
#   ./install.sh             install bin/touchkey-gpg and make it git's gpg.program
#   ./install.sh --gpg-shim  also make `gpg` on the WSL PATH run it, so every
#                            gpg call from WSL (pass, sops, ...) goes to the
#                            Windows gpg.exe and gets the notification
#
# The previous git gpg.program is saved and restored by ./uninstall.sh.
set -euo pipefail

bin_dir="${TOUCHKEY_BIN_DIR:-$HOME/.local/bin}"
case "$bin_dir" in
  /*) ;;
  *) echo "error: TOUCHKEY_BIN_DIR must be an absolute path" >&2; exit 2 ;;
esac
state_dir="${XDG_CONFIG_HOME:-$HOME/.config}/touchkey-notify"
repo="$(cd "$(dirname "$0")" && pwd)"
shim=0
for arg in "$@"; do
  case "$arg" in
    --gpg-shim) shim=1 ;;
    *) echo "unknown option: $arg" >&2; exit 2 ;;
  esac
done

grep -qi microsoft /proc/sys/kernel/osrelease 2>/dev/null ||
  echo "warning: this does not look like WSL; the wrapper needs Windows interop" >&2

target="$bin_dir/touchkey-gpg"

# Check everything before changing anything.
if [ "$shim" = 1 ] && { [ -e "$bin_dir/gpg" ] || [ -L "$bin_dir/gpg" ]; } &&
  [ "$(readlink "$bin_dir/gpg")" != "$target" ]; then
  echo "error: $bin_dir/gpg exists and is not ours; not touching it" >&2
  exit 1
fi

mkdir -p "$bin_dir" "$state_dir"
install -m 0755 "$repo/bin/touchkey-gpg" "$bin_dir/touchkey-gpg"

current="$(git config --global --get gpg.program || true)"
if [ "$current" != "$target" ]; then
  # Remember what to restore, unless it is a touchkey wrapper or shim itself
  # (a reinstall elsewhere): then keep the value saved by the first install.
  link="$(readlink "$current" 2>/dev/null || true)"
  if [ "${current##*/}" != touchkey-gpg ] && [ "${link##*/}" != touchkey-gpg ]; then
    printf '%s\n' "$current" >"$state_dir/previous-gpg-program"
  fi
  git config --global gpg.program "$target"
fi
echo "git gpg.program -> $target"

if [ "$shim" = 1 ]; then
  ln -sfn "$target" "$bin_dir/gpg"
  echo "gpg -> $target (check that $bin_dir comes first in PATH: $(command -v gpg || echo none))"
fi

command -v gpg.exe >/dev/null 2>&1 || [ -x "/mnt/c/Program Files/GnuPG/bin/gpg.exe" ] ||
  echo "warning: gpg.exe not found; install Gpg4win on Windows or set TOUCHKEY_GPG" >&2
command -v touchkey-notify.exe >/dev/null 2>&1 ||
  echo "note: touchkey-notify.exe not found on PATH; gpg works, but without notifications." \
    "Install the Touchkey Notify app, or, if WSL does not append the Windows PATH" \
    "(appendWindowsPath=false), set TOUCHKEY_HELPER and TOUCHKEY_GPG" >&2
