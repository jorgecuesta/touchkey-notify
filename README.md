# touchkey-notify

A Windows notification that tells you to **touch your security key** while
`gpg` is waiting for it, for people who run `git` and `gpg` inside **WSL** with
an OpenPGP smartcard (for example a YubiKey with touch policy enabled) that is
plugged into Windows.

Without it, a signature that waits for a touch shows nothing on screen: the
only hint is the blinking key, and the command eventually fails with
`gpg: signing failed: Timeout`.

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

1. **Windows helper**: install Touchkey Notify from the Microsoft Store
   (link to be added once the listing is approved), or build it yourself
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
- FIDO2 / passkey prompts (browsers, `ssh` with `-sk` keys) already show a
  Windows dialog and are out of scope.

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
