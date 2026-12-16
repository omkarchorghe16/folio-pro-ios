---
applyTo: "**/*.swift,Package.swift,project.yml"
---

<!-- Managed by dev-standards (stacks/swiftui/instructions/swiftui-coding-standards.instructions.md). Edit it in https://github.com/omkarchorghe16/dev-standards and run sync.sh; local edits are overwritten. -->

# SwiftUI coding standards

## Structure

- Native SwiftUI, Swift concurrency (`async`/`await`, actors), Swift 6 language mode. No Combine for new code, no
  UIKit unless SwiftUI cannot do it (wrap it in one small `UIViewRepresentable`).
- Two parts, so logic is testable without a simulator:
  - a Swift package (`Sources/<Name>Kit`): models, API clients, services, view models and pure rules. It builds and
    tests on macOS with `swift test`; it imports no UIKit and no SwiftUI views.
  - the app target (`App/`): `@main`, screens, components and theme. Screens hold layout; they call a view model.
- The Xcode project is generated from `project.yml` (XcodeGen) and is not committed. Change `project.yml`, not the
  project.
- File names are the type name: `SectorsViewModel.swift`, `SectorsScreen.swift`. Screens end in `Screen`, reusable
  pieces in `View` or `Row`. Folders are by feature: `Sectors/`, `Watchlists/`, not by kind.

## Readable files

- One job per file; split a file that passes about 300 lines into parts with names that say what they do.
- A view model is `@MainActor @Observable`, owns the loading state as an enum (`idle`, `loading`, `loaded`, `failed`),
  and is the only thing a screen reads. It depends on a protocol, so tests pass a fake.
- Business rules (sorting, grouping, formatting numbers) are pure functions in the package with tests.

## Data and errors

- All HTTP goes through the package's API client. A screen or view model never builds a URL or a `URLRequest`.
- Models are `Codable`, `Sendable` structs matching the service's JSON (`docs/api-reference.md` of the backend). Optional
  fields are optionals; never force-unwrap decoded data.
- A failed call shows a message and a Retry button. An empty list shows an empty state. A missing value shows `—`.
- Base URLs come from the selected environment (Dev, Production), never from a literal in a feature.

## Concurrency

- UI state changes on `@MainActor`. Cancel work when a screen disappears (`.task` does this). Never block the main
  thread.
- Network calls are `async throws`; show progress while they run and ignore a result that arrives after the user moved on.

## Safety and privacy

- Secrets go in the Keychain, never in `UserDefaults`, source or logs. Do not log request bodies or tokens.
- App Transport Security stays on. Local development uses `NSAllowsLocalNetworking`, never `NSAllowsArbitraryLoads`.
- Ask for a permission only when the feature needs it, with a plain-language reason in `Info.plist`.
