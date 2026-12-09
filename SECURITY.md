# Security policy

## Reporting a vulnerability

Use GitHub's private vulnerability reporting ("Security" tab > "Report a
vulnerability"). Please do not open a public issue for security problems.

## Threat model

touchkey-notify sits in the path of every signature and decryption you make
from WSL, so it is written to be small enough to audit:

- `bin/touchkey-gpg` never reads, stores or logs key material, PINs, or the
  data passed to `gpg`. It inspects option names only, and hands standard
  streams to `gpg.exe` unchanged. Arguments are passed unchanged too, except,
  when the working directory is under `/mnt/<drive>`, Linux paths given to
  path options or as existing file names, which are translated with
  `wslpath -w`.
- For the notification text, the wrapper reads its parent process's command
  name and first subcommand (`/proc/$PPID/cmdline`, e.g. `git commit`), the
  repository folder name, and the key ID given to gpg with `-u`. Commit
  messages and signed data are not shown. Names are reduced to letters,
  digits, `.`, `_` and `-` before they reach the Windows command line.
- That line is a hint to tell requests apart, not proof of what is being
  signed: a repository can be named to look like another one. Your touch
  approves whatever `gpg` was asked to sign.
- `bin/touchkey-ssh` (optional) never reads keys, PINs or the data passed
  through `ssh`, and hands arguments and standard streams to `ssh.exe`
  unchanged. It reads only the last argument, the remote command git builds
  (`git-upload-pack '<path>'` or `git-receive-pack '<path>'`), and shows the
  operation and that path, reduced to letters, digits, `.`, `_`, `-` and `/`
  and cut to 60 characters. The path comes from the remote URL, so the same
  caveat applies: it is a hint, not proof of where you are pushing.
- The Windows helper receives only the kind of operation (`sign`, `decrypt`,
  `fetch` or `push`) and that one line of context. It reads its stdin solely to detect end of file and discards
  the bytes; the wrapper never writes to that pipe.
- The helper's command alias (`touchkey-notify.exe notify`) is a local,
  unauthenticated entry point: any program running as you can show a
  notification with it, as it could with any other notification. It receives
  no secrets; the helper strips control characters and limits the line to 120
  characters.
- Notification text (operation, caller, repository name or path, key ID suffix) is
  handed to the Windows notification platform, so it can appear on the lock
  screen or in a screen share while gpg waits.
- Neither component talks to the network.
- Settings are stored in the app's per-user local settings.
- The project does not hook `gpg-agent`, `scdaemon` or `pinentry`.

## Releases and signatures

- Commits are signed with OpenPGP; the repository requires signed commits on
  `main`. Releases are built only from tags that point to a commit on `main`.
- Release files are built by GitHub Actions from the tagged commit and carry a
  `SHA256SUMS` file and a GitHub build provenance attestation (Sigstore). Check
  a download with `gh attestation verify <file> --repo <owner>/touchkey-notify`.
- The Windows app is distributed through the Microsoft Store, which signs it.
  The `.msix` attached to a release is unsigned: it is the exact file submitted
  to the Store, kept for verification, and installs only with Windows
  Developer Mode.

## Supported versions

Only the latest release receives fixes.
