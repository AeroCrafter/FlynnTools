#!/bin/zsh
# Draws every page except the teardown to build/pages, using the connected iPhone if there is one. Add names to draw only some, such as: jailbreak battery. History goes to a temporary folder. FT_OFFLINE=1 ignores the iPhone, and FT_SHELL=1 draws the whole window: use both for pictures you share.
set -e
cd "${0:a:h}/.."; source Tools/flags.sh; mkdir -p build/pages build/pagetest.app/Contents/MacOS build/pagetest.app/Contents/Resources
( ft_lock; swiftc $FT_FLAGS ${FT_OPT:--Onone} Mac/App.swift Mac/Core/*.swift Mac/Views/*.swift Mac/Models/*.swift Mac/Models/Parts/*.swift Shared/Checkup.swift Shared/CheckupView.swift Tests/Pages.swift -o build/pagetest.app/Contents/MacOS/pagetest )
cp Mac/Resources/ft_device.py Mac/Resources/AppIcon.icns build/pagetest.app/Contents/Resources/
mkdir -p build/pagetest.app/Contents/Resources/Data && cp Mac/Resources/Data/*.json build/pagetest.app/Contents/Resources/Data/
[ -d build/python/arm64 ] && rsync -a build/python/ build/pagetest.app/Contents/Resources/python/
sed -e 's/au.flynntools.mac/au.flynntools.pagetest/' -e 's/<string>FlynnTools<\/string>/<string>pagetest<\/string>/' Mac/Info.plist > build/pagetest.app/Contents/Info.plist
export FT_HOME=$(mktemp -d); build/pagetest.app/Contents/MacOS/pagetest build/pages "$@"
