# Contributing to MacInspect Pro

Thanks for helping make used-Mac buying safer.

## Ground rules

- **Never fake a result.** A check is PASS only when there is real evidence. Unreadable data is UNKNOWN, a missing feature is NOT SUPPORTED, and anything not run is NOT TESTED.
- **Read-only, local only.** No root, no system changes, no network requests, no new executables outside the allowlist in `Probes/AllowedCommand.swift`.
- **Privacy first.** Never log or store serial numbers, hardware addresses or network names. Mark identifying evidence as sensitive.
- **Honest wording.** Replaced is not the same as defective. Phrase repair hints as questions for the seller.

## Development

Requires a Mac with Xcode 16+ and Homebrew:

```sh
brew install xcodegen
xcodegen generate
open MacInspectPro.xcodeproj
swift test --package-path Packages/MacInspectKit
```

- Swift 6 language mode with strict concurrency; deployment target macOS 12. Guard newer APIs with `if #available`.
- Put inspection logic in `Packages/MacInspectKit` with unit tests. Parsers are tested against fixtures in `Tests/MacInspectKitTests/Fixtures` (sanitised: no real serials or addresses).
- Keep comments to one line and reuse the existing design system components.

## Model data

Corrections to `Catalog/MacCatalog+Models.swift` (core counts, memory and storage options, ports, battery capacity) are very welcome. Please link a source such as Apple's technical specifications page.

## Pull requests

1. Fork and create a branch from `main`.
2. Make sure CI passes (unit tests and the universal build).
3. Describe what changed and how you tested it, ideally on real hardware with the Mac model and macOS version.
