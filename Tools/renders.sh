#!/bin/zsh
# Draws every model in every colour from four angles into build/catalog. build.sh bundles them, so the app never waits to draw a phone.
# Add model names to draw only some. Existing pictures are kept: delete build/catalog to start again.
set -e
cd "${0:a:h}/.."; source Tools/flags.sh; mkdir -p build/catalog
core=(${(f)"$(ls Mac/Core/*.swift | grep -v Commands.swift)"})
( ft_lock; swiftc $FT_FLAGS -O $core Mac/Models/*.swift Mac/Models/Parts/*.swift Tests/Renders.swift -o build/render-catalog )
build/render-catalog build/catalog "$@"
