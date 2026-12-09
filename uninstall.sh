#!/usr/bin/env bash
# Undo ./install.sh: restore the previous git gpg.program and core.sshCommand,
# and remove our files.
set -euo pipefail

bin_dir="${TOUCHKEY_BIN_DIR:-$HOME/.local/bin}"
state_dir="${XDG_CONFIG_HOME:-$HOME/.config}/touchkey-notify"
target="$bin_dir/touchkey-gpg"
ssh_target="$bin_dir/touchkey-ssh"

current="$(git config --global --get gpg.program || true)"
if [ "${current##*/}" = touchkey-gpg ] && [ "$current" != "$target" ]; then
  echo "error: gpg.program is $current, installed with another TOUCHKEY_BIN_DIR;" \
    "run uninstall with that value. Nothing was changed." >&2
  exit 1
fi
current_ssh="$(git config --global --get core.sshCommand || true)"
if [ "${current_ssh##*/}" = touchkey-ssh ] && [ "$current_ssh" != "$ssh_target" ]; then
  echo "error: core.sshCommand is $current_ssh, installed with another TOUCHKEY_BIN_DIR;" \
    "run uninstall with that value. Nothing was changed." >&2
  exit 1
fi
if [ "$current" = "$target" ]; then
  previous="$(cat "$state_dir/previous-gpg-program" 2>/dev/null || true)"
  if [ -n "$previous" ]; then
    git config --global gpg.program "$previous"
    echo "git gpg.program restored to $previous"
  else
    git config --global --unset gpg.program
    echo "git gpg.program unset"
  fi
fi

if [ "$current_ssh" = "$ssh_target" ]; then
  previous="$(cat "$state_dir/previous-ssh-command" 2>/dev/null || true)"
  if [ -n "$previous" ]; then
    git config --global core.sshCommand "$previous"
    echo "git core.sshCommand restored to $previous"
  else
    git config --global --unset core.sshCommand
    echo "git core.sshCommand unset"
  fi
fi

if [ -L "$bin_dir/gpg" ] && [ "$(readlink "$bin_dir/gpg")" = "$target" ]; then
  rm "$bin_dir/gpg"
fi
rm -f "$target" "$ssh_target"
rm -rf "$state_dir"
echo "removed; uninstall the Windows app from Settings > Apps if you no longer need it"
