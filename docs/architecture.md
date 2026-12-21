# Architecture and decisions

## Two parts

- `FolioKit` (Swift package): models, `APIClient`, services, view models and pure rules. It imports no screen and runs
  its tests on macOS with `swift test`, so most of the app is testable without a simulator.
- The app target (`App/`): SwiftUI screens and the theme. XcodeGen builds the Xcode project from `project.yml`, so the
  project file is not committed and does not conflict.

A screen reads a view model; the view model calls a service protocol; the service uses `APIClient`, which sends through
an `HTTPTransport`. Tests replace the transport (and the service) with fakes.

## Decisions

| Decision | Why |
|---|---|
| Native SwiftUI, iOS only | Best fit for one iPhone; Android comes later (`docs/android-later.md`) |
| Backends unchanged | One base address serves both, because the web app's nginx already routes them |
| iOS 18 deployment target | Builds with the Xcode that is installed and runs on newer iOS |
| Dev and Production environments | Production is built in but unusable until a hosted https backend exists |
| Sign in with the accounts API; Face ID app lock | Same accounts as the web app. Tokens in the Keychain, renewed one at a time. Face ID only decides who may open the app; no password is stored for it |
| Plain http only for the local network | `NSAllowsLocalNetworking`; any other address must be https |
| No third-party packages | Fewer things to maintain and update |
| Offline copies at the transport, in Caches | Screens need no offline code; only reads are kept, and checks and prompt editing always ask the server |
| Free signing from Xcode | No paid service; the app must be re-run from Xcode every 7 days |

## Not done yet

Charts (Swift Charts), authentication, a hosted backend.
