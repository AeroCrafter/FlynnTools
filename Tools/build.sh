#!/bin/zsh
# Builds build/FlynnTools.app, with the flynn terminal command inside it. Signed to run locally only.
set -e
cd "${0:a:h}/.."; source Tools/flags.sh; ft_lock
A=build/FlynnTools.app/Contents; mkdir -p $A/MacOS $A/Resources $A/Helpers
models=(Mac/Models/**/*.swift(N))
swiftc $FT_FLAGS ${FT_OPT:--O} Mac/Main.swift Mac/App.swift Mac/Core/*.swift Mac/Views/*.swift $models Shared/Checkup.swift Shared/CheckupView.swift -o $A/MacOS/FlynnTools
core=(${(f)"$(ls Mac/Core/*.swift | grep -v Commands.swift)"})      # Commands needs the app layer
swiftc $FT_FLAGS ${FT_OPT:--O} $core CLI/flynn.swift -o $A/Helpers/flynn
cp Mac/Resources/ft_device.py $A/Resources/
mkdir -p $A/Resources/Data && cp Mac/Resources/Data/*.json $A/Resources/Data/
[ -f Mac/Resources/AppIcon.icns ] && cp Mac/Resources/AppIcon.icns $A/Resources/
[ -f LICENSE ] && cp LICENSE $A/Resources/
cp Mac/Info.plist $A/Info.plist
# The built-in device helper (Tools/python.sh makes it). Without it the app offers to install the helper instead.
if [ -d build/python/arm64 ] && [ -z "$FT_NO_PYTHON" ]; then
  mkdir -p $A/Resources/python; rsync -a --delete build/python/ $A/Resources/python/
  cp build/python/LICENSES.md $A/Resources/BUNDLED-LICENSES.md
  [ -d build/python/licenses ] && rsync -a --delete build/python/licenses/ $A/Resources/python-licenses/
fi
# Pictures of every model in every colour (Tools/renders.sh makes them). Missing ones are drawn on first use.
if [ -d build/catalog ] && [ -z "$FT_NO_RENDERS" ]; then mkdir -p $A/Resources/Renders; rsync -a --delete --include='*/' --include='*.png' --exclude='*' build/catalog/ $A/Resources/Renders/; fi
codesign --force --sign - $A/Helpers/flynn 2>/dev/null
codesign --force --sign - build/FlynnTools.app 2>/dev/null; codesign --verify build/FlynnTools.app && echo "Built build/FlynnTools.app"
