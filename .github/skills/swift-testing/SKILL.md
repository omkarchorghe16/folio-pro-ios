---
name: swift-testing
description: Add or run tests for a SwiftUI app - package unit tests with Swift Testing, view model tests with fakes, UI tests for main paths, and the coverage gate.
---

<!-- Managed by dev-standards (stacks/swiftui/skills/swift-testing/SKILL.md). Edit it in https://github.com/omkarchorghe16/dev-standards and run sync.sh; local edits are overwritten. -->

# Swift testing and verification workflow

## What runs where

- `swift test` (package, macOS, no simulator): models, API client with a stub transport, services, view models, pure
  rules. This is where nearly all tests live and what the pipeline runs on every push.
- `xcodebuild build -destination 'generic/platform=iOS'` with signing off: proves the app target compiles.
- UI tests (`AppUITests`, simulator): the main paths with the app started in demo mode (fixture data, no network). Each
  main path gets one.

## Conventions

- Use Swift Testing (`import Testing`, `@Test`, `#expect`) for new tests; XCTest only for UI tests.
- Fakes are small structs conforming to the service protocol; a fake can be set to succeed, return empty or throw.
- Fixtures are real answers, trimmed and anonymized, in `Tests/<Name>KitTests/Fixtures/`. No real account data or keys.
- A test never calls the network. A live check is gated by an environment variable (`FOLIO_LIVE=1`) and skipped otherwise.
- Coverage: `swift test --enable-code-coverage` and a minimum line coverage for the package, a few points under the
  current value, raised as tests are added and never lowered to pass.

## Before finishing

- [ ] `swift test` passes; new logic has tests.
- [ ] The app target builds for iOS.
- [ ] `bash scripts/check-docs.sh` passes.
