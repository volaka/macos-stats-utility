#!/bin/sh
# Writes Formula/menustats.rb in the Homebrew tap for a published release,
# filling the url and sha256 into packaging/menustats.rb.
#
#   scripts/update-tap.sh 1.0.0 [path/to/homebrew-tap]
#
# BASE_URL overrides the directory holding the zip and its .sha256 (file:// works).
set -eu

version=${1:?usage: update-tap.sh <version> [tap directory]}
version=${version#v}
here=$(cd "$(dirname "$0")" && pwd)
tap=${2:-"$here/../../homebrew-tap"}
[ -d "$tap/Formula" ] || { echo "No Formula directory in $tap" >&2; exit 1; }

zip="MenuStats-$version-macos-universal.zip"
base=${BASE_URL:-"https://github.com/volaka/macos-stats-utility/releases/download/v$version"}
sha=$(curl -fsSL "$base/$zip.sha256" | cut -d' ' -f1)
case $sha in
  *[!0-9a-f]* | "") echo "Could not read the checksum of $zip" >&2; exit 1 ;;
esac

sed -e "s|__URL__|$base/$zip|" -e "s|__SHA256__|$sha|" "$here/../packaging/menustats.rb" > "$tap/Formula/menustats.rb"
echo "Wrote $tap/Formula/menustats.rb for $version"
