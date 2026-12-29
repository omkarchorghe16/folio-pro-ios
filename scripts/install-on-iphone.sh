#!/usr/bin/env bash
# Builds the app in this folder and installs it on your iPhone over Wi-Fi (or a cable). The app's data and sign in stay.
#   bash scripts/install-on-iphone.sh           build, sign and install
#   bash scripts/install-on-iphone.sh --check   build and sign only, and say whether the phone can be reached
# "Install on iPhone.command" in the project folder runs this with a double click. Needs the one-time setup in docs/setup-and-run.md.
set -uo pipefail
cd "$(dirname "$0")/.."
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
export PATH="$PATH:/opt/homebrew/bin:/usr/local/bin"
out=.build/phone
log=$out/install.log
bundle=io.github.omkarchorghe16.foliopro
mkdir -p "$out"

stop() { printf '\n%s\n' "$1" >&2; exit 1; }

command -v xcodegen >/dev/null || stop 'XcodeGen is missing. Install it with: brew install xcodegen'
grep -qE '^FOLIO_TEAM_ID *= *[A-Z0-9]+' Config/Local.xcconfig 2>/dev/null || stop 'Set FOLIO_TEAM_ID in Config/Local.xcconfig (docs/setup-and-run.md, step 6).'

# Prints "<udid><tab><name>" of the first real, paired iPhone that can be reached; FOLIO_IPHONE picks one by name or UDID.
find_phone() {
xcrun devicectl list devices --timeout 15 --json-output "$out/devices.json" >/dev/null 2>&1
FOLIO_IPHONE="${FOLIO_IPHONE:-}" python3 -I - "$out/devices.json" <<'PY'
import json, os, sys
wanted = os.environ["FOLIO_IPHONE"]
try:
    devices = json.load(open(sys.argv[1]))["result"]["devices"]
except (OSError, ValueError, KeyError):
    sys.exit()
for d in devices:
    hw, link, name = d.get("hardwareProperties", {}), d.get("connectionProperties", {}), d.get("deviceProperties", {}).get("name", "iPhone")
    if hw.get("reality") != "physical" or hw.get("deviceType") != "iPhone" or link.get("pairingState") != "paired":
        continue
    if wanted and wanted not in (name, hw.get("udid")):
        continue
    if link.get("tunnelState") == "unavailable":
        continue
    print(hw["udid"], name, sep="\t")
    break
PY
}

echo 'Looking for your iPhone…'
phone=$(find_phone)
if [[ -z "$phone" && "${1:-}" != --check ]]; then
  echo 'Unlock your iPhone and keep it on the same Wi-Fi as this Mac (or connect the cable). Waiting up to a minute…'
  until [[ -n "$phone" || $SECONDS -ge 75 ]]; do
    sleep 3
    phone=$(find_phone)
  done
fi
udid=${phone%%$'\t'*}
name=${phone#*$'\t'}
if [[ -n "$udid" ]]; then
  echo "Found $name."
elif [[ "${1:-}" == --check ]]; then
  echo 'No iPhone can be reached right now.'
else
  stop 'No iPhone was found. Unlock it, check the Wi-Fi, and run this again.'
fi

echo 'Building and signing (the first time takes a few minutes)…'
xcodegen --quiet || stop 'The Xcode project could not be generated.'
if ! xcodebuild build -project FolioPro.xcodeproj -scheme FolioPro -destination 'generic/platform=iOS' \
  -derivedDataPath "$out/data" -allowProvisioningUpdates >"$log" 2>&1; then
  grep -E 'error:' "$log" | sort -u | head -5 >&2
  stop "The build failed. If macOS asked for your password, choose Always Allow and run this again. Full log: $PWD/$log"
fi
app=$out/data/Build/Products/Debug-iphoneos/FolioPro.app
codesign --verify --deep "$app" 2>/dev/null || stop 'The app is not signed correctly.'
until=$(security cms -D -i "$app/embedded.mobileprovision" 2>/dev/null | plutil -extract ExpirationDate raw - 2>/dev/null)
echo "Signed. This copy opens until ${until:-about 7 days from now}."

[[ "${1:-}" == --check ]] && { echo 'Check only: nothing was installed.'; exit 0; }

echo "Installing on ${name}…"
xcrun devicectl device install app --device "$udid" --timeout 120 "$app" >>"$log" 2>&1 \
  || stop "The install failed. Unlock the iPhone, keep it on the same Wi-Fi, and run this again. Full log: $PWD/$log"
xcrun devicectl device info apps --device "$udid" --timeout 30 2>/dev/null | grep -q "$bundle" \
  && echo "Done: Folio Pro is on $name." || echo 'Installed, but the phone did not confirm it. Look for Folio Pro on the Home Screen.'
