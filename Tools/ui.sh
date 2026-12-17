#!/bin/zsh
# Runs the teardown checks off screen and saves its pictures to build/ui. Other pages need checking in the running app. History goes to a temporary folder.
set -e
cd "${0:a:h}/.."; source Tools/flags.sh; mkdir -p build/ui build/uitest.app/Contents/MacOS build/uitest.app/Contents/Resources
( ft_lock; swiftc $FT_FLAGS ${FT_OPT:--Onone} Mac/App.swift Mac/Core/*.swift Mac/Views/*.swift Mac/Models/*.swift Mac/Models/Parts/*.swift Shared/Checkup.swift Shared/CheckupView.swift Tests/UISnapshots.swift -o build/uitest.app/Contents/MacOS/uitest )
cp Mac/Resources/ft_device.py build/uitest.app/Contents/Resources/
sed -e 's/au.flynntools.mac/au.flynntools.uitest/' -e 's/<string>FlynnTools<\/string>/<string>uitest<\/string>/' Mac/Info.plist > build/uitest.app/Contents/Info.plist
export FT_HOME=$(mktemp -d); build/uitest.app/Contents/MacOS/uitest build/ui "$@"
