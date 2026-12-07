#!/usr/bin/env bash
# Prints the footer line saying which release the documentation describes.
# Usage: docs-release-note.sh <app-name> <owner/repo> <version>
# Needs the tags of the repository in the current directory.
set -euo pipefail
name="$1" repo="$2" version="$3"
if git tag --points-at HEAD | grep -qx "v$version"; then
    echo "These pages describe <a href=\"https://github.com/$repo/releases/tag/v$version\">$name $version</a>."
else
    echo "Published between releases: these pages may describe changes made after $name $version."
fi
