# Setup and run

The app is installed from Xcode onto your own iPhone. This needs no paid Apple account and no App Store.

## One-time Mac setup

1. Install Xcode from the App Store and open it once. Its version must support your iPhone's iOS: Xcode 16.4 (iOS SDK
   18.5) cannot install onto a phone running a newer iOS, such as iOS 26, so update macOS and Xcode if the phone is
   newer. The app itself targets iOS 18.0 and later and runs on newer versions.
2. Point the command line at Xcode: `sudo xcode-select -s /Applications/Xcode.app`.
3. In Xcode, Settings, Components (or Platforms), download the iOS platform (about 8 GB). It is needed for
   `xcodebuild`, previews and the simulator.
4. `brew install xcodegen`.
5. Sign in to Xcode with your Apple ID (Settings, Accounts). A free Apple ID is enough.
6. Copy `Config/Local.xcconfig.example` to `Config/Local.xcconfig`; set `FOLIO_DEV_HOST` to your Mac's name and port
   (`my-mac.local:8090`) and `FOLIO_TEAM_ID` to your team id (Xcode, Settings, Accounts, your team).

## One-time phone setup

1. Connect the phone to the Mac with a cable and tap Trust.
2. Settings, Privacy & Security, Developer Mode: switch on and restart the phone.
3. After the first install, Settings, General, VPN & Device Management: trust your developer certificate.

## Run

1. Start the Dev stack on the Mac (`../folio-pro-ui`: `bash scripts/deploy-local-k8s.sh`, or `docker compose up -d`).
   The address `http://<mac>.local:8090/healthz` must answer `ok` from the phone's Safari.
2. `xcodegen`, then open `FolioPro.xcodeproj`.
3. Choose your iPhone at the top and press Run. Allow the local network prompt on the first launch.
4. In the app: More, Environment, Test connection.

A free Apple ID signs the app for 7 days. After that, press Run again from Xcode to reinstall; your settings stay.

## Without the Mac

The app keeps working while the Mac, its server and its database are off, but only for reading:

1. While the Mac is on, open the app on the same Wi-Fi: More, **Offline use**, **Save everything now**. It also does this by itself
   once a day when you open it.
2. With the Mac off, the app shows what was saved, under a banner with the date. **Retry** connects again.
3. New prices, new AI analyses, every change and the first sign in need the Mac. So does renewing the sign in, but the saved data
   stays readable as long as you do not sign out.

With a free Apple ID the app itself stops opening after 7 days until you press Run again from Xcode, on or offline. With a paid
Apple Developer account that is a year.

## Simulator

The Simulator shares the Mac's network, but iOS refuses to resolve the Mac's `.local` name for the app (the log shows DNS
"PolicyDenied"). So the Simulator build always uses `localhost:8090`, whatever `FOLIO_DEV_HOST` says; only a phone uses
`FOLIO_DEV_HOST`.

## Troubleshooting

| Symptom | Cause and fix |
|---|---|
| "Server could not be reached" | The phone and Mac are on different Wi-Fi networks, the stack is not running, or the address is wrong. Open the address in the phone's Safari. |
| Local network prompt was refused | Settings, Folio Pro, Local Network: switch on. |
| "iOS 18.5 is not installed" from `xcodebuild` | Download the iOS platform in Xcode (step 3). Until then `bash scripts/check-ios-compile.sh` checks the code. |
| App stops opening after a week | The free signing expired: run it again from Xcode. |

## Environments

Dev is the Mac on the local network over http. Production needs a hosted https address, which does not exist yet; the app
refuses a Production address that is not https.
