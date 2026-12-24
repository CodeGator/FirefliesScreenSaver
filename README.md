# FirefliesScreenSaver

A screen saver for Windows, written in Rust: fireflies over a meadow at dusk. Each blinks to its
own beat, slowly falls into step with its neighbours, then the meadow scatters and starts over.
Each monitor has a meadow of its own.

![Fireflies over a meadow](docs/images/fireflies.png)

## Build

```powershell
cargo build --release
Copy-Item target\release\FirefliesScreenSaver.exe target\release\FirefliesScreenSaver.scr
```

Copy `FirefliesScreenSaver.scr` somewhere permanent, then right click it and choose
**Install**. Windows runs the file from where it is.

To build the installer (`.msi`), run `tools\build-installer.ps1`. It needs the WiX Toolset v5.
The installer is not code-signed, so Windows may warn before running it.

## Settings

| Setting | Does |
| --- | --- |
| Quality | Low, Medium or High. Choose a lower one if it stutters or the computer runs hot |
| Fireflies | Few (60), some (110) or many (180) |
| Fall In Step | Never, slowly, usual or quickly |
| Activity | From 1, calm, to 5, lively |
| Go Dark After | 15 minutes, 30 minutes, 1 hour, or never, to protect the display |
| Hot Corner | Resting the mouse here starts the screen saver |
| Cold Corner | Resting the mouse here keeps Windows from starting it |
| Corner Wait | How long the mouse rests before the hot corner acts |
| Not while something is full screen | The hot corner waits during full screen programs and presentations |
| Dim and slow down on battery | Dimmer, and half as much work, while unplugged |

<img alt="The Settings window" src="docs/images/settings.png" width="304">

## Switches

| Switch | Does |
| --- | --- |
| `/s` | Run full screen on every monitor |
| `/p <handle>` | Draw in the preview box |
| `/c` or none | Show the settings |
| `/w` | Watch the hot corner |
| `/x` | Remove the Run key entry, for the uninstaller |

## Hot corner

Choose a corner in Settings and press OK. A small background process (`/w`) then watches the mouse,
and is added to your Run key so that it starts when you sign in. Choosing "Off" for both corners
removes it, and so does uninstalling, for the person who uninstalls. Starting the screen saver this
way does not lock the computer.

Only one CodeGator screen saver runs at a time, so two hot corners on the same spot start just one.
If Windows then starts its own screen saver, the one from the hot corner makes way for it.

## Battery

With **Dim and slow down on battery**, the screen saver is dimmer, coarser and draws half as often
while the computer is unplugged.

## Where things are

| Path | Holds |
| --- | --- |
| `src/meadow.rs` | Where the fireflies fly and when they blink |
| `src/scene.rs`, `src/fireflies.wgsl` | Drawing |
| `src/gpu.rs` | The graphics device |
| `src/saver.rs` | Windows, timer and input |
| `src/solo.rs` | Keeps CodeGator screen savers from running on top of one another |
| `src/hotspot.rs` | The hot corner watcher |
| `src/host.rs` | Whether the computer is on its battery |
| `src/settings.rs` | The Settings dialog |
| `src/options.rs` | Settings stored in the registry |
| `src/about.rs` | The About window |
| `src/picture.rs` | Saves a picture at each amount: `cargo test --release -- --ignored` |

## License

MIT; see [LICENSE](LICENSE).

Copyright (c) 2026 CodeGator
