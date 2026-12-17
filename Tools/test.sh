#!/bin/zsh
# Builds and runs every test that works without Xcode.
set -e
cd "${0:a:h}/.."; source Tools/flags.sh; mkdir -p build; ft_lock
core=(${(f)"$(ls Mac/Core/*.swift | grep -v Commands.swift)"})      # Commands needs the app layer
swiftc $FT_FLAGS $core Phone/Rhythm.swift Tests/CoreTests.swift -o build/CoreTests
swiftc $FT_FLAGS Shared/Checkup.swift Tests/InspectionTests.swift -o build/InspectionTests
build/CoreTests; build/InspectionTests
python3 -B Tests/test_helper.py
