set -o pipefail
D=Sources/LoomDesktop
perl -pi -e 's/, secret: !s\.secretField\.isEmpty && !s\.secure\)/)/' $D/Field.swift
swift test --filter SecretTextTests 2>&1 | grep -E "error:|Test Case .*(passed|failed)|Executed" > $OUT/without-field.txt
git checkout -q -- $D/Field.swift
perl -pi -e 's/face, ink, secret: !e\.style\.secretField\.isEmpty\)/face, ink)/' $D/Painter.swift
swift test --filter SecretTextTests 2>&1 | grep -E "error:|Test Case .*(passed|failed)|Executed" > $OUT/without-code.txt
git checkout -q -- $D/Painter.swift
git diff --stat > $OUT/left.txt; for f in $OUT/*.txt; do echo "== $f"; cat $f; done; true
