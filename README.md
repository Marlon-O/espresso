# Espresso

A macOS menu bar app that keeps your Mac awake, when you ask or when your own rules say so.

Click the cup to keep the Mac awake, and click it again to let it sleep. Right-click (or Control-click) for the menu. A filled cup means the Mac is being kept awake.

## Features

- **Timers.** Keep awake for a set time or until a clock time, with a countdown beside the cup. Settings has a default length for a plain click.
- **Sleep options.** Display, system idle, disk and system sleep, the same as `caffeinate -d -i -m -s`. All are on by default.
- **Lid closed.** Keeps a MacBook running with the lid shut, only on AC power. No admin password needed.
- **Rules.** Stay awake while chosen apps or commands run, while plugged in, or during set hours. The menu always says which rule is active.
- **Battery floor.** Below a level you choose, Espresso turns off and holds every rule back until you charge.
- **Global shortcut and Terminal command.**

Everything beyond the click, timers and basic sleep options is off until you turn it on.

If you turn Espresso off while a rule is active, that rule is paused until it next starts. Turning Espresso on again lifts the pause.

## Terminal

```sh
espresso on              # or: on 45m, on 1h30m, on until 18:00, on forever
espresso off
espresso toggle
espresso status          # add --json for scripts
espresso run -- make     # awake for exactly as long as the command runs
```

`espresso run` passes on the command's exit code, and lets go even if it is killed.

## Install

Needs only Apple's Command Line Tools (`xcode-select --install`), not Xcode.

```sh
scripts/install.sh
```

This builds the app, copies it to `/Applications` and links the command at `~/.local/bin/espresso`. Add `--native` for a quicker build that runs only on your kind of Mac.

It targets macOS 13 and later on Apple silicon and Intel, but has only been run on macOS 27 on Apple silicon.

The app is signed locally rather than with an Apple Developer ID. After a rebuild, macOS may ask you to approve **Start at login** again. A copy downloaded from elsewhere would be blocked by Gatekeeper until approved.

## Development

```sh
scripts/test.sh              # tests
scripts/make-app.sh          # builds build/Espresso.app
```

| Folder | Contents |
|---|---|
| `Sources/EspressoCore` | The logic, with no side effects. `AwakeEngine` decides whether to stay awake |
| `Sources/EspressoApp` | The app: `System` talks to macOS, `UI` is the menu and Settings |
| `Sources/EspressoCLI` | The Terminal command, which talks to the app over a private Unix socket |

Settings are stored in `~/Library/Application Support/Espresso/settings.json`.

The lid override is a single system-wide switch that macOS also uses, and resets when power or displays change. Espresso sets it again every 2 seconds while the option is active. It clears it when it turns off, when you unplug, and when it quits, except while a monitor is attached on AC power: macOS needs the switch on then, and clears it itself afterwards. If Espresso crashes, the override can stay until you open it again or restart.

Unplugging a monitor while the lid is already shut can still drop the Mac into DarkWake. The screen is off, but programs keep running as long as **Prevent system sleep** holds, which the lid option turns on.

## Uninstall

Turn off **Start at login**, quit Espresso, then:

```sh
rm -rf /Applications/Espresso.app ~/.local/bin/espresso ~/Library/Application\ Support/Espresso
```

## Credit

Inspired by [Caffeinate](https://github.com/LennardKittner/Caffeinate) by Lennard Kittner. Espresso is a separate implementation. The lid-closed method comes from [pull request 7](https://github.com/LennardKittner/Caffeinate/pull/7) on that project.

## License

[MIT](LICENSE)
