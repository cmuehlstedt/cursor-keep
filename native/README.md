# Native Cursor Keep

The Swift package in this directory is the primary application. Run `bun install --frozen-lockfile` and `bun run build` from the repository root. The builder uses two Swift compilation jobs and produces native DMG/ZIP containers in `native/artifacts`. `bun run dmg` runs the same native packaging path. Neither command installs or requires Electron.

`bun run test` runs Swift tests with two jobs and the remaining Bun tests. `bun run verify` additionally typechecks, packages/verifies the native app and builds the static website. Tests use disposable state; default verification excludes GUI, system-Keychain, login, private-data adoption and Electron comparisons.

## Optional archive compatibility

The old app source is removed. Only the [isolated migration utility](../tools/legacy-migration/README.md) retains Electron safeStorage compatibility. Its optional build generates a helper signature pin and rebuilds the matching native app. A later native-only build preserves that pin but does not package the helper. Keep matching app/helper artifacts together for recovery.

## Separate integration tools

`native/fixture-app.ts` constructs a marked, unique-identity native-only GUI clone and probes its early argument guard. It does not grant a GUI lease. `native/fixture-positive.ts` and `native/fixture.ts` are GUI checks requiring an exclusive lease; the latter additionally requires the optional helper. `native/system-fixture.ts` changes disposable system integration and is explicitly outside default verification. Never use any fixture tool against private data or normal installed apps.

Keep backups of old notes and original app until conversion/recovery is verified. Native stores are separate. macOS 13 is the deployment target, not proof of runtime compatibility on every OS or Intel hardware. Packages are ad-hoc signed and unnotarized.
