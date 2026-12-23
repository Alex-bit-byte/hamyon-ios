#!/bin/sh
# Rebuilds TestData/Hamyon-тестовые-данные-год.json from TestData/main.swift.
# Run from anywhere: sh TestData/generate.sh
set -e
cd "$(dirname "$0")/.."
tool="$(mktemp -d)/generate"
swiftc -swift-version 5 Hamyon/Model/*.swift Shared/*.swift TestData/Stub.swift TestData/main.swift -o "$tool"
"$tool" "TestData/Hamyon-тестовые-данные-год.json"
