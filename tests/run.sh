#!/bin/sh
set -e
cd "$(dirname "$0")/.."
mkdir -p build
swiftc LunchBuddy/LunchPicker.swift LunchBuddy/LunchData.swift LunchBuddy/Catalog.swift tests/main.swift -o build/logic-tests
./build/logic-tests
