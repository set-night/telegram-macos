set -euo pipefail
cd ../..
f=Tests/LoomTests/MetalGlassPyramidPassesTests.swift
[ ! -f $f ] || perl -pi -e 's#\b1(\.0)? / 64\b#0.015625#g, s#\b1(\.0)? / 32\b#0.03125#g if /downsampleParameters/' $f
swift build --build-tests 2>&1 | tail -30
.build/debug/LoomPackageTests.xctest "$(.build/debug/LoomPackageTests.xctest --list-tests | grep -E '^LoomToolsPortableTests\.' | sed 's|/.*||' | sort -u | paste -sd,)" 2>&1 | tail -150
