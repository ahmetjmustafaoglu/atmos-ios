# Progress — hand-over note

> Read this first at the start of every work session (human or AI). Update it at the end.

**Current step:** 07, quality & release ✅ done. **iOS v1.0.0 is complete.**
**Next up:** the same seven steps for React Native ([atmos-react-native](https://github.com/ahmetjmustafaoglu/atmos-react-native)), bare React Native CLI
**Last updated:** 2026-11-11

## Status

| Step | Status | Branch |
|---|---|---|
| 01 Planning | ✅ Done | `step-01-planning` |
| 02 Project structure | ✅ Done | `step-02-project-structure` |
| 03 Domain layer | ✅ Done | `step-03-domain-layer` |
| 04 Data layer | ✅ Done | `step-04-data-layer` |
| 05 Presentation / UI | ✅ Done | `step-05-presentation-ui` |
| 06 Integration | ✅ Done | `step-06-integration` |
| 07 Quality & release | ✅ Done | `step-07-quality-release` |

## Fixes after 1.0.0
- **Arabic time order** (`fix/arabic-time-order`): times were wrapped in a left-to-right
  isolate, so Arabic "7:46 ص" showed the AM/PM word first for a right-to-left reader. Times now
  use a *first strong* isolate (U+2068): Arabic times read right to left, English and Turkish
  times stay left to right. Found by comparing with the Flutter app's Arabic screenshots.
  **Lesson:** "isolate every value" is not right for every value; a time contains a word. Four
  apps of the same product review each other. (Compiled and tested on macOS in CI only: the
  presentation target does not build on Linux.)
- **UI test network wait** (`fix/ui-test-network-wait`): after the merge above, the Arabic
  journey failed on `main` with the same code that had just passed: Open-Meteo was slow, and the
  test waited 30 s while the app correctly retries for up to ~48 s. The test now waits 60 s.
  60 s failed too, in two languages. A request from the agent's machine then got **429 Too
  Many Requests** from Open-Meteo: its free tier limits each IP address, and CI machines share
  addresses. The app correctly shows its error screen (a 4xx is not retried), so the test now
  does what a user does there: it taps "Try again", at most twice, and on failure lists the
  texts on the screen. **Lessons:** a test against a real network needs a budget at least as
  long as the app's own; and a failure must say what was on the screen, or you guess.
- **Missing day on clock-change days** (`fix/dst-gap`): `DateFormatter` returned nil for a
  midnight that does not exist (clocks jumping forward at midnight), so that day vanished from
  the 7-day list; repeated hours resolved to their second occurrence; and on Linux it even
  crashed on some zones. Found while turning the same bug in the React Native app into a graded
  task. `LocalTimeParser` now reads the digits itself and applies the "compatible" rule with
  `TimeZone.secondsFromGMT`; tested over every clock change in every zone, on Linux and macOS.
  **Lesson:** one bug found in one app is a question to ask every other app.
- **Retry 429 "Too Many Requests"** (`fix/retry-429`, ADR-0010): the owner decided that a
  rate-limited request is retried, waiting the server's `Retry-After` (up to 10 s), instead of
  showing an error. Same rule in all four apps; API_CONTRACT §4 updated. `HTTPClient` now
  returns an `HTTPResponse` that carries the header.

## After 1.0 (optional)
- Native-speaker review of tr and ar; VoiceOver pass on a real iPhone.
- Snapshot comparison in CI (fail on unexpected screenshot changes).
- TestFlight upload from CI with App Store Connect API keys.

## Process rule
After a step is merged into `main`, add the "📍 You are on Step N" section to the top of
that step branch's README (see earlier branches for the format), then push the branch. Doing
it after the merge keeps `main`'s README free of step sections.

## Hand-over done (2026-11-27)
- `fix/dst-gap` (clock-change fix) and `fix/github-name` (renamed account links) are merged
  into `main` with `--no-ff`; CI on `main` is green.
- `fix/github-name` first failed SwiftLint (`line_length`, 122 > 120 in `AboutContent.swift`);
  the link line is now wrapped.
- `release/1.0` was not moved.

## Notes for the next session
- Real Open-Meteo responses are in `docs/api/samples/`.
- Bundle identifier: `dev.ahmedabusada.atmos`.
- SwiftLint cannot run in the cloud sandbox; CI reports its findings as annotations.
- Cloud sessions have no Xcode: domain and data build with the Linux Swift toolchain
  (install it to `/opt/swift`); anything with SwiftUI is verified in CI on macOS.
