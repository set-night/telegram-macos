from pathlib import Path
import collections
import re
import sys

names = Path(sys.argv[1]).read_text().splitlines()
log = Path(sys.argv[2]).read_text()
if len(names) != 17 or len(set(names)) != 17:
    raise SystemExit("Wrong test inventory")
succeeded = re.findall(r"Test Case '-\[[\w.]+ (test\w+)\]' passed \(", log)
if collections.Counter(succeeded) != collections.Counter(names):
    raise SystemExit("Mismatched cases: " + str(succeeded))
if "Executed 17 tests, with 0 failures (0 unexpected)" not in log:
    raise SystemExit("No successful XCTest summary")
if re.search(r"Test Case .* (failed|skipped) \(", log):
    raise SystemExit("A test failed or was skipped")
print("All 17 expected tests passed in the isolated macOS package")
