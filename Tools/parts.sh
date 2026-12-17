#!/bin/zsh
# Renders every teardown part to build/renders/parts for inspection.
set -e
cd "${0:a:h}/.."; source Tools/flags.sh; mkdir -p build/renders/parts; ft_lock
swiftc $FT_FLAGS -O Mac/Core/Section.swift Mac/Core/Catalog.swift Mac/Core/Specs.swift Mac/Core/Models.swift Mac/Models/*.swift Mac/Models/Parts/*.swift Tools/render_parts.swift -o build/parts
build/parts build/renders/parts "$@"
