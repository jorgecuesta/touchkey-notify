#!/usr/bin/env bash
# Install the WSL side of Touchkey Notify.
#
#   ./install.sh             install bin/touchkey-gpg and make it git's gpg.program
#   ./install.sh --gpg-shim  also make `gpg` on the WSL PATH run it, so every
#                            gpg call from WSL (pass, sops, ...) goes to the
#                            Windows gpg.exe and gets the notification
#   ./install.sh --ssh       also make bin/touchkey-ssh git's core.sshCommand,
#                            so fetch and push over SSH with a FIDO2 key get
#                            a notification naming the repository
#
# The previous git gpg.program and core.sshCommand are saved and restored by
# ./uninstall.sh.
set -euo pipefail

bin_dir="${TOUCHKEY_BIN_DIR:-$HOME/.local/bin}"
case "$bin_dir" in
  /*) ;;
  *) echo "error: TOUCHKEY_BIN_DIR must be an absolute path" >&2; exit 2 ;;
esac
state_dir="${XDG_CONFIG_HOME:-$HOME/.config}/touchkey-notify"
repo="$(cd "$(dirname "$0")" && pwd)"
shim=0
ssh=0
for arg in "$@"; do
  case "$arg" in
    --gpg-shim) shim=1 ;;
    --ssh) ssh=1 ;;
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
if [ "$ssh" = 1 ]; then
  # git runs core.sshCommand through a shell: keep the path free of spaces
  # and quotes instead of quoting it.
  if [[ ! "$bin_dir" =~ ^[A-Za-z0-9._/+-]+$ ]]; then
    echo "error: --ssh needs a bin dir without spaces or quotes: $bin_dir" >&2
    exit 1
  fi
  # The wrapper runs plain ssh.exe, so options in a previous core.sshCommand
  # (-i, -o, ...) would be dropped silently.
  current="$(git config --global --get core.sshCommand || true)"
  case "$current" in
    "" | ssh | ssh.exe | */ssh | */ssh.exe | */touchkey-ssh) ;;
    *)
      echo "error: core.sshCommand is '$current'; --ssh would replace it with plain" \
        "ssh.exe. Move those options to ~/.ssh/config first. Nothing was changed." >&2
      exit 1
      ;;
  esac
  if [ -n "${GIT_SSH:-}${GIT_SSH_COMMAND:-}" ]; then
    echo "warning: GIT_SSH or GIT_SSH_COMMAND is set; GIT_SSH_COMMAND bypasses the" \
      "wrapper, and core.sshCommand now overrides GIT_SSH" >&2
  fi
fi

mkdir -p "$bin_dir" "$state_dir"
install -m 0755 "$repo/bin/touchkey-gpg" "$bin_dir/touchkey-gpg"
install -m 0755 "$repo/bin/touchkey-ssh" "$bin_dir/touchkey-ssh"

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

if [ "$ssh" = 1 ]; then
  ssh_target="$bin_dir/touchkey-ssh"
  current="$(git config --global --get core.sshCommand || true)"
  if [ "$current" != "$ssh_target" ]; then
    # Same rule as gpg.program. An empty file means "was not set".
    if [ "${current##*/}" != touchkey-ssh ]; then
      printf '%s\n' "$current" >"$state_dir/previous-ssh-command"
    fi
    git config --global core.sshCommand "$ssh_target"
  fi
  echo "git core.sshCommand -> $ssh_target (runs the Windows ssh.exe)"
fi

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
