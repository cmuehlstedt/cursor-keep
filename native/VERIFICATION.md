# Current verification scope

The default `bun run verify` performs Swift core tests, remaining Bun tests, typechecking, the native build, DMG/ZIP signature/checksum/content checks, and the website build. It does not use the removed Electron application or claim historical comparison/benchmark coverage.

Remaining Bun tests cover process cleanup and extracted legacy archive/shortcut validation. Swift tests cover native core behavior and fixture policy. Optional migration checks use only a mock Keychain and disposable encrypted files; see the [utility guide](../tools/legacy-migration/README.md).

GUI appearance/interaction checks, system-service fixtures, actual private-data adoption, permissions, login/reboot and other hardware/OS runtime are outside this default command. Earlier rendered reviews cover only the states they observed; removing legacy source is not a new rendered review. Full appearance/behavior or universal pixel identity remains unestablished.

An earlier unintended normal-mode temporary process was stopped; its personal-data effects remain unknown. Current synthetic checks do not resolve that historical uncertainty.
