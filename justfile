# MenuStats justfile
# Usage: just <recipe>

# Show available recipes
default:
    @just --list

# Build debug and run the app in the background
dev:
    swift build 2>&1 | tail -5
    @just kill
    .build/debug/MenuStats &

# Build debug only (no run)
build:
    swift build

# Run tests
test:
    swift test

# Run SwiftLint
lint:
    swiftlint lint --strict

# Build, lint, and test
check: build lint test

# Build the universal build/MenuStats.app
bundle:
    scripts/build-app.sh "$PWD/build/MenuStats.app"

# Rebuild the bundle, restart the app
run: bundle
    @just kill
    open build/MenuStats.app

# Kill the running app and wait for it to exit: a new copy quits while the old one still runs
kill:
    @if pkill -x MenuStats; then while pgrep -x MenuStats >/dev/null; do sleep 0.1; done; echo "Stopped MenuStats"; else echo "Not running"; fi

# Remove build output
clean:
    rm -rf .build build *.zip *.sha256

# Regenerate packaging/AppIcon.icns from scripts/make-icon.swift
icon:
    swift scripts/make-icon.swift packaging/AppIcon.icns

# Usage: just bump 1.2.3
# Set the version in Info.plist and MenuStatsCore/Version.swift
bump version:
    #!/usr/bin/env bash
    set -euo pipefail
    if ! [[ "{{version}}" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
        echo "error: version must look like 1.2.3 (no leading v)" >&2
        exit 1
    fi
    plutil -replace CFBundleShortVersionString -string "{{version}}" Sources/MenuStats/Info.plist
    sed -i '' -E 's/(current = ")[^"]*(")/\1{{version}}\2/' Sources/MenuStatsCore/Version.swift
    echo "Version set to {{version}} (add a CHANGELOG section, then commit)"

# Usage: just package 1.2.3
# Build the universal app and zip it with its checksum
package version:
    #!/usr/bin/env bash
    set -euo pipefail
    ZIP="MenuStats-{{version}}-macos-universal.zip"
    scripts/build-app.sh "$PWD/build/MenuStats.app"
    rm -f "$ZIP" "$ZIP.sha256"
    # LICENSE sits next to the app on purpose: Homebrew steps into an archive's only top-level
    # directory, which would hide MenuStats.app from the formula's install block.
    STAGE="$(mktemp -d)"
    trap 'rm -rf "$STAGE"' EXIT
    ditto build/MenuStats.app "$STAGE/MenuStats.app"
    cp LICENSE "$STAGE/LICENSE"
    ditto -c -k --sequesterRsrc "$STAGE" "$ZIP"
    shasum -a 256 "$ZIP" > "$ZIP.sha256"
    echo "Packaged $ZIP"

# Usage: just release 1.2.3 (from a clean main equal to origin/main, after bump)
# Tag, push, create the GitHub release, update the Homebrew tap and publish the docs
release version:
    #!/usr/bin/env bash
    set -euo pipefail
    VERSION="{{version}}"
    TAG="v$VERSION"
    REPO="volaka/macos-stats-utility"
    TAP="git@github.com:volaka/homebrew-tap.git"
    ZIP="MenuStats-$VERSION-macos-universal.zip"

    fail() { echo "error: $*" >&2; exit 1; }

    # 1. Guards: nothing is tagged or pushed until all of these pass.
    [[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || fail "version must look like 1.2.3 (no leading v)"
    [ "$(git rev-parse --abbrev-ref HEAD)" = "main" ] || fail "not on main"
    [ -z "$(git status --porcelain)" ] || fail "working tree is not clean"
    git fetch origin main --tags --quiet
    [ "$(git rev-parse HEAD)" = "$(git rev-parse origin/main)" ] || fail "main is not equal to origin/main"
    PLIST_VERSION="$(plutil -extract CFBundleShortVersionString raw Sources/MenuStats/Info.plist)"
    [ "$PLIST_VERSION" = "$VERSION" ] || fail "Info.plist version is $PLIST_VERSION, expected $VERSION"
    CODE_VERSION="$(sed -nE 's/.*current = "([^"]*)".*/\1/p' Sources/MenuStatsCore/Version.swift)"
    [ "$CODE_VERSION" = "$VERSION" ] || fail "AppVersion.current is $CODE_VERSION, expected $VERSION"
    grep -q "^## \[$VERSION\]" CHANGELOG.md || fail "CHANGELOG.md has no '## [$VERSION]' section"
    ! git rev-parse -q --verify "refs/tags/$TAG" >/dev/null || fail "tag $TAG already exists"
    command -v gh >/dev/null || fail "gh is not installed"

    # 2. Full check and package, then tag and push.
    just check
    just package "$VERSION"
    NOTES="$(mktemp)"
    WORK="$(mktemp -d)"
    trap 'rm -rf "$NOTES" "$WORK"' EXIT
    awk -v v="$VERSION" '
        /^## \[/ { if (found) exit; if (index($0, "## [" v "]") == 1) { found = 1; next } }
        found { print }
    ' CHANGELOG.md > "$NOTES"
    [ -s "$NOTES" ] || fail "CHANGELOG section for $VERSION is empty"
    git tag "$TAG"
    git push origin "$TAG"
    gh release create "$TAG" --repo "$REPO" --title "$TAG" --notes-file "$NOTES" "$ZIP" "$ZIP.sha256"

    # 3. Update the formula in the tap. The release is already public, so say how to finish by hand.
    trap 'echo "error: $TAG is released but the tap is not updated. Finish by hand, with a clone of $TAP in <tap dir>:" >&2
        echo "  scripts/update-tap.sh $VERSION <tap dir>" >&2
        echo "  git -C <tap dir> add Formula/menustats.rb" >&2
        echo "  git -C <tap dir> commit -m \"menustats $VERSION\"" >&2
        echo "  git -C <tap dir> push origin HEAD" >&2
        echo "then publish the docs: gh workflow run docs.yml --repo $REPO --ref main" >&2' ERR
    git clone --quiet "$TAP" "$WORK/tap"
    scripts/update-tap.sh "$VERSION" "$WORK/tap"
    git -C "$WORK/tap" add Formula/menustats.rb
    git -C "$WORK/tap" commit --quiet -m "menustats $VERSION"
    git -C "$WORK/tap" push --quiet origin HEAD
    trap - ERR
    echo "Released $TAG and updated the tap."

    # 4. Publish the documentation. The release stands even if this fails.
    gh workflow run docs.yml --repo "$REPO" --ref main \
        || echo "warning: docs not published; run: gh workflow run docs.yml --repo $REPO --ref main" >&2
