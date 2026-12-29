---
name: swiftui-screen
description: Add or change a SwiftUI screen with its view model, states, previews and tests, following the repository's package-plus-app layout.
---

<!-- Managed by dev-standards (stacks/swiftui/skills/swiftui-screen/SKILL.md). Edit it in https://github.com/omkarchorghe16/dev-standards and run sync.sh; local edits are overwritten. -->

# SwiftUI screen workflow

Read `.github/instructions/swiftui-coding-standards.instructions.md` and `ios-ui-and-accessibility.instructions.md`
first. Copy the closest existing screen.

## Steps

1. **Models and service (package).** Add the `Codable` models and a service protocol with a live implementation on the
   API client (see the `swift-api-client` skill). Check the endpoint in the backend's `docs/api-reference.md`.
2. **View model (package).** `@MainActor @Observable`, a state enum, `load()`, `refresh()` and one method per user
   action. Optimistic changes (a favorite star) revert and report on failure.
3. **Screen (app).** A `<Name>Screen` that reads only the view model: loading, content, empty and error with Retry,
   pull to refresh, `.task { await model.load() }`. Add navigation in the tab or list that opens it.
   Lay it out by the Density section of `swiftui-design-system.instructions.md`: low rows, controls in the navigation bar,
   details one tap away. Do not copy the web page's layout.
4. **Previews.** `#Preview` for each state using fixture data from the package.
5. **Tests.** View model tests with a fake service (loading, loaded, empty, failed, an action and its revert). UI tests for
   a main path when the screen is a main path.
6. **Docs.** Add the screen to `docs/code-map.md` (screen, view model, service, endpoint) and `docs/screens.md`. Run
   `bash scripts/check-docs.sh`.

## Done when

- [ ] All four states are previewed and reachable.
- [ ] `swift test` passes and the app target builds for iOS.
- [ ] A list shows at least nine rows on a 6.1-inch phone, and the main figure is visible without scrolling.
- [ ] No URL, `URLSession` or color literal in a screen.
- [ ] VoiceOver labels and Dynamic Type checked in a preview.

## Observability

Follow `observability.instructions.md`: decide how this would fail, and add or update the metric and dashboard panel that
shows it, or state why none is needed.
