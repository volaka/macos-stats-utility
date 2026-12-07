# MenuStats justfile
# Usage: just <recipe>

# Show available recipes
default:
    @just --list

# Build debug and run the app in the background
dev:
    swift build 2>&1 | tail -5
    @pkill -x MenuStats 2>/dev/null || true
    @sleep 0.3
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
    -pkill -x MenuStats
    open build/MenuStats.app

# Kill the running app
kill:
    @pkill -x MenuStats 2>/dev/null && echo "Stopped MenuStats" || echo "Not running"

# Remove build output
clean:
    rm -rf .build build *.zip *.sha256

# Regenerate packaging/AppIcon.icns from scripts/make-icon.swift
icon:
    swift scripts/make-icon.swift packaging/AppIcon.icns
