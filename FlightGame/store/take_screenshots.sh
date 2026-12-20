#!/usr/bin/env bash
# Builds the flight sim for the simulator and takes the App Store screenshots (iPhone and 13-inch iPad)
# into FlightGame/shots/iphone and FlightGame/shots/ipad. Run from FlightGame/. Menus are portrait.
set -e
xcodegen generate
xcodebuild -project FlightSim.xcodeproj -scheme FlightSim -configuration Debug \
  -sdk iphonesimulator -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath build CODE_SIGNING_ALLOWED=NO build | tail -5
APP=$(ls -d build/Build/Products/Debug-iphonesimulator/*.app | head -1)

shoot() {
  KIND=$1; PATTERN=$2
  read RUNTIME TYPE <<< "$(PATTERN="$PATTERN" xcrun simctl list runtimes -j | PATTERN="$PATTERN" python3 -c '
import json, os, re, sys
want = os.environ["PATTERN"]
rts = [r for r in json.load(sys.stdin)["runtimes"] if r["platform"] == "iOS" and r["isAvailable"]]
def num(t):
    return [int(x) for x in re.findall(r"\d+", t["name"])]
for rt in reversed(rts):
    found = [t for t in rt.get("supportedDeviceTypes", []) if want in t["name"]]
    if found:
        print(rt["identifier"], max(found, key=num)["identifier"]); break')"
  echo "=== $KIND: device $TYPE on $RUNTIME"
  UDID=$(xcrun simctl create "Flight shots $KIND" "$TYPE" "$RUNTIME")
  xcrun simctl boot "$UDID"
  xcrun simctl bootstatus "$UDID" -b
  xcrun simctl status_bar "$UDID" override --time 9:41 --batteryState charged --batteryLevel 100 --cellularBars 4 --wifiBars 3 || true
  xcrun simctl install "$UDID" "$APP"
  mkdir -p "shots/$KIND"
  n=1
  for SCREEN in menu school jobs hangar; do
    xcrun simctl launch --terminate-running-process "$UDID" com.accessibleflightsim.FlightSim -screenshot $SCREEN
    sleep 8
    xcrun simctl io "$UDID" screenshot "shots/$KIND/${n}_${SCREEN}.png"
    sips -g pixelWidth -g pixelHeight "shots/$KIND/${n}_${SCREEN}.png" | tail -2
    n=$((n+1))
  done
  xcrun simctl shutdown "$UDID" || true
}
shoot iphone "Pro Max"
shoot ipad "iPad Pro 13"
