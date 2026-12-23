#!/bin/bash
set -uo pipefail
git config --global --add safe.directory '*'
here=$PWD/.github/studio status=0
for variant in $(cat "$here/variants"); do
    work=/var/tmp/$variant
    cp -R "$here/harness" "$work"
    mkdir -p "$work/Studio"
    cp "$work"/Stubs/*.swift "$work/Studio/"
    for name in StudioDeveloperSession StudioDiff StudioEditStreamer StudioModel StudioToolGuard StudioEditorAdapter; do
        for folder in "" Portable/; do
            git show "$variant:packages/AssistantStudio/Sources/AssistantStudio/$folder$name.swift" > "$work/Studio/$name.swift" 2>/dev/null && break || rm -f "$work/Studio/$name.swift"
        done
    done
    grep -q CFAbsoluteTime "$work/Studio/StudioDiff.swift" 2>/dev/null && printf 'import Foundation\ntypealias CFAbsoluteTime = Double\nfunc CFAbsoluteTimeGetCurrent() -> Double { Date().timeIntervalSinceReferenceDate }\n' > "$work/Studio/Clock.swift"
    { printf '@testable import AssistantStudio\nimport XCTest\n\nfinal class ShippedTests: DeveloperTestCase {\n'; git show HEAD~1:packages/AssistantStudio/Tests/AssistantStudioTests/DeveloperSessionTests.swift | sed -n '/func testUndoDropsTheCancelledTextOfAQueuedFile/,/func testSelfRepair/{/func testSelfRepair/d;p}'; echo '}'; } > "$work/Tests/ShippedTests.swift"
    echo "VARIANT $variant $(git rev-parse "$variant")"
    (
        cd "$work" && swift build --build-tests 2>&1 || exit 1
        for name in $(sed -n 's/^    func \(test[A-Za-z]*\)().*/\1/p' Tests/SessionTests.swift Tests/ShippedTests.swift); do
            if swift test --skip-build --filter "/$name\$" > one.log 2>&1 && grep -q "Executed 1 test, with 0 failures" one.log; then echo "RESULT $variant passed $name"; else echo "RESULT $variant FAILED $name"; grep -a 'error:\|Fatal' one.log | cut -c1-200 | head -4; fi
        done
    ) || status=1
done
exit $status
