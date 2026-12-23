cd ../..
f=Sources/LoomTools/Portable/DemoToolPane.swift
cp "$f" "$RUNNER_TEMP/pane.swift"
tests=.build/debug/LoomPackageTests.xctest
try() {
  if ! swift build --build-tests > "$RUNNER_TEMP/build.txt" 2>&1; then echo "MUTANT $1: DOES NOT BUILD" | tee -a "$OUT/breaks.txt"; grep -m3 error: "$RUNNER_TEMP/build.txt"; return; fi
  if "$tests" LoomToolsPortableTests.DemoToolPaneTests > "$RUNNER_TEMP/test.txt" 2>&1; then r=$2; else r=$3; fi
  echo "MUTANT $1: $r $(grep -oE "DemoToolPaneTests\.test[A-Za-z]+ : " "$RUNNER_TEMP/test.txt" | sort -u | tr -d ':\n')" | tee -a "$OUT/breaks.txt"
}
try "0 none" "tests pass" "TESTS FAIL"
n=0
while IFS='|' read -r name from to; do
  n=$((n + 1))
  FROM="$from" TO="$to" perl -0pe 's/\Q$ENV{FROM}\E/$ENV{TO}/' "$RUNNER_TEMP/pane.swift" > "$f"
  if cmp -s "$f" "$RUNNER_TEMP/pane.swift"; then echo "MUTANT $n $name: NOT APPLIED" | tee -a "$OUT/breaks.txt"; continue; fi
  try "$n $name" SURVIVED caught
done <<'LIST'
same text drawn again|guard shownText != newValue else { return }|
controls stay|        removeControls()|
actions stay|        handlers.removeAll()|
old help stays|        show(help: help)|
old text stays|        text = ""|
checkbox loses its state|checked: checked))] = action|checked: nil))] = action
menu starts at the first item|selected: selected, description: description)|selected: 0, description: description)
menu loses its name|selected: selected, description: description)|selected: selected, description: "")
menu sends the first item|action(menu.indexOfSelectedItem)|action(0)
menu keeps itself alive|{ [weak menu] in if let menu { action(menu.indexOfSelectedItem) } }|{ action(menu.indexOfSelectedItem) }
field loses its value|placeField(hint, value: value)|placeField(hint, value: "")
any control runs any action|let handler = handlers[ObjectIdentifier(control)]|let handler = handlers.values.first
LIST
cp "$RUNNER_TEMP/pane.swift" "$f"
