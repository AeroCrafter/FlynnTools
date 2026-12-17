# Shared compiler settings. Without the Command Line Tools SDK, Xcode's own SDK is used.
FT_SDK=${FT_SDK:-/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk}
[ -d $FT_SDK ] || FT_SDK=$(xcrun --sdk macosx --show-sdk-path)
FT_FLAGS=(-parse-as-library -swift-version 5 -sdk $FT_SDK -module-cache-path "$PWD/.cache" -target ${FT_ARCH:-$(uname -m)}-apple-macosx14.0)
ft_lock() { until mkdir .buildlock 2>/dev/null; do sleep 2; done; trap 'rmdir .buildlock 2>/dev/null' EXIT; }
