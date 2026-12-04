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

Any justfile variable can be overridden for one invocation:
`just NAME=value recipe` (options such as `--dry-run` go before the overrides).
The override applies to the whole invocation, dependencies included.

`just STAGING=1 ios ota` builds a staging variant that installs next to the
production app instead of replacing it: bundle id `xyz.ccat3z.blink-st`, name
`Blink ST`, OTA project `blink-st` (page
`https://ota-ios.ccat3z.xyz/blink-st/`). The `.app` bundle stays `Blink.app`;
only `APP_DISPLAY_NAME` changes.

### Distribution

The `custom` branch ships only through development-signed OTA (above); there
is no App Store or TestFlight track. Two variants are published side by side
and install as separate apps on the phone:

| Variant | Command | Bundle id | OTA page | Role |
|---|---|---|---|---|
| staging | `just STAGING=1 ios ota` | `xyz.ccat3z.blink-st` | `…/blink-st/` | daily development; every change lands here first |
| stable | `just ios ota` | `xyz.ccat3z.blink` | `…/blink/` | the stable build; publish only after the change is accepted on staging |

So the default loop for a change is `just STAGING=1 ios ota`; run the plain
`just ios ota` only when promoting to stable.

### Tests

`BlinkTests` (hosted in the app) and `BlinkUITests` are in the `Blink` scheme.
Layout-mode tests need the iPhone Duo simulator, the only phone with Fill:

```bash
xcodebuild test -project Blink.xcodeproj -scheme Blink \
  -destination 'platform=iOS Simulator,name=iPhone Duo' \
  -only-testing:BlinkTests/DuoFillLayoutTests -only-testing:BlinkUITests
```

The UI test skips anywhere else. Verify layout changes with these instead of
driving the simulator by hand; the simulator reports the Duo's hinge as closed
(outer screen) and cannot show a Live Activity, so that part is unit-tested on
`LayoutConstraintManager.duoFillInsets`.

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
- `docs/custom/Logging.md` — the Settings file-log switch and the mosh
  diagnostics log points.
- `docs/custom/Duo-Fill-Layout.md` — on iPhone Duo, Fill lays the terminal
  out as if the Dynamic Island did not exist; the layout tests.

The `custom` branch adds the build tooling and drops the two entitlements above;
document later additions under `docs/custom/`.
