# FirefliesScreenSaver

A screen saver for Windows, written in Rust: fireflies over a meadow at dusk. Each blinks to its
own beat (some in twos and threes), slowly falls into step with its neighbours, then the meadow
scatters and starts over. They glow yellow green or a warmer yellow, leave a faint
streak as they fly, and light the grass and the pond they pass. The sky darkens from sunset to
night as the moon rises, with shooting stars, the odd bat, drifting seeds and banks of fog. Choose
the look in the settings. The main monitor has the meadow, and any others go dark.

<p align="center">
  <a href="https://github.com/CodeGator/FirefliesScreenSaver/actions/workflows/check.yml?query=branch%3Amain"><img alt="Check status" src="https://img.shields.io/github/actions/workflow/status/CodeGator/FirefliesScreenSaver/check.yml?branch=main&style=flat-square&label=check&labelColor=16222c&logo=github&logoColor=white"></a>
  <a href="https://github.com/CodeGator/FirefliesScreenSaver/releases/latest"><img alt="Latest release" src="https://img.shields.io/github/v/release/CodeGator/FirefliesScreenSaver?style=flat-square&label=release&labelColor=16222c&color=fad21e"></a>
  <a href="LICENSE"><img alt="License: MIT" src="https://img.shields.io/badge/license-MIT-fad21e?style=flat-square&labelColor=16222c"></a>
  <br>
  <img alt="Runs on Windows x64" src="https://img.shields.io/badge/runs%20on-Windows%20x64-fad21e?style=flat-square&labelColor=16222c">
  <img alt="Written in Rust" src="https://img.shields.io/badge/written%20in-Rust-fad21e?style=flat-square&labelColor=16222c&logo=rust&logoColor=white">
</p>

<p align="center">
  <a href="https://github.com/CodeGator/FirefliesScreenSaver/releases/latest"><img alt="Download FirefliesScreenSaver for Windows" height="40" src="https://img.shields.io/badge/Download%20for%20Windows-16222c?style=for-the-badge"></a>
</p>

![Fireflies over a meadow](docs/images/fireflies.png)

## Install

Download the `.msi` from the
[latest release](https://github.com/CodeGator/FirefliesScreenSaver/releases/latest) and run it,
then choose **FirefliesScreenSaver** in Windows' screen saver settings. The
installer is not code-signed, so Windows may warn before running it.

## Build

```powershell
cargo build --release
Copy-Item target\release\FirefliesScreenSaver.exe target\release\FirefliesScreenSaver.scr
```

Copy `FirefliesScreenSaver.scr` somewhere permanent, then right click it and choose
**Install**. Windows runs the file from where it is.

To build the installer (`.msi`), run `tools\build-installer.ps1`. It needs the WiX Toolset v5.
The installer is not code-signed, so Windows may warn before running it.

## Switches

| Switch | Does |
| --- | --- |
| `/s` | Run full screen on the main monitor, and darken the others |
| `/p <handle>` | Draw in the preview box |
| `/c` or none | Show the settings |
| `/x` or `/w` | Remove the Run key entry that older versions added |

## Where things are

| Path | Holds |
| --- | --- |
| `src/meadow.rs` | Where the fireflies fly and when they blink |
| `src/scene.rs`, `src/fireflies.wgsl` | Drawing |
| `src/gpu.rs` | The graphics device |
| `src/saver.rs` | Windows, timer and input |
| `src/solo.rs` | Keeps CodeGator screen savers from running on top of one another |
| `src/startup.rs` | Clears up after the hot corner of older versions |
| `src/host.rs` | Whether the computer is on its battery |
| `src/settings.rs` | The Settings dialog |
| `src/options.rs` | Settings stored in the registry |
| `src/about.rs` | The About window |
| `src/picture.rs` | Saves a picture at each amount: `cargo test --release -- --ignored` |
| `assets/` | The About icon |

## Settings

| Setting | Does |
| --- | --- |
| Quality | Low, Medium or High. Choose a lower one if it stutters or the computer runs hot |
| Fireflies | Few (60), some (110) or many (180) |
| Fall In Step | Never, slowly, usual or quickly |
| Activity | From 1, calm, to 5, lively |
| Go Dark After | 15 minutes, 30 minutes, 1 hour, or never, to protect the display |
| Dim and slow down on battery | Dimmer, and half as much work, while unplugged |

<img alt="The Settings window" src="docs/images/settings.png" width="304">

## Battery

With **Dim and slow down on battery**, the screen saver is dimmer, coarser and draws half as often
while the computer is unplugged.

## License

MIT; see [LICENSE](LICENSE).

Copyright (c) 2026 CodeGator
