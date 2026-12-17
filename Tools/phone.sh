#!/bin/zsh
# Builds the companion, signs it with the team in project.yml, and installs it on a paired iPhone.
# Usage: Tools/phone.sh <device name or id>
set -e
cd "${0:a:h}/.."; [ -n "$1" ] || { echo "Give the iPhone's name. Paired phones:"; xcrun devicectl list devices; exit 64; }
xcodegen --quiet
xcodebuild -project FlynnTools.xcodeproj -scheme Companion -destination 'generic/platform=iOS' -derivedDataPath build/DerivedData -allowProvisioningUpdates -quiet build
xcrun devicectl device install app --device "$1" build/DerivedData/Build/Products/Debug-iphoneos/Companion.app
