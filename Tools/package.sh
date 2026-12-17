#!/bin/zsh
# Makes build/FlynnTools-<version>.dmg with the app, the licence and a shortcut to Applications.
set -e
cd "${0:a:h}/.."
# Both processor types, joined into one app.
./Tools/build.sh
A=build/FlynnTools.app/Contents; U=$(mktemp -d); other=$([ $(uname -m) = arm64 ] && echo x86_64 || echo arm64)
cp $A/MacOS/FlynnTools $U/app; cp $A/Helpers/flynn $U/flynn
FT_ARCH=$other ./Tools/build.sh
lipo -create $U/app $A/MacOS/FlynnTools -output $U/app2; cp $U/app2 $A/MacOS/FlynnTools
lipo -create $U/flynn $A/Helpers/flynn -output $U/flynn2; cp $U/flynn2 $A/Helpers/flynn
codesign --force --sign - $A/Helpers/flynn 2>/dev/null; codesign --force --sign - build/FlynnTools.app 2>/dev/null; codesign --verify --deep build/FlynnTools.app
V=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" Mac/Info.plist)
T=$(mktemp -d)
ditto build/FlynnTools.app $T/FlynnTools.app
ln -s /Applications $T/Applications
cp LICENSE docs/THIRD-PARTY.md $T/
hdiutil create -quiet -ov -volname "FlynnTools $V" -srcfolder $T -format UDZO build/FlynnTools-$V.dmg
hdiutil verify -quiet build/FlynnTools-$V.dmg
cd build
shasum -a 256 FlynnTools-$V.dmg | tee FlynnTools-$V.dmg.sha256
