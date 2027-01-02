# Cursor Keep

Cursor Keep is a native macOS notes popup written in Swift with SwiftUI and AppKit. Press Command-Shift-N to write beside your cursor. Notes save locally; settings, history, deletion undo and shortcut recording stay in the native app.

## Download

[Download Cursor Keep for Mac](https://github.com/cmuehlstedt/cursor-keep/releases/download/v2.0.1/Cursor-Keep-2.0.1-arm64-notarized.dmg) (Apple Silicon, macOS 13 or later). Open the DMG and drag Cursor Keep into Applications. The recommended release is Developer ID-signed and Apple-notarized. See the [release notes](https://github.com/cmuehlstedt/cursor-keep/releases/tag/v2.0.1) and [checksums](https://github.com/cmuehlstedt/cursor-keep/releases/download/v2.0.1/SHA256SUMS-notarized.txt).

## Build

Requires macOS 13 or later, Xcode command-line tools and Bun for build/test/site tooling.

```sh
bun install --frozen-lockfile
bun run build
```

The build creates a signed native app in an isolated temporary directory and copies DMG/ZIP containers plus checksums to `native/artifacts/`. `native/artifacts/runtime.json` records its current app path. Local build artifacts are ad-hoc signed, not notarized. Host architecture is used; other hardware/OS versions need their own runtime verification. Bun, React and TypeScript are not app runtime dependencies; React is used only to generate the static website.

## Verify

```sh
bun run test
bun run typecheck
bun run verify
```

The default verifier runs Swift/Bun tests, typechecking, native packaging checks and the static website build. It never opens the normal app, uses private stores, changes login settings or inspects Keychain values. GUI/system integration is separate. No old Electron application or comparison benchmark remains in the current source tree; previous versions remain in Git history.

## Existing encrypted notes

Keep your original app, encrypted files and Keychain records until conversion is verified. The normal native app does not require Electron. Archives encrypted by the old Electron safeStorage format need the optional, separately installed [legacy migration utility](tools/legacy-migration/README.md). It retains only archive conversion/validation, not the old application. Use the exact matching utility from the v2.0.1 release because native code verifies its signature pin. This optional helper remains ad-hoc signed and is not notarized; it includes the original matching helper, its source and third-party license notices.

See [native build/recovery details](native/README.md), [verification scope](native/VERIFICATION.md) and [parity limits](native/PARITY.md). Private-data adoption and complete appearance/behavior identity are not established by synthetic tests.

## Website

`bun run site:build` generates the existing static website in `site/dist/`. Source, assets and `site/release.json` remain independent of native packaging; installer links describe the current published release. Building this repository does not deploy the website or publish a release.
