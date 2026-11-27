#!/usr/bin/env bash
# Tests the tests: runs task 001's hidden tests against four versions of LocalTimeParser and
# checks that each gets the result it must (see tasks/README.md):
#
#   buggy        the code as reported (DateFormatter)  → the hidden tests must FAIL
#   hardcoded    a "fix" for the reported cities       → must FAIL
#   reference    the fix on main                       → must PASS
#   alternative  a correct fix, written another way    → must PASS
#
# Runs anywhere Swift runs (Linux CI, or macOS): `tasks/grade.sh` from the repository root.
set -euo pipefail

PACKAGE=Packages/AtmosKit
TARGET=$PACKAGE/Sources/AtmosData/Mappers/LocalTimeParser.swift
HIDDEN_TEST=$PACKAGE/Tests/AtmosDataTests/ClockChangeHiddenTests.swift
TASK=tasks/001-dst-gap
BACKUP=$(mktemp)
cp "$TARGET" "$BACKUP"
trap 'cp "$BACKUP" "$TARGET"; rm -f "$BACKUP" "$HIDDEN_TEST"' EXIT
cp "$TASK/hidden/ClockChangeHiddenTests.swift" "$HIDDEN_TEST"

failures=0
for entry in buggy:fail hardcoded:fail reference:pass alternative:pass; do
    candidate=${entry%%:*}
    expected=${entry##*:}
    cp "$TASK/candidates/$candidate.swift" "$TARGET"
    if (cd "$PACKAGE" && swift test --filter ClockChangeHiddenTests) > "grade-$candidate.log" 2>&1; then
        actual=pass
    else
        actual=fail
    fi
    if [ "$actual" = "$expected" ]; then
        echo "ok      $candidate: hidden tests $actual, as they must"
    else
        echo "error: $candidate: the hidden tests should $expected but they ${actual}ed"
        grep -E "✘|error:" "grade-$candidate.log" | head -15
        failures=$((failures + 1))
    fi
done
rm -f grade-*.log
exit "$failures"
