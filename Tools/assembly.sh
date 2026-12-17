#!/bin/zsh
# Renders the whole phone closed and exploded to build/renders/assembly.
set -e
cd "${0:a:h}/.."; source Tools/flags.sh; mkdir -p build/renders/assembly; ft_lock
swiftc $FT_FLAGS -O Mac/Core/Section.swift Mac/Core/Catalog.swift Mac/Core/Specs.swift Mac/Core/Models.swift Mac/Models/*.swift Mac/Models/Parts/*.swift Tools/render_assembly.swift -o build/assembly
build/assembly build/renders/assembly
