#!/usr/bin/env bash
# Fails when the Swift package's Package.resolved and the Xcode project's copy pin different versions.
#
# The Mac app builds from the package's pins and the iPad app from the Xcode project's. Dependabot updates only the
# package's file, so after one of its PRs the iPad app would quietly keep the old version (a security fix included).
# Fix a failure by copying the new pins into the Xcode project's file, as a commit on the same branch.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PACKAGE="$ROOT/Package.resolved"
shopt -s nullglob
XCODE_FILES=("$ROOT"/ios/*.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved)

if [[ ${#XCODE_FILES[@]} -ne 1 ]]; then
    echo "check-package-resolved: expected one Xcode Package.resolved, found ${#XCODE_FILES[@]}." >&2
    exit 1
fi

# Each package's identity and pinned state (version, revision), sorted, one per line.
pins() {
    python3 -I -c '
import json, sys
pins = json.load(open(sys.argv[1]))["pins"]
for pin in sorted(pins, key=lambda p: p["identity"]):
    print(pin["identity"], json.dumps(pin["state"], sort_keys=True))
' "$1"
}

if ! diff <(pins "$PACKAGE") <(pins "${XCODE_FILES[0]}"); then
    echo "check-package-resolved: Package.resolved and ${XCODE_FILES[0]#"$ROOT"/} pin different versions" \
        "(< package, > Xcode project). Copy the new pins into the Xcode project's file." >&2
    exit 1
fi
echo "check-package-resolved: both Package.resolved files pin the same versions."
