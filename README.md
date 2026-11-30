# MacInspect Pro

**Inspect a used MacBook before you pay for it.**

MacInspect Pro is a native macOS app you run on the MacBook you're thinking of buying. It reads the hardware, battery, SSD and security state, runs short performance tests, walks you through hands-on checks of the screen, keyboard, speakers and ports, and ends with a clear grade, a purchase recommendation and a PDF report. Everything runs on that Mac. Nothing is uploaded.

[![Build macOS App](https://github.com/abdulrehmankz1/macinspect-pro/actions/workflows/build.yml/badge.svg)](https://github.com/abdulrehmankz1/macinspect-pro/actions/workflows/build.yml)
[![Latest release](https://img.shields.io/github/v/release/abdulrehmankz1/macinspect-pro?label=release)](https://github.com/abdulrehmankz1/macinspect-pro/releases/latest)
![macOS 12+](https://img.shields.io/badge/macOS-12%2B-000000?logo=apple)
![Swift 6](https://img.shields.io/badge/Swift-6-F05138?logo=swift&logoColor=white)
![Universal](https://img.shields.io/badge/Apple%20silicon%20%2B%20Intel-universal-555)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue)](LICENSE)

![MacInspect Pro dashboard with an A+ grade](docs/images/dashboard-grade-aplus.png)

<sub>UI previews on this page are rendered from the app's SwiftUI source with Demo Mode data, so fonts and icons are close approximations. They will be replaced with screenshots of the running app.</sub>

---

## Download

Open this link in Safari **on the MacBook you're inspecting**. No account, no USB drive needed:

```
https://github.com/abdulrehmankz1/macinspect-pro/releases/latest/download/MacInspectPro.zip
```

Supports MacBook Air and MacBook Pro models from 2017 to 2023 (Intel, M1, M2 and M3 families) on macOS 12 Monterey or later.

> **First launch:** the app is not notarized by Apple yet, so macOS asks for confirmation once.
> - macOS 14 or earlier: right-click **MacInspect Pro** › **Open** › **Open**.
> - macOS 15 or later: double-click once, then go to **System Settings › Privacy & Security** and click **Open Anyway**.
>
> Each release includes `MacInspectPro.zip.sha256` so you can verify the download.

## How an inspection works

| Step | What happens | Time |
|---|---|---|
| 1. **Start Test** | One click reads the hardware, battery, SSD, Wi-Fi, Bluetooth, thermal and security state. | ~30 s |
| 2. Performance tests | CPU, GPU (Metal), memory and SSD speed. Optional, and you can skip them at any time. | ~1 min |
| 3. Hands-on tests | The app guides you through the screen, every key, trackpad, speakers, microphone, camera, ports and a physical checklist. Pass stays locked until the app has seen the evidence. | 10–20 min |
| 4. Result | A grade from A+ to F, a recommendation and a PDF report you can AirDrop to your phone. | — |

When you're done, move the app and the zip to the Trash. The app keeps no results on the seller's Mac.

## Screenshots

| | |
|---|---|
| ![Start screen](docs/images/start-screen.png) | ![Dashboard in dark mode](docs/images/dashboard-dark.png) |
| **Start Test** — one click to begin | **Dashboard** — grade, progress and anything that needs attention |
| ![Physical inspection](docs/images/hardware-physical.png) | ![Keyboard test](docs/images/keyboard-test.png) |
| **Physical inspection** — serial match and repair signs | **Keyboard** — every key, with stuck-key and double-typing detection |
| ![Display tests](docs/images/display-test-pane.png) | ![Security](docs/images/security.png) |
| **Display** — guided full-screen pixel and backlight tests | **Security** — Activation Lock, MDM and how to verify ownership |
| ![Inspection report](docs/images/inspection-report.png) | ![PDF report](docs/images/pdf-page1.png) |
| **Report** — recommendation, reasons and outstanding checks | **PDF export** — shareable, with serial number privacy |

## What it checks

| Area | Read automatically | Checked with you |
|---|---|---|
| **Hardware** | Model, chip, CPU performance/efficiency cores, GPU cores, memory, storage and macOS, compared with Apple's real configurations for that model | Serial on the bottom case matches the software serial |
| **Battery** | Cycle count, health, condition, charging, temperature, adapter; whether capacity matches the model's original battery; battery age and cycle-count plausibility | — |
| **SSD** | Capacity, free space, SMART status, TRIM, read/write speed; optional detailed wear log via `smartctl` | — |
| **Display** | Built-in panel, resolution, refresh rate | Solid colours, dead and stuck pixels, uniformity and backlight bleed, brightness, flicker, image retention |
| **Keyboard & trackpad** | — | Every key with stuck-key and double-typing detection, backlight, full trackpad surface, clicks, gestures, Force Touch |
| **Audio & camera** | Built-in devices present | Left/right speakers, headphone jack, microphone record and playback, camera preview |
| **Ports & wireless** | Thunderbolt buses, SD reader, Wi-Fi and Bluetooth state | Each USB-C/Thunderbolt port, HDMI, SD card, MagSafe charging, external display, Bluetooth device |
| **Performance & thermal** | CPU single/multi-core, memory bandwidth, Metal GPU (verified against a CPU reference), sustained-load stability, thermal state, fans | — |
| **Security & ownership** | Activation Lock, MDM and Automated Device Enrollment, configuration profiles, Remote Management, SIP, Gatekeeper, FileVault, Secure Boot | Erase and online Setup Assistant (see below) |
| **Physical condition** | — | Bottom-case screws, liquid damage signs, hinge, dents and bends, keyboard and palm-rest wear, charger and cable |

## The buyer grade

Every inspection ends with a grade and one plain sentence telling you what to do next.

| Grade | Score | Meaning |
|---|---|---|
| **A+** | 90–100 | Passed every check that could be run. Requires a *Good to consider* recommendation. |
| **A** | 80–89 | Good condition with minor notes. |
| **B** | 70–79 | Usable, but has issues worth a lower price. |
| **C / D** | 50–69 | Significant issues. Negotiate hard or walk away. |
| **F** | < 50 | Too many problems, or a critical failure. |
| **Incomplete** | — | Not enough was checked to grade this Mac yet. |

The score only sets the starting grade. Rules then cap it, so a high score can never hide a serious problem:

- Activation Lock on, MDM or Automated Device Enrollment, or a failing SSD → **F**.
- Ownership not confirmed, system protections disabled, or fewer than 90% of checks completed → **Incomplete**.
- The grade can never be better than the recommendation allows. Every cap is listed in the report with its reason.

A grade summarises what the software and your hands-on checks found. It is not a guarantee.

### Status meanings

| Status | Meaning |
|---|---|
| **PASS** | Checked, and fine. |
| **WARNING** | Checked, with something to note or negotiate. |
| **FAIL** | Checked, and a defect or blocker was found. |
| **UNKNOWN** | This Mac should report it, but the reading failed. Verify by hand. |
| **NOT TESTED** | Not run yet, or skipped. |
| **NOT SUPPORTED** | This model doesn't have the feature. |

Only PASS counts as passed.

## Ownership locks: what to do before paying

Software can show local warning signs. It cannot prove that Activation Lock or company management is permanently gone. Do this in front of the seller:

1. The seller signs out of their Apple Account with **Find My** turned off (or removes the Mac at icloud.com/find).
2. Erase the Mac: **Erase All Content and Settings**, or erase and reinstall from macOS Recovery.
3. Run Setup Assistant **connected to Wi-Fi**.

If an **Activation Lock** screen asks for the previous owner's Apple Account, or a **Remote Management** screen appears, do not buy. On Intel Macs, also check that macOS Recovery doesn't ask for a firmware password.

## Limitations

- Software can't see every defect. Replaced screens, third-party parts, earlier repairs and liquid damage are only found by the hands-on checks.
- Battery authenticity checks are hints for questions to ask, not proof. Battery manufacture dates are read on Intel Macs only.
- macOS only exposes a pass/fail SMART status. The detailed NVMe log needs `smartctl` (off by default, enabled in Settings). Because that tool lives in a user-writable folder, its readings can lower the SSD verdict but never raise it to PASS on their own.
- Firmware password and Apple silicon Secure Boot policy need Recovery to read, so they show as UNKNOWN.
- Touch ID, the power button and system-handled media keys can't be captured and become manual confirmations.
- RAM cell errors need a boot-time memory tester. The app verifies installed capacity and bandwidth.
- If the seller has disabled System Integrity Protection, readings could be falsified. The app flags this and won't grade the Mac.

## Privacy and safety

- **Local only.** No network requests, no analytics, no accounts.
- **Read-only.** No root access, nothing changed on the Mac. Only a fixed list of Apple system tools is used, with fixed arguments.
- **Nothing stored.** Results live only while the app is open. A saved file on the seller's Mac could be edited to fake a clean report, so every launch needs a fresh scan before export.
- **Serial number privacy.** Reports mask the serial by default. You choose hidden, last 4 characters, or full.
- **Camera and microphone** stay in memory and are never recorded to disk.
- **Disk benchmark** uses a temporary file that is removed as soon as it's opened, so nothing is left behind even if the app quits.

## Demo Mode

Settings › Demo Mode replaces live readings with one of seven simulated MacBooks (2017 to 2023, from a clean A+ M2 Pro to an MDM-locked M1 Max), so you can explore every screen and report without a real inspection. Simulated data is always labelled: a purple **SIMULATED DATA** banner in the app, `DEMO` serial numbers, and a watermark on every PDF page. Never use a demo report for a real purchase.

## Build from source

Requires a Mac with Xcode 16 or later and Homebrew.

```sh
git clone https://github.com/abdulrehmankz1/macinspect-pro.git
cd macinspect-pro
brew install xcodegen
xcodegen generate
open MacInspectPro.xcodeproj
```

Run the unit tests:

```sh
swift test --package-path Packages/MacInspectKit
```

### Continuous integration

The **Build macOS App** workflow runs on every push to `main` and every pull request on a `macos-15` runner. It runs the unit tests, generates the project with a pinned, checksum-verified XcodeGen, builds a universal Release app, signs it ad-hoc with the hardened runtime and uploads the zip as a workflow artifact. Pushing a tag such as `v1.0.1` also publishes the zip and its SHA-256 checksum on the Releases page.

Developer ID signing and notarization (which removes the first-launch prompt) are described in [docs/SIGNING.md](docs/SIGNING.md).

### Project structure

```
App/MacInspectPro/            SwiftUI + AppKit app: store, design system, screens, interactive tests
Packages/MacInspectKit/       Swift package with all inspection logic, unit-tested
  Core/                       Shared models: statuses, results, snapshot, grade
  Probes/ Parsing/            Read-only data collection and fixture-tested parsers
  Catalog/                    2017–2023 MacBook Air/Pro specifications
  Evaluation/                 Turns raw readings into PASS/WARNING/FAIL results
  Benchmarks/                 CPU, memory, SSD, Metal and stability tests
  Decision/                   Recommendation and grade engine
  Report/                     PDF and plain-text reports
  Demo/                       Simulated profiles
docs/                         Architecture, code signing and README images
project.yml                   XcodeGen project definition
```

See [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) for the data flow and design decisions.

## Contributing

Bug reports, model data corrections and pull requests are welcome. Please read [CONTRIBUTING.md](CONTRIBUTING.md) first. To report a security issue privately, see [SECURITY.md](SECURITY.md). Changes are listed in [CHANGELOG.md](CHANGELOG.md).

## License

MIT © 2026 abdulrehmankz1. See [LICENSE](LICENSE).

MacInspect Pro is an independent project and is not affiliated with or endorsed by Apple Inc. Mac, MacBook, MacBook Air, MacBook Pro, macOS, Apple silicon, Touch ID, MagSafe and FaceTime are trademarks of Apple Inc.
