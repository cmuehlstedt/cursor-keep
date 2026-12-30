# Native compatibility scope

Cursor Keep now builds the SwiftUI/AppKit implementation by default. Native Swift application/UI code is preserved during the source cleanup; the original Electron app is retained only in Git history.

Editor, notes list, settings and shortcut recorder have previously received scoped rendered review. Complete appearance/interaction variants and private-data adoption remain unverified. The default checks do not repeat those visual reviews or compare against an Electron baseline.

Encrypted legacy-format conversion and recovery remain available through the separately installed [migration-only utility](../tools/legacy-migration/README.md). It is not a normal native runtime dependency. See [verification scope](VERIFICATION.md).
