# MacInspect Pro

A native macOS app for inspecting a used MacBook **before you buy it**. It runs on the Mac being inspected, collects hardware, battery, storage and security facts, runs safe time-boxed benchmarks, guides you through physical tests, and produces a purchase recommendation with a shareable PDF report.

Requires macOS 12 Monterey or later. Universal binary (Apple Silicon + Intel).

## Features

- **Hardware verification**: model identifier, chip, exact CPU (P/E) and GPU core counts, memory, storage and macOS version, compared against a built-in catalog of MacBook Air/Pro models from 2017 to 2023.
- **Battery**: cycle count, design vs. current capacity, macOS condition, charging state, temperature and power adapter.
- **SSD**: capacity, free space, SMART status, TRIM, optional NVMe health log from a user-installed `smartctl` (off by default, enabled in Settings), plus sequential read/write benchmarks.
- **Performance**: CPU single- and multi-core, memory bandwidth, Metal GPU compute (checked against a CPU reference), and a sustained-load stability test with thermal state tracking.
- **Security and ownership**: Activation Lock indicator, MDM / Automated Device Enrollment, configuration profiles, Remote Management, SIP, Gatekeeper, FileVault and Secure Boot, with step-by-step ownership verification guidance.
- **Guided manual tests**: display (solid colors, dead pixels, uniformity, brightness, flicker, retention), every keyboard key, trackpad and Force Touch, camera, microphone, speakers, headphones, ports, Wi-Fi and Bluetooth.
- **Purchase recommendation**: rule-based verdict (Good to consider / Buy after verification / Negotiate price / Do not buy yet), plain-language reasons, and an informational score.
- **Reports**: multi-page PDF and plain-text summary, with serial number privacy options (hidden, last 4 characters, full).
- **Demo Mode**: seven simulated MacBook Pro profiles for demos and UI review, clearly labelled as simulated data.

## Honest limitations

