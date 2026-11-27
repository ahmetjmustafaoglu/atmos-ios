# Tasks: turning a real bug into a fair, checkable task (iOS)

The method used for coding exercises, hiring tests and AI-agent evaluations: take a **real,
hard bug**, describe it as a task, and grade answers with tests that accept **any correct
solution** and reject **hard-coded** ones. The same method exists in the
[React Native](https://github.com/ahmetjmustafaoglu/atmos-react-native/blob/task/dst-midnight-day/tasks/README.md),
[Android](https://github.com/ahmetjmustafaoglu/atmos-android/tree/task/arabic-value-order/tasks) and
[Flutter](https://github.com/ahmetjmustafaoglu/atmos-flutter/tree/task/arabic-time-digits/tasks)
repositories, each with a real bug of its own.

```
tasks/
├── grade.sh                         ← tests the tests (CI: "Task grader", on macOS)
└── 001-dst-gap/
    ├── ISSUE.md                     ← what the solver gets: symptom, background, specification
    ├── hidden/ClockChangeHiddenTests.swift ← the grading tests, with their oracle
    └── candidates/
        ├── buggy.swift              ← the code as reported (DateFormatter)  → must FAIL
        ├── hardcoded.swift          ← a "fix" for the reported cities        → must FAIL
        ├── reference.swift          ← the fix now on main                    → must PASS
        └── alternative.swift        ← a correct fix, written differently     → must PASS
```

This branch is **the repository as the solver receives it**: `LocalTimeParser.swift` holds the
reported code, and the tests that would give the answer away live in `tasks/hidden/`.

## The bug
`DateFormatter` returns `nil` for a local time that does not exist. Where clocks jump forward
at midnight (Santiago, Havana, the Azores), the daily date `"2026-09-06"` is such a time, so
`ForecastMapper` skipped that day: the 7-day list had six days. It also resolved a repeated
hour to its second occurrence. It was found while turning the same bug in the React Native app
into a task: **one bug found in one app is a question to ask every other app.**

## How the tests stay fair
| Principle | Here |
|---|---|
| **Oracle, not our fix** | the expected instant comes from `TimeZone.secondsFromGMT` and the rule in ISSUE.md, never from `reference.swift` |
| **Generated cases** | every clock change in every zone in 2026–2027 (`nextDaylightSavingTimeTransition`), the minutes around each one, and each change's daily dates |
| **Two correct methods pass** | `alternative.swift` checks candidate instants by turning them back into a clock reading with `Calendar`, a different algorithm |
| **Hard-coding fails** | `hardcoded.swift` fixes Santiago and Havana's midnights and passes the reporter's example, but fails everything else |
| **Grade only the issue** | see "what went wrong" below |
| **Grade on the real platform** | CI grades on macOS: on Linux, the old `DateFormatter` code even crashes, which would fail it for the wrong reason |

## Run it
```bash
tasks/grade.sh
# ok      buggy: hidden tests fail, as they must
# ok      hardcoded: hidden tests fail, as they must
# ok      reference: hidden tests pass, as they must
# ok      alternative: hidden tests pass, as they must
```

## What went wrong while building it
**A hidden test graded something the issue never asked for.** The first hidden tests included
`main`'s "any other text is refused" test. The old `DateFormatter` code accepts some malformed
text, so that test failed the buggy code, but it would also fail a *correct* clock-change fix
that kept `DateFormatter`. Input strictness is not this task, so the test was replaced by a
minimal contract check. **Lesson:** every hidden test must trace back to a sentence in
ISSUE.md; anything else punishes solutions for things you never asked.

## In a real evaluation
Keep `hidden/` and `candidates/` outside the repository the solver works in, give them
`ISSUE.md` and this branch, and grade with the hidden tests plus the project's own checks.
