R=../../Sources/LoomCore/ScrollRequest.swift
desk() { swift test --filter ScrollActionsTests > "$RUNNER_TEMP/desk.log" 2>&1; echo "CHECK $1: exit $?, $(grep -oE 'Executed [0-9]+ tests?, with [0-9]+ failures?' "$RUNNER_TEMP/desk.log" | tail -1), failed: $(grep -oE 'ScrollActionsTests.test[A-Za-z]+ : XCTAssert' "$RUNNER_TEMP/desk.log" | grep -oE 'test[A-Za-z]+' | sort | uniq -c | tr '\n' ' '), build errors: $(grep -cE '\.swift:[0-9]+:[0-9]+: error:.*(cannot|missing|expected)' "$RUNNER_TEMP/desk.log")"; }
desk "with the change"
cp $R "$RUNNER_TEMP/keep"; perl -pi -e 's/edgeTolerance: CGFloat = 0\.5/edgeTolerance: CGFloat = 0/' $R
cmp -s $R "$RUNNER_TEMP/keep" && echo "CHECK nothing was changed"
desk "without the tolerance"
cp "$RUNNER_TEMP/keep" $R
