# Folio Pro for iOS

A native SwiftUI app for iPhone with the same pages as the Folio Pro web app (`../folio-pro-ui`), using the same two
backends unchanged: `folio-portfolio-api` and `folio-market-feed-svc`. It is for personal use: it is installed from
Xcode onto your own iPhone, with no App Store or paid Apple account. Nothing in the app is investment advice.

Status: phase 1. The app shell, the Dev/Production environment settings and the **Sectors** screen work. The other
screens are listed in [docs/screens.md](docs/screens.md) with their phase.

## Quick start

| I want to | Command or step | Details |
|---|---|---|
| Run the package tests | `swift test` | No simulator needed; 36 tests, coverage gate with `bash scripts/check-coverage.sh` |
| Check the app compiles for iOS | `bash scripts/check-ios-compile.sh` | Needs only Xcode's iOS SDK |
| Generate the Xcode project | `xcodegen` | Creates `FolioPro.xcodeproj` from `project.yml` (not committed) |
| Run on my iPhone | open `FolioPro.xcodeproj`, pick the phone, press Run | One-time setup: [docs/setup-and-run.md](docs/setup-and-run.md) |
| Point the app at my backends | More, Environment, Dev address | Your Mac's `name.local:8090`; the Mac's dev stack must be running |
| Read the real backends once | `FOLIO_LIVE=1 FOLIO_DEV_HOST=<mac>:8090 swift test --filter LiveSectorsTests` | Read-only |
| Check the docs | `bash scripts/check-docs.sh` | Also run by the pipeline |

## Documentation

Open the one file that answers your question; `docs/INDEX.md` says which.

| Topic | File |
|---|---|
| Which file answers what | [docs/INDEX.md](docs/INDEX.md) |
| Screen → view model → service → endpoint | [docs/code-map.md](docs/code-map.md) |
| Web screen by iOS screen, with status and phase | [docs/screens.md](docs/screens.md) |
| Xcode, installing on the phone, environments, troubleshooting | [docs/setup-and-run.md](docs/setup-and-run.md) |
| Decisions and architecture | [docs/architecture.md](docs/architecture.md) |
| Android, later | [docs/android-later.md](docs/android-later.md) |

## Known gaps

- There is no login. Every call acts as user 1, as in the web app, and both backends are development-only.
- Production is configured in the app but unused: there is no hosted backend yet.
- The app has been compiled and unit tested, but not yet run on a simulator or a phone: see
  [docs/setup-and-run.md](docs/setup-and-run.md) for what the Mac needs first.
- No UI tests yet; they need the iOS simulator platform.
