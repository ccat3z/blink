set quiet
set shell := ["bash", "-c"]

# Staging build: `just STAGING=1 ios ota`. Adds the -st suffix to the ids and
# the name, so it installs next to the production app instead of replacing it,
# and publishes under its own project. The override applies to the whole
# invocation, dependencies included.
STAGING := "0"
ST := if STAGING == "1" { "-st" } else { "" }

# Passed on the xcodebuild command line: it wins over the pbxproj, which
# hardcodes Blink's team, and over developer_setup.xcconfig, which carries
# their bundle ids. App Group, iCloud and keychain ids derive from BUNDLE_ID,
# so nothing is shared with the team's other apps.
TEAM_ID := "T7X5KDKXY2"
BUNDLE_ID := "xyz.ccat3z.blink" + ST
# Name under the app icon (APP_DISPLAY_NAME), and the IPA file name and OTA
# title. The .app bundle inside the archive stays Blink.app: PRODUCT_NAME
# follows the target, not APP_DISPLAY_NAME.
APP_NAME := "Blink" + if STAGING == "1" { " ST" } else { "" }

# Team OTA server (ios-ota-srv, nebula only). The phone installs from
# https://ota-ios.ccat3z.xyz/<project>/ in Safari.
OTA_URL := "https://ota-ios.ccat3z.xyz"
OTA_PROJECT := "blink" + ST

# get_resources.sh is not idempotent (unzip prompts on existing files) and
# unpacks straight into Resources/vim/, hence the guard.
# Fetches submodules, xcframeworks, vim runtime and developer_setup.xcconfig.
[group('build')]
deps:
    git submodule update --init
    ./get_frameworks.sh
    [ -d Resources/vim/doc ] || ./get_resources.sh
    [ -e developer_setup.xcconfig ] || cp template_setup.xcconfig developer_setup.xcconfig

# Signed Release archive -> build/Blink.xcarchive, development profile
[group('build')]
ios: deps
    @set -euo pipefail; \
    rm -rf build/Blink.xcarchive && \
    xcodebuild clean -project Blink.xcodeproj -scheme Blink -derivedDataPath build/Blink.dd && \
    xcodebuild archive \
        -project Blink.xcodeproj \
        -scheme Blink \
        -configuration "Release" \
        -destination "generic/platform=iOS" \
        -archivePath build/Blink.xcarchive \
        -derivedDataPath build/Blink.dd \
        -allowProvisioningUpdates \
        DEVELOPMENT_TEAM="{{TEAM_ID}}" \
        TEAM_ID="{{TEAM_ID}}" \
        BUNDLE_ID="{{BUNDLE_ID}}" \
        GROUP_ID="{{BUNDLE_ID}}" \
        CLOUD_ID="{{BUNDLE_ID}}" \
        KEYCHAIN_ID1="{{BUNDLE_ID}}" \
        APP_DISPLAY_NAME="{{APP_NAME}}"

# The IPA is development-signed, so any device in the profile installs it
# over the air from an HTTPS server. Hosting it depends on the machine, so
# that step lives outside the repo.
# Development-signed IPA from the archive -> build/ota/<APP_NAME>.ipa
[group('build')]
ipa ARCHIVE="build/Blink.xcarchive":
    #!/usr/bin/env bash
    set -euo pipefail
    app="{{ARCHIVE}}/Products/Applications/Blink.app"
    if [ ! -d "$app" ]; then
        echo "ipa: no $app, run just ios first" >&2
        exit 1
    fi
    rm -rf build/ota
    mkdir -p build/ota/Payload
    cp -R "$app" build/ota/Payload/
    (cd build/ota && zip -qry "{{APP_NAME}}.ipa" Payload && rm -rf Payload)
    echo "build/ota/{{APP_NAME}}.ipa"

# Uploads the IPA; the server reads bundle id and version from it, builds
# the manifest, and answers with the build's JSON (id, sha256, page_url).
# The @ is required, or curl sends the path as the file's content. The zip
# is not reproducible (directory timestamps), so every run publishes a new
# build even when the archive did not change; run it once per just ios.
# Publishes build/ota/<APP_NAME>.ipa -> ota-ios.ccat3z.xyz/<OTA_PROJECT>/
[group('build')]
ota: ipa
    curl -sS -F "ipa=@build/ota/{{APP_NAME}}.ipa" -F "title={{APP_NAME}}" \
         -w "\npage: {{OTA_URL}}/{{OTA_PROJECT}}/\n" \
         {{OTA_URL}}/publish/{{OTA_PROJECT}}

[group('build')]
clean:
    rm -rf build
