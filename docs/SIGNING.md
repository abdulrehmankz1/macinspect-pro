# Code Signing & Notarization

The CI artifact is **ad-hoc signed** (`codesign --sign -`). It runs on any Mac, but Gatekeeper treats it as coming from an unidentified developer, so first launch needs right-click > Open or `xattr -dr com.apple.quarantine "MacInspect Pro.app"`. This document explains how to ship a build that opens normally.

## Why the current artifact is ad-hoc signed

- Developer ID signing needs a paid Apple Developer Program membership and a private signing key. That key must never be committed to the repository.
- The default workflow has to run for every contributor and every pull request, and forks never receive repository secrets.
- Ad-hoc signing still gives the universal binary a valid code signature (required on Apple Silicon), so the app is fully testable.

Developer ID signing and notarization are an optional extra job, enabled only when the secrets below are present.

## 1. Developer ID Application certificate

1. Enroll in the Apple Developer Program.
2. In Xcode > Settings > Accounts > Manage Certificates (or at developer.apple.com > Certificates), create a **Developer ID Application** certificate. This is the type used outside the Mac App Store. Do not use "Apple Development" or "Mac App Distribution".
3. In Keychain Access, export the certificate **with its private key** as a `.p12` file protected by a strong password.
4. Your signing identity looks like `Developer ID Application: Your Name (TEAMID1234)`.

## 2. Hardened Runtime and entitlements

Notarization requires the Hardened Runtime (`ENABLE_HARDENED_RUNTIME: YES` is already set in `project.yml`). With the Hardened Runtime, camera and microphone access must be declared as entitlements, or the system denies access without asking:

| Entitlement | Why |
|---|---|
| `com.apple.security.device.camera` | Live FaceTime camera preview test |
| `com.apple.security.device.audio-input` | Microphone record-and-playback test |

XcodeGen writes both to `App/MacInspectPro/Resources/MacInspectPro.entitlements`. The matching usage strings (`NSCameraUsageDescription`, `NSMicrophoneUsageDescription`) are in `Info.plist`. The app is not sandboxed and requests no other entitlements.

Because CI builds with `CODE_SIGNING_ALLOWED=NO`, pass the entitlements explicitly when signing:

```sh
codesign --force --options runtime --timestamp \
  --entitlements App/MacInspectPro/Resources/MacInspectPro.entitlements \
  --sign "Developer ID Application: Your Name (TEAMID1234)" \
  "MacInspect Pro.app"
codesign --verify --strict --verbose=2 "MacInspect Pro.app"
```

## 3. Notarization

Notarization uploads the signed app to Apple's automated malware check. It does not upload any user data. Use an **App Store Connect API key** (App Store Connect > Users and Access > Integrations > Keys, role "Developer"). Note the Key ID and Issuer ID and download the `.p8` file (it can be downloaded only once).

```sh
ditto -c -k --keepParent "MacInspect Pro.app" MacInspectPro-notarize.zip
xcrun notarytool submit MacInspectPro-notarize.zip \
  --key AuthKey_ABC123XYZ.p8 --key-id ABC123XYZ --issuer 00000000-0000-0000-0000-000000000000 \
  --wait
xcrun stapler staple "MacInspect Pro.app"
spctl --assess --type execute --verbose "MacInspect Pro.app"
```

`--wait` blocks until Apple returns `Accepted` or `Invalid`. If it fails, `xcrun notarytool log <submission-id> ...` shows why. `stapler staple` attaches the ticket so the app also opens offline. Zip the app again **after** stapling for distribution.

## 4. GitHub Actions secrets

Add these under the repository's **Settings > Secrets and variables > Actions > New repository secret**:

| Secret | Value |
|---|---|
| `MACOS_CERTIFICATE_P12_BASE64` | `base64 -i DeveloperID.p12 \| pbcopy` |
| `MACOS_CERTIFICATE_PASSWORD` | Password used when exporting the `.p12` |
| `MACOS_SIGNING_IDENTITY` | `Developer ID Application: Your Name (TEAMID1234)` |
| `KEYCHAIN_PASSWORD` | Any random string for the temporary CI keychain |
| `ASC_API_KEY_P8_BASE64` | `base64 -i AuthKey_ABC123XYZ.p8 \| pbcopy` |
| `ASC_API_KEY_ID` | Key ID, e.g. `ABC123XYZ` |
| `ASC_API_ISSUER_ID` | Issuer ID (UUID) |

