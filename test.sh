#!/bin/zsh
set -eu
cd "$(dirname "$0")"
mkdir -p .build/Modules
xcrun clang -O2 -Wall -c Sources/Metrics.c -o .build/Metrics.o
for name in Safety Probe; do
    xcrun swiftc -O -module-cache-path .build/Modules -import-objc-header Sources/Metrics.h Sources/{Model,Sampler,Cleanup}.swift "Tests/$name.swift" .build/Metrics.o -o ".build/$name"
    ".build/$name"
done
