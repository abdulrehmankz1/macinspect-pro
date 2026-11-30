# Security Policy

MacInspect Pro runs on a Mac that belongs to someone else (the seller), so the integrity of its readings matters as much as classic security bugs.

## Reporting a vulnerability

Report privately through GitHub: **Security › Report a vulnerability** on this repository. Please don't open a public issue for security problems.

Include the macOS version, Mac model, app version and steps to reproduce. You'll get a reply within 7 days.

## In scope

- Ways to make the app show a false PASS or a better grade than the Mac deserves, such as forged readings, results or reports.
- Anything that makes the app write to the system, run unexpected programs, gain privileges or send data off the Mac.
- Exposure of serial numbers or other identifiers beyond the chosen privacy level.
- Crashes caused by hostile accessories, volume names or command output.

## Out of scope

- A Mac whose seller has disabled System Integrity Protection. The app already warns that readings may be falsified and won't grade it.
- The first-launch Gatekeeper prompt of the unnotarized build.

## Supported versions

Only the latest release receives fixes.
