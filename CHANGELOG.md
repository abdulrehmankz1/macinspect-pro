# Changelog

All notable changes to this project are documented here. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and versions follow [Semantic Versioning](https://semver.org/).

## [1.0.1] - 2026-12-01

### Fixed
- The app now has its own icon in Finder, the Dock and Launchpad instead of the generic placeholder.

## [1.0.0] - 2026-12-01

### Added
- One-click **Start Test**: automatic diagnostics, optional performance tests, then guided hands-on tests.
- Hardware identification for MacBook Air and MacBook Pro models from 2017 to 2023, with CPU/GPU core verification against real configurations.
- Battery health, cycles and condition, plus authenticity hints: original-capacity match, battery age and cycle-count plausibility.
- SSD capacity, SMART status, read/write benchmarks and optional `smartctl` wear log (off by default).
- Guided tests for display, every keyboard key, trackpad, speakers, microphone, camera and ports.
- Physical inspection checklist with case-serial matching.
- Security and ownership checks: Activation Lock, MDM, Automated Device Enrollment, profiles, Remote Management, SIP, Gatekeeper, FileVault, Secure Boot.
- CPU, memory, Metal GPU and sustained-load benchmarks with thermal and fan monitoring.
- Buyer grade (A+ to F, or Incomplete) with rule-based caps, purchase recommendation and PDF report with serial privacy.
- Demo Mode with seven clearly labelled simulated MacBooks.
- CI build of a universal app and tagged releases with SHA-256 checksums.
