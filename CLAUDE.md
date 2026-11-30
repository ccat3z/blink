# CLAUDE.md

Fork of **Blink Shell** for iOS (blinksh/blink, `raw` branch), built from
`Blink.xcodeproj`: the `Blink` app, the embedded frameworks `SSH`, `BlinkFiles`,
`BlinkConfig`, `BlinkCode`, `BlinkSnippets`, two File Provider extensions, and
`MBProgressHUD` as an embedded project.

## Dependencies

- SwiftPM packages, resolved by Xcode.
- Binary xcframeworks declared in `xcfs/Package.swift`, which `swift package
  resolve` downloads to `xcfs/.build/artifacts/`.
- The vim runtime in `Resources/vim/`, unpacked by `get_resources.sh`.
- Submodules `Frameworks/MBProgressHUD` and `Frameworks/ios_system` (reference
  source only, not built).

Git carries none of the middle two on disk; `just deps` fetches them.

## Build

The root `justfile` needs `just` and Xcode, nothing else.

```bash
just deps   # fetch the dependencies, create developer_setup.xcconfig
just ios    # signed Release archive -> build/Blink.xcarchive
just ipa    # the archive as a development-signed IPA -> build/ota/Blink.ipa
just ota    # upload the IPA to the OTA server; phone installs from its page
just clean
```

`just ios ota` builds and publishes in one go. The IPA is development-signed,
so the phone installs it over the air from
`https://ota-ios.ccat3z.xyz/blink/` (nebula only, Safari); the server
derives the manifest from the IPA and keeps every build under its own id.
The zip is not reproducible, so each `just ota` run adds a build even if the
archive did not change.

In a just recipe `$` is passed to the shell verbatim; do not write `$$`.

### Identifiers

The justfile passes `TEAM_ID` and `BUNDLE_ID` on the xcodebuild command line;
they win over the pbxproj (which hardcodes Blink's team `A2H2CL32AG`) and over
`developer_setup.xcconfig` (gitignored, copied from `template_setup.xcconfig`).
Group, iCloud and keychain ids all equal `BUNDLE_ID`.

### Entitlements

This fork drops `com.apple.developer.web-browser` and
`com.apple.developer.user-fonts` from `Blink/Blink.entitlements`: the build
cannot be the default browser and cannot use fonts installed by other apps.

## Docs

Read these before digging into the code:

- `README.md` — the prebuilt-xcframework build route the justfile follows.
- `BUILD.md` — the older route that compiles libssh2/protobuf/mosh from source;
  `xcfs/Package.swift` replaced it.
- `Appearance-Style-and-Display.md` — Style/Display settings architecture.
- `Resources/FontsAndThemes.md` — fonts and themes.
- `docs/custom/Touch-Interaction.md` — tap clicks, two-finger tap toggles the
  keyboard, the Cmd-only toolbar button creates a new shell.

The `custom` branch adds the build tooling and drops the two entitlements above;
document later additions under `docs/custom/`.
