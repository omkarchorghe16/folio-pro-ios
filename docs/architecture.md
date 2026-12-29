# Architecture and decisions

## Two parts

- `FolioKit` (Swift package): models, `APIClient`, services, view models and pure rules. It imports no screen and runs
  its tests on macOS with `swift test`, so most of the app is testable without a simulator.
- The app target (`App/`): SwiftUI screens and the theme. XcodeGen builds the Xcode project from `project.yml`, so the
  project file is not committed and does not conflict.

A screen reads a view model; the view model calls a service protocol; the service uses `APIClient`, which sends through
an `HTTPTransport`. Tests replace the transport (and the service) with fakes.

```mermaid
flowchart TB
    subgraph app[App target: SwiftUI]
        screen[Screen]
    end
    subgraph kit[FolioKit: Swift package, tested on macOS]
        vm[View model<br/>MainActor, Observable] --> proto[Service protocol]
        vm --> rules[Pure rules<br/>sorting, formatting]
        proto --> live[Live service] --> client[APIClient]
        proto --> demo[Demo service]
        client --> cache[CachingTransport<br/>offline copies of reads]
        cache --> auth[Bearer transport<br/>adds and renews the token]
    end
    screen --> vm
    auth --> nginx[One address: nginx of folio-pro-ui]
    nginx --> services[accounts, portfolio, market feed]
```

## Main flow: opening the app

```mermaid
flowchart LR
    open[App opens] --> session{Session in<br/>the Keychain?}
    session -->|no| signin[Sign in screen]
    session -->|yes| lock{Face ID lock on?}
    lock -->|yes| face[Face ID] --> tabs[Tabs]
    lock -->|no| tabs
    signin --> tabs
    tabs --> read[Read]
    read -->|backend reachable| fresh[Fresh data, kept as offline copy]
    read -->|not reachable| offline[Offline copy with its time]
```

The backends and the flows behind them: `../folio-pro-ui/docs/architecture.md`.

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
| Offline copies at the transport, in Application Support | Screens need no offline code; only reads are kept, and checks and prompt editing always ask the server. iOS may empty Caches, not this folder; it is left out of backups |
| The widget only reads a small file the app writes (app group folder) | It needs no token: a refresh token works once, so a widget that renewed it could sign the person out. The price: figures are as old as the last time the app loaded the portfolio, so it shows that time |
| A phone layout, not the web's (Apple Stocks is the model) | Lists show nine or more rows, one figure in a badge that a tap changes, and the rest on the stock's page. Rules: Density in `swiftui-design-system.instructions.md` |
| Installed over Wi-Fi by a script on the Mac | A free Apple ID cannot offer a download link, and the phone is paired with the Mac anyway |
| Offline is read only | A change needs the server and says so when it fails. Keeping changes to send later could overwrite newer ones made on the web |
| Save for offline runs the screens' own services | The saved answers are then exactly the ones the screens ask for |
| Free signing from Xcode | No paid service; the app must be re-run from Xcode every 7 days |

## Not done yet

Charts (Swift Charts) and a hosted backend. What comes next: [roadmap.md](roadmap.md).
