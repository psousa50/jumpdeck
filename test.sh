#!/bin/sh
# Run the tests: ./test.sh
set -eu
cd "$(dirname "$0")"
mkdir -p build
swiftc -swift-version 5 -target "$(uname -m)-apple-macos14" \
  $(ls Sources/*.swift | grep -v '/main.swift$') Tests/*.swift -o build/tests
./build/tests
