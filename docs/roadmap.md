# Roadmap

Where the iOS app stands and what to build next. Start the next session here. Update the status lines in the same commit
that finishes a step (and `docs/screens.md`, `docs/code-map.md`).

## Decisions that still hold

- Native SwiftUI, iOS only; Android later (`docs/android-later.md`). No paid services. Developed and run on the Mac
  (simulator); installing on a phone is postponed by the owner.
- Same backends, unchanged; one base address serves both. Dev now, Production built in but unusable until a hosted https
  backend exists. No login (user 1).
- Writes (PUT, POST, DELETE) are tested only with the stub transport, never against the live Dev data. Live checks are
  read only (`FOLIO_LIVE=1`). The repo is public: fixtures use made-up figures, never real portfolio data.
- The owner uses the Portfolio screen most.

## Done

- Shell with five tabs, Environment settings (Dev/Production, connection test, demo data), dark theme.
- Sectors: US and India, favorites first, star toggle.
- Watchlists: US and India, list choice, live prices, read only.
- Portfolio: Overview of both markets; per market totals, growth chart, allocation, sector allocation, holdings with live
  prices; read only.
- Portfolio editing: this month's entries, hide asset types, add/edit/delete holdings; Stocks and ETFs valued from
  holdings unless the typed amount is chosen; hide amounts. Writes are tested with fakes only.
- Search tab and stock page: US and India search, price, ranges, figures, watchlists, research links.
- Watchlist editing: add and remove stocks, favorite a stock or list, CSV import and export, add from the stock page.
- AI analyses of sectors and stocks, with Listen (system speech). Generating uses provider quota; tested with fakes only.
- ETFs: types with favorites and prices, AI analysis of a type and of an ETF.
- Crypto: groups and coins with favorites and AI analyses.
- Mutual Funds: categories, favorites, search, fund pages and AI analyses.
- IPO: US calendar and India lists, favorites, details, links and AI analyses.
- Admin: jobs, checks and the AI prompt editor. Jobs and saving are tested with fakes only.
- Offline: the last answer of each read is kept on the phone and shown, with a banner, when the backend cannot be reached.
- Accessibility: an automated audit of tap targets and descriptions, and screenshots at a large text size.
- App icon (`scripts/make-app-icon.swift`).
- CI on macOS (package tests, coverage gate 80%, docs check, iOS build); UI tests on the simulator with demo data.

## Where we stopped (2026-12-16)

- All planned steps are done, through Admin and polish. `main` was clean and pushed, last feature commit `f12158e` (CI
  passed). The sibling repos (web, both backends, dev-standards) had nothing uncommitted or unpushed.
- Only tested with fakes: saving changes, running Admin jobs, generating analyses.
- Not checked: VoiceOver by hand; large text on the stock page, analyses and sheets; the contrast, clipping and text
  scaling findings of Apple's accessibility audit.
- With the Mac unreachable, saved data appears only after the request times out (up to 30 seconds).

## Next, in this order

Nothing is chosen yet; the owner picks at the start of the next session. Suggested:

1. Finish the accessibility checks above.
2. Shorten the wait before saved data is shown when offline.
3. Close a known gap, starting with Portfolio (CSV import, asset type rename and delete), the screen used most.

## Known gaps and ideas

- Watchlist column preferences are not used: the phone list has no columns, and saving would change the web table.
  Reordering lists is web only.
- Portfolio still web only: CSV import, adding sub asset types, renaming and deleting asset types, suggesting the sector
  of a new holding.

- Never looked at the screens with the owner's real data on the simulator (only demo data and read-only decode checks).
- Phone install not done: needs a newer Xcode for iOS 26, Developer Mode, a free Apple ID (`docs/setup-and-run.md`).
- Git history of the first two commits contains the owner's Mac hostname and LAN IP; harmless, not rewritten.
- ETFs, web only: adding types and ETFs, reordering, CSV import and export, notes.
- Crypto, web only: adding groups and coins, reordering, notes.
- Mutual Funds, web only: reordering, the fund house filter, top funds, fund houses.
- Admin: no links to the log dashboard or Swagger.
- Analyses: no charts, PDF, reading speed, industry analyses or "not listed" ticker warnings.
