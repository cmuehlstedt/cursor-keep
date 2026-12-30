# Optional legacy encrypted-note migration

This is a minimal compatibility utility for old Electron safeStorage archives, not an application or renderer. It retains the original internal name and single-instance lock, validates archive/shortcut formats and exchanges conversion data through pipes. Existing native signature verification is unchanged. Do not install Electron at the repository root.

From the repository root:

```sh
(cd tools/legacy-migration && bun install --frozen-lockfile)
(cd tools/legacy-migration && bun run install:electron)
bun run migration:build
bun run migration:test
```

The optional build signs the helper, regenerates `native/Sources/CursorKeep/BridgeTrust.json`, then builds the matching native app and a separate helper DMG. Rebuild native after any helper change; do not mix helpers and native apps from different builds. The pin is generated compatibility data, not a private credential. Helper dependencies and lockfile are isolated here; root native builds work without them.

`migration:test` opens no windows and always supplies `--use-mock-keychain` with owned temporary roots. It checks safeStorage seed/export/verify/rollback, source preservation and lock rejection. It does not prove access to actual old Keychain records or conversion of your private notes. Normal conversion should be initiated through native recovery controls only after retaining backups and quitting the old app.

Low-level modes require an explicit absolute `--store` root and `--bridge-mode`. Synthetic seed/verify/hold modes require mock Keychain. Do not point fixtures at private stores. The utility has no renderer, popup, clipboard, login service or global-shortcut registration.
