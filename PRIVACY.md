# Privacy policy

Touchkey Notify (the Windows app and the WSL scripts in this repository) does
not collect, store, transmit or share personal information.

- **No network access.** Neither component connects to the internet or to
  any server. There is no telemetry, analytics, crash reporting or advertising.
- **What the app shows.** While `gpg` waits for a security key touch, the app
  shows a Windows notification with the kind of operation (sign or decrypt),
  the program that called `gpg`, the repository folder name and the last
  characters of the key ID. With the optional SSH wrapper, while `git` fetches
  or pushes over SSH it shows the operation and the repository path of the
  remote. This text is built on your computer, is handed only to the Windows
  notification system, and is removed when `gpg` or `ssh` finishes.
- **What the app never sees.** PINs, private keys, and the data being signed or
  decrypted never pass through the app.
- **What the app stores.** Only your chosen notification style and sound, in
  the app's local settings on your computer. Uninstalling the app removes them.

Questions: open an issue at
<https://github.com/jorgecuesta/touchkey-notify/issues>.

Last updated: 2026-12-08.
