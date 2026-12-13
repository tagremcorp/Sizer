#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
out=$(mktemp -d)
swiftc -swift-version 5 -framework AppKit -framework Carbon -framework ServiceManagement \
  $(ls Sources/*.swift | grep -v main.swift) tests/main.swift -o "$out/sizer-tests"
"$out/sizer-tests"
rm -r "$out"
