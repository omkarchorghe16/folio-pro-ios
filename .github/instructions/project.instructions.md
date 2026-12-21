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
  mutual funds, and admin (under More; shown to admin users only once login exists).
- Stock screener: Research, Stock screener (AI screens with saved results; `/api/screener`).
- Out of scope while they are mock data in the web app: profile, settings.
- Status and phase of each screen: `docs/screens.md`.

## Verification

- `swift test` for the package; `bash scripts/check-ios-compile.sh` for the app files; `bash scripts/check-coverage.sh`
  for the coverage gate (minimum in the script; raise it as tests are added, never lower it to pass).
- `xcodegen` and an Xcode build need the iOS platform installed in Xcode; CI does the full build.

## Documentation

Start from `docs/INDEX.md`. When a screen, service, endpoint or setup step changes, update the matching file in the
same commit: `docs/code-map.md` for any screen or service, `docs/screens.md` for status, `README.md` for commands.
`bash scripts/check-docs.sh` checks the code map and the links.

## Before finishing

- [ ] `swift test` passes and `bash scripts/check-ios-compile.sh` is ok.
- [ ] `bash scripts/check-docs.sh` passes.
- [ ] Affected docs and skills updated.
