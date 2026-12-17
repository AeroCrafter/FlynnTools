#!/bin/zsh
# Renders every teardown part to build/renders/parts for inspection.
set -e
cd "${0:a:h}/.."; source Tools/flags.sh; mkdir -p build/renders/parts; ft_lock
swiftc $FT_FLAGS -O Mac/Models/ModelKit.swift Mac/Models/Batch.swift Mac/Models/Parts/*.swift Tools/render_parts.swift -o build/parts
build/parts build/renders/parts "$@"