- Software cannot detect every defect. Repairs, non-genuine parts, liquid damage, hinge wear and intermittent faults may be invisible to any diagnostic tool.
- The Activation Lock reading is a local indicator. Only the seller removing the Mac from their Apple Account, followed by an erase and an online Setup Assistant, proves the Mac is unlocked.
- An organization can still assign a Mac through Apple Business/School Manager after it looks unmanaged. Software cannot prove a permanent MDM release.
- macOS exposes only a pass/fail SSD SMART status. The full NVMe log is available only when `smartctl` is installed and enabled in Settings; because it lives in a user-writable location on the inspected Mac, its readings are labeled as unverifiable and never upgrade SSD health to PASS on their own.
- Firmware password (Intel) and Secure Boot policy (Apple Silicon) need root or Recovery, so they show as **UNKNOWN** when they can't be read.
- Statuses: **PASS**, **WARNING**, **FAIL**, **UNKNOWN** (should be readable on this Mac but couldn't be read), **NOT TESTED** (not run or skipped) and **NOT SUPPORTED** (feature not present on this model). Only PASS counts as passed.
- Touch ID, the power button and system-handled media keys can't be captured. These become manual confirmations.
- RAM cell errors need a dedicated boot-time memory tester. The app verifies installed capacity and bandwidth only.

## Project structure

```
App/MacInspectPro/            SwiftUI + AppKit app (MVVM): store, design system, feature screens, interactive tests
Packages/MacInspectKit/       Swift package with all logic, unit-tested
  Core/                       Shared models and contracts
  Probes/ Parsing/            Live data collection and fixture-tested parsers
  Catalog/ Evaluation/        Model specs and snapshot-to-result evaluators
  Benchmarks/                 CPU, memory, SSD, Metal and stability runners
  Decision/                   Purchase decision engine
  Report/                     PDF and plain-text reports
  Demo/                       Simulated demo profiles
  Privacy/                    Serial number redaction
docs/                         Architecture and code-signing notes
project.yml                   XcodeGen project definition
.github/workflows/build.yml   CI: tests, universal build, artifact
```

See [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) for the data flow and module contracts.

## Continuous integration

Every push to `main`, every pull request and every manual run starts the **Build macOS App** workflow on a `macos-15` runner (Xcode 16, Swift 6). The workflow:

1. Runs the `MacInspectKit` unit tests (`swift test`).
2. Generates the Xcode project with XcodeGen.
3. Builds a universal (arm64 + x86_64) Release app.
4. Ad-hoc signs the app, zips it and uploads it as an artifact (kept for 30 days), together with the test and build logs.

### Run the workflow

- **Automatically:** push to the `main` branch.
- **Manually:** open the repository's **Actions** tab, select **Build macOS App**, click **Run workflow**, choose the branch and confirm.

### Download on the Mac you're inspecting (no sign-in, no USB)

Pushing a version tag (for example `git tag v1.0.0 && git push origin v1.0.0`) builds the app and publishes it on the repository's **Releases** page. On the seller's Mac, open Safari and go to:

```
https://github.com/<owner>/macinspect-pro/releases/latest/download/MacInspectPro.zip
```

1. Safari downloads and unzips it to **Downloads**, giving **MacInspect Pro.app**.
2. Open it. Because it isn't notarized, macOS blocks the first launch:
   - macOS 14 or earlier: right-click the app, choose **Open**, then **Open**.
   - macOS 15 or later: double-click once, then open **System Settings › Privacy & Security** and click **Open Anyway**.
3. Click **Start Test**. Automatic checks run first, then the performance tests (optional checkbox), then the app opens the hands-on tests.
4. When you're done, export the PDF and AirDrop it to your phone, then move the app and the zip to the Trash. The app saves no results on the Mac.

### Download a build from Actions (developers)

1. Open **Actions** and click the run you want (green check = success).
2. Under **Artifacts**, download **MacInspectPro-&lt;commit sha&gt;**. GitHub delivers a `.zip`.
3. Unzip it (you may need to unzip twice: the artifact contains `MacInspectPro.zip`), which gives you **MacInspect Pro.app**.
4. Move the app to `/Applications` (optional).
5. The app is ad-hoc signed and not notarized, so Gatekeeper blocks a normal double-click on first launch. Use one of these:
   - Right-click (or Control-click) the app, choose **Open**, then confirm with **Open**.
   - Or remove the quarantine flag in Terminal:
     ```sh
     xattr -dr com.apple.quarantine "MacInspect Pro.app"
     ```

To distribute without these steps, set up Developer ID signing and notarization as described in [docs/SIGNING.md](docs/SIGNING.md).

## Building locally on a Mac

Requirements: Xcode 16 or later, Homebrew.

```sh
brew install xcodegen
xcodegen generate
open MacInspectPro.xcodeproj
```

Select the **MacInspectPro** scheme and run. Run the package tests from the command line with:

```sh
swift test --package-path Packages/MacInspectKit
```

## Demo Mode

Demo Mode replaces the live probes and benchmarks with one of seven simulated MacBook Pro profiles (2017 Intel 13", 2019 Intel 16", 2020 M1 13", 2021 M1 Pro 14", 2021 M1 Max 16", 2023 M2 Pro 14", 2023 M3 Pro 14"). Together they cover every recommendation path, including a worn battery with a failing butterfly keyboard, MDM enrollment, Activation Lock still enabled, pending manual tests and a clean machine. The same evaluators and decision engine run on simulated data.

Simulated data is always marked: the app shows a **SIMULATED DATA** banner, demo serial numbers start with `DEMO`, and every page of a PDF report carries a diagonal SIMULATED DATA watermark. Never use a demo report for a real purchase.

## Privacy

- All diagnostics run locally on the Mac being inspected. The app makes no network requests, and nothing is uploaded or sent anywhere.
- No root access is requested. Probes are read-only and use a fixed allowlist of system tools.
- The camera preview and microphone sample stay in memory and are never recorded to disk.
- The disk benchmark writes a temporary file and always deletes it, including when the test is cancelled or fails.
- Inspection results are never saved to disk between launches. The app runs on the seller's Mac, so a saved file could be edited to fake a clean report; every launch requires a fresh live scan before a report can be exported.
- Bring your own copy of the app (for example on a USB drive) rather than using one already installed on the Mac you are inspecting.
- Reports mask the serial number by default. You choose whether it is hidden, partly shown or shown in full.
