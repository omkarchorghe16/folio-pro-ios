# Folio Pro for iOS

A native SwiftUI app for iPhone with the same pages as the Folio Pro web app (`../folio-pro-ui`), using the same two
backends unchanged: `folio-portfolio-api` and `folio-market-feed-svc`. It is for personal use: it is installed from
Xcode onto your own iPhone, with no App Store or paid Apple account. Nothing in the app is investment advice.

Status: the shell, environments, Sectors, Watchlists and Portfolio (read only) work. What is done and what comes next is in
[docs/roadmap.md](docs/roadmap.md); each screen is in [docs/screens.md](docs/screens.md).

## Quick start

| I want to | Command or step | Details |
|---|---|---|
| Run the package tests | `swift test` | No simulator needed; 36 tests, coverage gate with `bash scripts/check-coverage.sh` |
| Run the UI tests | `xcodegen && xcodebuild test -project FolioPro.xcodeproj -scheme FolioPro -destination 'platform=iOS Simulator,name=iPhone 16 Pro Max'` | Needs the iOS platform in Xcode; uses demo data |
| Check the app compiles for iOS | `bash scripts/check-ios-compile.sh` | Needs only Xcode's iOS SDK |
| Generate the Xcode project | `xcodegen` | Creates `FolioPro.xcodeproj` from `project.yml` (not committed) |
| Run on my iPhone | open `FolioPro.xcodeproj`, pick the phone, press Run | One-time setup: [docs/setup-and-run.md](docs/setup-and-run.md) |
| Install the latest version on my iPhone over Wi-Fi | double-click `Install on iPhone.command` | Same as `bash scripts/install-on-iphone.sh`; details in [docs/setup-and-run.md](docs/setup-and-run.md) |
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
| Status and next steps | [docs/roadmap.md](docs/roadmap.md) |
| Android, later | [docs/android-later.md](docs/android-later.md) |

## Known gaps

- Sign in and registration work against folio-accounts-api (no email is sent: a recovery code resets a forgotten password). Face ID
  can lock the app (More, Account and security). The admin signs in with the name `admin`. Both backends are development-only.
- Production is configured in the app but unused: there is no hosted backend yet.
- The app runs on the iPhone 16 Pro Max simulator (iOS 18.6) and its UI tests pass; it has not been run on a physical
  phone yet (see [docs/setup-and-run.md](docs/setup-and-run.md)).
- UI tests cover Sectors and the More and Environment screens with demo data only.
