#!/bin/zsh
# Builds and runs every test that works without Xcode.
set -e
cd "${0:a:h}/.."; source Tools/flags.sh; mkdir -p build; ft_lock
core=(${(f)"$(ls Mac/Core/*.swift | grep -v Commands.swift)"})      # Commands needs the app layer
swiftc $FT_FLAGS $core Phone/Rhythm.swift Tests/CoreTests.swift -o build/CoreTests
swiftc $FT_FLAGS Shared/Checkup.swift Tests/InspectionTests.swift -o build/InspectionTests
build/CoreTests; build/InspectionTests
python3 -B Tests/test_helper.py
# The link between the app and its helper, with a stand-in helper in the place the app looks for the real one.
B=build/bridgetest; mkdir -p $B/MacOS $B/Resources; cp Tests/fake_helper.py $B/Resources/ft_device.py
for r in MacOS Resources; do mkdir -p $B/$r/python/$(uname -m)/bin; printf '#!/bin/sh\nexec %s "$@"\n' "$(command -v python3)" > $B/$r/python/$(uname -m)/bin/python3; chmod +x $B/$r/python/$(uname -m)/bin/python3; done
swiftc $FT_FLAGS -O $core Tests/BridgeTests.swift -o $B/MacOS/BridgeTests
$B/MacOS/BridgeTests
