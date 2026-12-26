---
name: swiftui-coding-standards
description: Coding, UI, accessibility and verification standards for this SwiftUI repository. Use before writing, changing, reviewing or renaming any Swift file, screen, view model, service, model or project setting.
---

<!-- Managed by dev-standards (stacks/swiftui/claude-skills/swiftui-coding-standards/SKILL.md). Edit it in https://github.com/omkarchorghe16/dev-standards and run sync.sh; local edits are overwritten. -->

# SwiftUI coding standards

This skill applies the repository's rules to Claude Code. The rules live in `.github/` and are
shared with GitHub Copilot, so there is one source of truth. Do not copy them here.

## 1. Load the rules

Read these before writing code:

- `.github/copilot-instructions.md`: product context and repository overview.
- Every `.github/instructions/*.instructions.md` file whose `applyTo` matches the files you will
  change: at least `change-hygiene`, `swiftui-coding-standards`, `ios-ui-and-accessibility`,
  `swiftui-design-system`, `swiftui-app-patterns`, `design-language` and `project`.
  `project.instructions.md` holds this app's backends, environments and screens, and wins where it is more specific.

Then read the task-specific workflow from `.github/skills/`:

| Task | Skill |
|---|---|
| Screen, view model, navigation, previews | `swiftui-screen` |
| Backend call, model, error mapping | `swift-api-client` |
| Tests and verification | `swift-testing` |

Also read any other skill in `.github/skills/` whose description matches the task.

## 2. Look at nearby code

Open the closest existing screen or service and match its style.

## 3. Check before finishing

- [ ] No URLs, `URLSession` or color literals in screens; services are typed and tested.
- [ ] All four states (loading, content, empty, error with Retry) exist and are previewed.
- [ ] Labels for VoiceOver, Dynamic Type survives the largest size, targets are 44 points.
- [ ] `swift test` passes and the app target builds (`xcodegen && xcodebuild ... generic/platform=iOS`).
- [ ] `docs/code-map.md` and other docs updated; `bash scripts/check-docs.sh` passes.
- [ ] Metrics and dashboard panels added or updated (`observability.instructions.md`), or the reason none were needed stated.
- [ ] Shared files (marked `Managed by dev-standards`) were not edited here.
