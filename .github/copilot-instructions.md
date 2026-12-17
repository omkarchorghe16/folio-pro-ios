# Copilot instructions — folio-pro-ios

## Product context

Folio Pro for iOS is a native SwiftUI app with the same pages as the Folio Pro web app (`../folio-pro-ui`): a personal
wealth and market-research workspace. It uses the same backends unchanged: `folio-portfolio-api` (portfolio entries,
holdings, watchlists, favorites, order) and `folio-market-feed-svc` (market data, sectors, IPOs, ETFs, crypto, mutual
funds, AI analyses, prompts). Dark look: charcoal surfaces, blue actions, warm yellow accents. It is for one person and
installed from Xcode; there is no login, no App Store release and no paid service. Nothing is investment advice.

## Rules

For every code change, follow:

- `.github/instructions/project.instructions.md`: environments, backends, screens, verification and documentation for
  this app. Edited here.
- Shared standards, copied from https://github.com/omkarchorghe16/dev-standards (do not edit them here; change them
  there and run its `sync.sh`): every other file in `.github/instructions/`, among them
  `swiftui-coding-standards`, `ios-ui-and-accessibility`, `change-hygiene`, `documentation-layout`, `quality-gates`, `observability`
  and `ai-llm` (skills `swiftui-screen`, `swift-api-client`, `swift-testing`, `ai-analysis-feature`).

Reusable workflows are in `.github/skills/*/SKILL.md`. Use the relevant skill; `project.instructions.md` wins where it
is more specific.
