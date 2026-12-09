#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")"
mkdir -p build
xcrun swiftc -module-cache-path "$PWD/build/ModuleCache/tests" \
    Sources/AccessibilityStatus.swift Sources/SettingsTheme.swift Sources/AppLanguage.swift Sources/DiagnosticLog.swift Sources/LaunchGuide.swift Sources/WindowPlacement.swift Sources/WindowDiscovery.swift Sources/WindowRules.swift Sources/UpdateChecker.swift Tests/PlacementTests.swift -o build/placement-tests
build/placement-tests
