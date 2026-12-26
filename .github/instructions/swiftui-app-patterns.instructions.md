---
applyTo: "**/*.swift,project.yml,Config/**"
---

<!-- Managed by dev-standards (stacks/swiftui/instructions/swiftui-app-patterns.instructions.md). Edit it in https://github.com/omkarchorghe16/dev-standards and run sync.sh; local edits are overwritten. -->

# SwiftUI application patterns

The shape every application starts with. Layout and concurrency rules are in `swiftui-coding-standards`.

- Flow: screen → view model → service protocol → `APIClient` → `HTTPTransport`. One `@Observable` environment model
  holds the settings and builds services; changing the address or the user bumps a `revision` that rebuilds screens.
- Every service has a protocol, a live implementation and a `Demo...` implementation with made-up data. A launch
  argument (`-<App>Demo`) starts the app on demo data for previews and UI tests: no network, no sign in.
- Transports wrap each other: URL session, then one that adds the access token (renewed one at a time), then one that
  answers reads from an on-device copy when the server cannot be reached, with an "Offline" banner saying how old it
  is. Only reads are copied; sign in, health checks and editors always ask the server. Signing out clears the copies.
- Errors are one `APIError` (`invalidURL`, `network`, `server`, `fieldProblems`, `decoding`) with a `userMessage`
  that carries the `X-Request-ID`. Field problems show beside their fields.
- Sign in: session in the Keychain only; a root view chooses sign in, forced password change or the app; Face ID is
  an app lock, never a stored password. The server enforces roles; the app only hides what is switched off.
- A load that finishes after a newer one started is ignored; cancellation is not an error.
- Configuration: `Config/Shared.xcconfig` (committed), `Config/Local.xcconfig` (personal, ignored). `project.yml`
  (XcodeGen) is the project; the `.xcodeproj` is not committed.
- No third-party packages without a decision recorded in `docs/architecture.md`.
- Format: 4 spaces, about 130 columns, `// MARK:` for sections of a long type, a `///` line saying what each type is
  for. CI: docs check, `swift test` with coverage gate, `xcodegen` and an unsigned iOS build.
- Never call a write endpoint of a live backend from a test or script.
