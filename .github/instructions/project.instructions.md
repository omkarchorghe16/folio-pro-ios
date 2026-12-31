---
applyTo: "**"
---

# Project rules: folio-pro-ios

Repository-specific rules. The shared rules in the other `.github/instructions/` files (managed by dev-standards)
also apply; where this file is more specific, it wins. Edit this file here.

## Layout and reference classes

- `Sources/FolioKit/`: the Swift package. `Core/` (API client, errors, dates, environment settings), then one folder per
  feature (`Sectors/`). It imports no SwiftUI view and builds and tests on macOS.
- `App/`: the app target (generated project `FolioPro.xcodeproj`, from `project.yml`). One folder per feature; screens end
  in `Screen`. `Theme.swift` holds the colors.
- `Widget/`: the Home Screen widget, a target of its own. It only reads the `PortfolioSnapshot` file the app writes; it never calls a
  backend or reads the session.
- `App/Shared/Compact.swift`: the rows, badge, grid and buttons every page is built from; `testAWatchlistShowsAtLeastNineStocksAtOnce` guards the density.
- Copy `Sectors` (`SectorsService`, `SectorsViewModel`, `SectorsScreen`, `SectorRow`) when adding a screen.

## Backends and environments

- One base address serves both backends: the web app's nginx (port 8090 in Dev) sends `/api/v1/...` to
  folio-portfolio-api and every other `/api/...` to folio-market-feed-svc. The app never knows which backend answers.
  Paths are those of the web app's services (`../folio-pro-ui/docs/code-map.md`); exact contracts are in each backend's
  `docs/api-reference.md`.
- Environments (`EnvironmentSettings`): Dev (the Mac, `host:port`, plain http allowed on the local network only) and
  Production (an https address; empty and unusable until a hosted backend exists). The Dev default comes from
  `FOLIO_DEV_HOST` in `Config/Shared.xcconfig`; personal values go in `Config/Local.xcconfig` (not committed).
- Sign in is built (`Sources/FolioKit/Auth`, `App/Auth`): tokens in the Keychain, a Bearer token on every `/api/v1` call except
  sign in, refresh, registration and `/site`, and the user ID is the account id. Never send a password or recovery code to a log
  or store it; the only secret kept on the phone is the session in the Keychain. Face ID is an app lock, not a stored password.
  Demo data (`-FolioDemo`) skips sign in.
- Never call a write endpoint (PUT, POST, DELETE) on the live Dev backends from a script or test; tests use the stub
  transport. A live check only reads (`LiveSectorsTests`, `FOLIO_LIVE=1`).

## Screens

- In scope: dashboard, portfolio, US and India watchlists, stock search and stock page, sectors, IPO, ETFs, crypto,
  mutual funds, profile, settings (without Download my data), About, Disclaimer, Privacy and Terms, CSV import, the watchlist
  column chooser, and admin (under More; admin account only): admin accounts, people and recovery, sign-in activity, page
  access and website details.
- Stock screener: Research, Stock screener (AI screens with saved results; `/api/screener`).
- Compare: Research, Compare. Its rules (which names mean the same figure, when one is better) are those of the web app's
  `features/compare`; change both together. The layout is the phone's own.
- Your mutual funds (`OwnFunds`): the rules for SIP months, sales (oldest units first), yearly return and patterns are those of the web app's
  `mutual-funds/mf-*.ts` and `portfolio/mutual-funds`; change both together, with the same test cases.
- Not on the phone (web only): logs, metrics, architecture, design guide, API coverage, endpoints, feature comparison, and
  Download my data.
- Every popup is built with `PopupFrame` and `.popup` / `.confirmPopup` (`App/Shared/Popup.swift`); no `NavigationStack`
  toolbars, `confirmationDialog` or `.alert` in a popup, so it looks like the web dialog.
- Status and phase of each screen: `docs/screens.md`.

## Verification

- `swift test` for the package; `bash scripts/check-ios-compile.sh` for the app files; `bash scripts/check-coverage.sh`
  for the coverage gate (minimum in the script; raise it as tests are added, never lower it to pass).
- `xcodegen` and an Xcode build need the iOS platform installed in Xcode; CI does the full build.

### UI tests: only the ones a change needs

The UI tests take minutes, everything else seconds, so the owner decided (2026-12-28):

1. **While developing:** only the package tests of the changed code (`swift test --filter 'Portfolio|Holding'`; not all of them for a small
   change, owner 2026-12-28; the pipeline runs all on every push), then only the one to three UI tests of the screens that changed, on one
   simulator with the newest iOS. A change without an effect on a screen needs no UI test.
2. **Look at the picture of the changed screen before any longer run.** A test can pass while the screen is wrong.
3. **Before an install, commit or push:** the same tests are enough; no full run (owner, later on 2026-12-28). A change to shared code such as
   `App/Shared`, the theme or the demo data needs one test for each kind of page it touches. Run all of them only when the owner asks.
4. **The older iOS (18.6):** only for a big layout change, or about once a week.
5. **Group small changes**, so that they share one run and one install. Do not repeat a test that passed after the last change to its screens.

Say in the report which UI tests ran and that the others did not. After a failure, run the failed tests again.

```bash
xcodegen && xcodebuild test -project FolioPro.xcodeproj -scheme FolioPro -destination 'platform=iOS Simulator,name=<simulator>' \
  -only-testing:FolioProUITests/SectorsFlowTests/testListenScrollsToTheLineBeingRead   # leave this line out to run all
```

## Documentation

Start from `docs/INDEX.md`. When a screen, service, endpoint or setup step changes, update the matching file in the
same commit: `docs/code-map.md` for any screen or service, `docs/screens.md` for status, `README.md` for commands.
`bash scripts/check-docs.sh` checks the code map and the links.

## Before finishing

- [ ] The package tests of the changed code pass and the app compiles (the UI test build, or `bash scripts/check-ios-compile.sh`).
- [ ] The UI tests of the changed screens pass and their pictures were looked at; no full run.
- [ ] `bash scripts/check-docs.sh` passes.
- [ ] Affected docs and skills updated.
