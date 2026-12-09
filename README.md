# touchkey-notify

A Windows notification that tells you to **touch your security key** while
`gpg` is waiting for it, for people who run `git` and `gpg` inside **WSL** with
an OpenPGP smartcard (for example a YubiKey with touch policy enabled) that is
plugged into Windows.

Without it, a signature that waits for a touch shows nothing on screen: the
only hint is the blinking key, and the command eventually fails with
`gpg: signing failed: Timeout`.

Optionally, it does the same for `git fetch`, `pull` and `push` over SSH with
a FIDO2 key (`ed25519-sk`), naming the repository: Windows shows its own
security key dialog for those, but it only names the app that happens to be in
front, not what asked for the touch.

Works with YubiKey and other OpenPGP smartcards that require a touch. Not
affiliated with Yubico.

## How it works

```
git commit -S (WSL)
  -> touchkey-gpg (WSL wrapper, bash)
       |-> touchkey-notify.exe notify --op sign   (Windows helper: shows the toast)
       '-> gpg.exe (Gpg4win, Windows)            -> security key
     gpg exits -> the helper's stdin closes -> toast removed
```

- `touchkey-gpg` then becomes the Windows `gpg.exe` (`exec`): stdin, stdout,
  stderr, signals and the exit status are exactly those of a direct call.
  Arguments are unchanged except Linux paths under `/mnt/<drive>` (see
  Limitations). It only looks at the option names to decide whether the call
  signs or decrypts.
- The helper keeps the notification while its stdin is open. `gpg` holds the
  write end of that pipe, so the notification cannot outlive the call, however
  it ends. Calls that end within 0.3 s show no notification.
- If the helper is missing or fails, `gpg` runs as if the wrapper were not
  there.
- `touchkey-ssh` (optional, git's `core.sshCommand`) works the same way around
  the Windows `ssh.exe`. It only looks at the last argument, the command git
  asks the server to run: `git-upload-pack` (fetch, pull, clone) or
  `git-receive-pack` (push). The notification names the operation and the
  repository path, e.g. `git push · owner/repo`. Any other `ssh` call passes
  through without a notification. If your fetches use a key that needs no
  touch, notify only for pushes: `git config --global touchkey.sshOps push`.
  For git's calls, `ssh.exe` starts in its own
  Windows folder rather than the WSL directory, so relative paths in
  `ProxyCommand` or `IdentityFile` resolve from there.
- The notification uses the Windows `alarm` scenario by default (sound, shows
  with Do Not Disturb on). Open **Touchkey Notify** from the Start menu to
  switch to the quieter `reminder` style, pick the sound, preview it with the
  play button and save.

## Requirements

- Windows 10 2004 or later, WSL 2 with Windows interop enabled.
- [Gpg4win](https://gpg4win.org) on Windows, with your card working in
  Windows `gpg.exe`.
- The Touchkey Notify app (Windows side; it bundles its .NET runtime). Without
  it gpg still works, without notifications.

## Install

1. **Windows helper**: install
   [Touchkey Notify from the Microsoft Store](https://apps.microsoft.com/detail/9NXCKC9B8K3N),
   or with `winget install -s msstore 9NXCKC9B8K3N`, or build it yourself
   (see [Development](#development)).
2. **WSL side**:

   ```bash
   git clone https://github.com/jorgecuesta/touchkey-notify
   cd touchkey-notify
   ./install.sh
   ```

   This installs `~/.local/bin/touchkey-gpg` and sets it as git's
   `gpg.program`. The previous value is saved and restored on uninstall.

   To also cover `gpg` calls outside git (`pass`, `sops`, plain
   `gpg --decrypt`), run `./install.sh --gpg-shim`. It links
   `~/.local/bin/gpg` to the wrapper, so **every `gpg` call in WSL uses the
   Windows `gpg.exe`** and its keyring. It refuses to replace an existing
   `~/.local/bin/gpg` it did not create.

   To also get notifications for `git fetch`/`pull`/`push` over SSH with a
   FIDO2 key, run `./install.sh --ssh`. It sets git's `core.sshCommand` to
   `~/.local/bin/touchkey-ssh`, which runs the Windows `ssh.exe` (the one that
   can reach a key plugged into Windows). The previous value is saved and
   restored on uninstall. It uses `C:\Program Files\OpenSSH\ssh.exe` (the
   newer Win32-OpenSSH release) when present, else
   `C:\Windows\System32\OpenSSH\ssh.exe`; set `TOUCHKEY_SSH` to use another.

Set `TOUCHKEY_GPG` if `gpg.exe` is not in the default Gpg4win location, and
`TOUCHKEY_HELPER` (the app alias, normally
`/mnt/c/Users/<you>/AppData/Local/Microsoft/WindowsApps/touchkey-notify.exe`)
if your WSL does not append the Windows PATH (`appendWindowsPath=false`).

## Uninstall

```bash
./uninstall.sh
```

Then remove the Windows app from **Settings > Apps** if you no longer need it.

## Limitations

- Programs that run on Windows and call `gpg.exe` directly (Kleopatra,
  Thunderbird) do not go through the wrapper and get no notification.
  Intercepting them would mean sitting between `gpg-agent` and `scdaemon`,
  where the PIN travels; this project deliberately does not do that.
- Operations are detected from option names: `-s`, `-b`, `-d`, `--sign`,
  `--detach-sign`/`--detach-sig`, `--clearsign`, `--decrypt`, and the key
  certification commands (`--sign-key`, `--quick-sign-key`,
  `--quick-add-uid`, ...). Other abbreviations, `--edit-key`, and
  `gpg file.gpg` without an explicit command get no notification.
- When the working directory is under `/mnt/<drive>`, the Windows `gpg.exe`
  cannot open absolute Linux paths, so the wrapper translates them with
  `wslpath -w`: only values of options that take a path (`--output`,
  `--homedir`, ...) and file names that exist. Anywhere else, arguments are
  passed unchanged.
- The notification appears when gpg is asked to sign or decrypt, which can
  be before the key actually waits (for example while the PIN dialog is
  open).
- Windows Smart App Control blocks unsigned builds of the helper. A helper you
  build yourself (`scripts/dev-install.sh`) may be blocked on a machine with
  Smart App Control on; gpg keeps working, without notifications. Use the
  Microsoft Store build, which Microsoft signs.
- Browser passkeys and `ssh` calls outside git show only Windows' own dialog.
- With `--ssh`, the notification stays for the whole `ssh` connection, so a
  long clone keeps it after the touch. It also appears for remotes whose key
  needs no touch.
- Helper versions before 0.2.0 show the signature text for fetch and push; the
  context line still names the operation and the repository.

## Development

```bash
tests/run.sh       # wrapper tests, stub gpg and helper, any Linux
tests/install.sh   # installer tests in a throwaway HOME
```

`scripts/dev-install.sh` builds the helper with the Windows .NET 10 SDK and
registers it from a folder. It needs Windows **Developer Mode**; turn that off
again when you are done.

## Security

See [SECURITY.md](SECURITY.md). Report vulnerabilities privately through
GitHub's "Report a vulnerability" button, not in public issues.

## Privacy

The app collects nothing and has no network access: see [PRIVACY.md](PRIVACY.md).

## License

[MIT](LICENSE)
