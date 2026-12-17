#!/bin/zsh
# Draws every phone to build/renders/models and checks that no part sticks out. Add a name to draw only some, such as "iPhone 8".
set -e
cd "${0:a:h}/.."; source Tools/flags.sh; mkdir -p build/renders/models; ft_lock
swiftc $FT_FLAGS -O Mac/Core/Section.swift Mac/Core/Catalog.swift Mac/Core/Specs.swift Mac/Core/Models.swift Mac/Models/*.swift Mac/Models/Parts/*.swift Tools/render_models.swift -o build/models
build/models build/renders/models "$@"
