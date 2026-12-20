#!/bin/zsh
# Builds and runs every test that works without Xcode.
set -e
cd "${0:a:h}/.."; source Tools/flags.sh; mkdir -p build; ft_lock
core=(${(f)"$(ls Mac/Core/*.swift | grep -v Commands.swift)"})      # Commands needs the app layer
swiftc $FT_FLAGS $core Phone/Rhythm.swift Tests/CoreTests.swift -o build/CoreTests
swiftc $FT_FLAGS Shared/Checkup.swift Tests/InspectionTests.swift -o build/InspectionTests
build/CoreTests; build/InspectionTests
python3 -B Tests/test_helper.py
# The link between the app and its helper, in a miniature app with a stand-in helper where the real one goes.
B=build/bridgetest/Bridge.app/Contents; P=$B/Resources/python/$(uname -m)/bin; mkdir -p $B/MacOS $P
plutil -create xml1 $B/Info.plist
for kv in CFBundleIdentifier=au.flynntools.bridgetest CFBundleExecutable=BridgeTests CFBundlePackageType=APPL; do plutil -replace ${kv%%=*} -string ${kv#*=} $B/Info.plist; done
cp Tests/fake_helper.py $B/Resources/ft_device.py
printf '#!/bin/sh\nexec "%s" "$@"\n' "$(command -v python3)" > $P/python3; chmod +x $P/python3
swiftc $FT_FLAGS -O $core Tests/BridgeTests.swift -o $B/MacOS/BridgeTests
$B/MacOS/BridgeTests
# `flynn` runs from Helpers, and often through a link, and has to find the same helper.
mkdir -p $B/Helpers; cp $B/MacOS/BridgeTests $B/Helpers/flynn; ln -sf "$PWD/$B/Helpers/flynn" build/bridgetest/flynn
$B/Helpers/flynn find; build/bridgetest/flynn find
swiftc $FT_FLAGS $core CLI/flynn.swift -o $B/Helpers/flynn
python3 -B Tests/cli_json.py $B/Helpers/flynn
