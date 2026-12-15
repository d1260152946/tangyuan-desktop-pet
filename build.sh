#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
app="汤圆桌宠.app"
bin="$app/Contents/MacOS/TangyuanDesktopPet"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" .build
cp Info.plist "$app/Contents/Info.plist"
export CLANG_MODULE_CACHE_PATH="$PWD/.build/modules"
swiftc -O 源码/Slice.swift -o .build/Slice
.build/Slice 0 1 2 3
.build/Slice --extra 0 1 2 3
.build/Slice --walk 0 1 2 3
.build/Slice --heads 0
swift 源码/Icon.swift
swiftc -target arm64-apple-macosx13.0 源码/Attention.swift 源码/Face.swift 源码/Walk.swift 源码/Companion.swift 源码/Peek.swift 源码/Yarn.swift 源码/PetView.swift 源码/Touch.swift 源码/Check.swift 源码/main.swift -o "$bin"
codesign --force --sign - "$app"
codesign --verify --strict --verbose=2 "$app"
if [[ "${1:-}" == "--check" ]]; then
    "$bin" --check
fi