## 5. Optional signed job (example)

Add this job to `.github/workflows/build.yml`. It reuses the unsigned app from the `build` job, signs and notarizes it, and is skipped when the secrets are missing (for example on forks).

```yaml
  sign-and-notarize:
    needs: build
    runs-on: macos-15
    if: github.event_name != 'pull_request'
    env:
      HAS_SIGNING: ${{ secrets.MACOS_CERTIFICATE_P12_BASE64 != '' }}
    steps:
      - uses: actions/checkout@v4

      - name: Generate entitlements file
        if: env.HAS_SIGNING == 'true'
        run: brew install xcodegen && xcodegen generate

      - uses: actions/download-artifact@v4
        if: env.HAS_SIGNING == 'true'
        with:
          name: MacInspectPro-${{ github.sha }}

      - name: Import certificate
        if: env.HAS_SIGNING == 'true'
        env:
          P12: ${{ secrets.MACOS_CERTIFICATE_P12_BASE64 }}
          P12_PASSWORD: ${{ secrets.MACOS_CERTIFICATE_PASSWORD }}
          KEYCHAIN_PASSWORD: ${{ secrets.KEYCHAIN_PASSWORD }}
        run: |
          KEYCHAIN="$RUNNER_TEMP/signing.keychain-db"
          echo "$P12" | base64 --decode > "$RUNNER_TEMP/cert.p12"
          security create-keychain -p "$KEYCHAIN_PASSWORD" "$KEYCHAIN"
          security set-keychain-settings -lut 21600 "$KEYCHAIN"
          security unlock-keychain -p "$KEYCHAIN_PASSWORD" "$KEYCHAIN"
          security import "$RUNNER_TEMP/cert.p12" -P "$P12_PASSWORD" -A -t cert -f pkcs12 -k "$KEYCHAIN"
          security set-key-partition-list -S apple-tool:,apple: -k "$KEYCHAIN_PASSWORD" "$KEYCHAIN"
          security list-keychains -d user -s "$KEYCHAIN" $(security list-keychains -d user | tr -d '"')
          rm "$RUNNER_TEMP/cert.p12"

      - name: Sign, notarize and staple
        if: env.HAS_SIGNING == 'true'
        env:
          IDENTITY: ${{ secrets.MACOS_SIGNING_IDENTITY }}
          ASC_KEY: ${{ secrets.ASC_API_KEY_P8_BASE64 }}
          ASC_KEY_ID: ${{ secrets.ASC_API_KEY_ID }}
          ASC_ISSUER: ${{ secrets.ASC_API_ISSUER_ID }}
        run: |
          ditto -x -k MacInspectPro.zip .
          APP="MacInspect Pro.app"
          codesign --force --options runtime --timestamp \
            --entitlements App/MacInspectPro/Resources/MacInspectPro.entitlements \
            --sign "$IDENTITY" "$APP"
          codesign --verify --strict --verbose=2 "$APP"
          echo "$ASC_KEY" | base64 --decode > "$RUNNER_TEMP/AuthKey.p8"
          ditto -c -k --keepParent "$APP" notarize.zip
          xcrun notarytool submit notarize.zip --key "$RUNNER_TEMP/AuthKey.p8" \
            --key-id "$ASC_KEY_ID" --issuer "$ASC_ISSUER" --wait
          xcrun stapler staple "$APP"
          spctl --assess --type execute --verbose "$APP"
          ditto -c -k --keepParent "$APP" MacInspectPro-signed.zip
          rm "$RUNNER_TEMP/AuthKey.p8"

      - uses: actions/upload-artifact@v4
        if: env.HAS_SIGNING == 'true'
        with:
          name: MacInspectPro-signed-${{ github.sha }}
          path: MacInspectPro-signed.zip
          retention-days: 30

      - name: Clean up keychain
        if: always() && env.HAS_SIGNING == 'true'
        run: security delete-keychain "$RUNNER_TEMP/signing.keychain-db" || true
```

## Security notes

- Secrets are only exposed to workflows in this repository, never to pull requests from forks.
- Revoke the certificate in the developer portal and rotate the secrets immediately if the `.p12` or `.p8` ever leaks.
- Never commit `.p12`, `.p8`, `.cer` or keychain files. `.gitignore` should exclude them.
