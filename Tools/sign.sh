#!/bin/zsh
# Signs the packaged release for the in-app updater. Only the owner of the release key can do this.
set -e
cd "${0:a:h}/.."; source Tools/flags.sh; mkdir -p build
swiftc $FT_FLAGS Mac/Core/{Online,Installer,Theme,DeviceBridge,Jailbreaks,JailbreakData,Catalog,Specs,Models}.swift Tools/sign.swift -o build/sign
V=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" Mac/Info.plist)
build/sign $V build/FlynnTools-$V.dmg
