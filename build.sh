#!/bin/zsh
set -eu
cd "$(dirname "$0")"
export MACOSX_DEPLOYMENT_TARGET=26.0
app="${BUILD_OUTPUT:-SysEye.app}"
mkdir -p .build/Modules "$app/Contents/MacOS" "$app/Contents/Resources"
xcrun clang -O2 -Wall -c Sources/Metrics.c -o .build/Metrics.o
xcrun swiftc -target "$(uname -m)-apple-macosx${MACOSX_DEPLOYMENT_TARGET}" -O -whole-module-optimization -module-cache-path .build/Modules -module-name SysEye -import-objc-header Sources/Metrics.h Sources/*.swift .build/Metrics.o -o .build/SysEye
if [[ ! -f .build/SysEye.icns || Assets/SysEye.png -nt .build/SysEye.icns || Icon.swift -nt .build/SysEye.icns ]]; then
    xcrun swift -module-cache-path .build/Modules Icon.swift
fi
cp .build/SysEye.icns "$app/Contents/Resources/"
cp Info.plist "$app/Contents/"
install -m 755 .build/SysEye "$app/Contents/MacOS/SysEye"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
echo "Built $PWD/$app"
