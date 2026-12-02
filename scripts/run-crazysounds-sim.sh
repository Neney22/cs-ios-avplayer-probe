#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
mkdir -p artifacts

ARTIFACT_URL="${ARTIFACT_URL:?ARTIFACT_URL is required}"
BUNDLE_ID="${BUNDLE_ID:-NekleInc.Crazy-Sounds}"
YEET_ID="${YEET_ID:-5c3ed8a6-ef04-4dcf-9dc6-f01e44df4239}"
DEEP_LINK="crazysounds://debug/play?id=${YEET_ID}"

xcodebuild -version | tee artifacts/xcode-version.txt
echo "artifact_url=$ARTIFACT_URL" > artifacts/inputs.txt
echo "bundle_id=$BUNDLE_ID" >> artifacts/inputs.txt
echo "yeet_id=$YEET_ID" >> artifacts/inputs.txt
echo "deep_link=$DEEP_LINK" >> artifacts/inputs.txt

echo "Downloading EAS simulator artifact…"
curl -L --fail --retry 3 -A 'cs-ios-sim-probe' -o artifacts/app.tar.gz "$ARTIFACT_URL"
mkdir -p artifacts/extracted
# Do not pipe tar -t through head under `set -o pipefail` — head closes the
# pipe early and the step exits 1 before the .app is even extracted.
tar -tzf artifacts/app.tar.gz > artifacts/tar-list.txt
head -50 artifacts/tar-list.txt
tar -xzf artifacts/app.tar.gz -C artifacts/extracted
APP="$(find artifacts/extracted -name '*.app' -type d | head -n 1)"
if [[ -z "$APP" ]]; then
  echo "No .app in artifact" >&2
  find artifacts/extracted | head -80 >&2
  exit 1
fi
echo "APP=$APP" | tee artifacts/app-path.txt
# Confirm bundle id if Info.plist is present
/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$APP/Info.plist" 2>/dev/null | tee artifacts/bundle-from-app.txt || true

UDID="$(python3 scripts/pick-sim.py)"
echo "Using simulator $UDID"
cat artifacts/simulator.txt

xcrun simctl boot "$UDID" || true
xcrun simctl bootstatus "$UDID" -b
xcrun simctl uninstall "$UDID" "$BUNDLE_ID" 2>/dev/null || true
xcrun simctl install "$UDID" "$APP"
# Pre-grant tracking so ATT is less likely to sit on the debug route.
xcrun simctl privacy "$UDID" grant all "$BUNDLE_ID" 2>/dev/null || true

: > artifacts/sim-log.txt
xcrun simctl spawn "$UDID" log stream --style compact --level default \
  --predicate 'processImagePath CONTAINS "CrazySounds" OR eventMessage CONTAINS "cs-play" OR eventMessage CONTAINS "debug play" OR eventMessage CONTAINS "Couldn'"'"'t play this sound" OR composedMessage CONTAINS "cs-play"' \
  > artifacts/sim-log.txt 2>&1 &
LOGPID=$!
cleanup() { kill "$LOGPID" 2>/dev/null || true; }
trap cleanup EXIT

# Cold-start ONLY via the debug URL. Do not `simctl launch` without the URL
# afterwards — that opens Home and a later openurl shows "Open in Crazy Sounds?".
xcrun simctl terminate "$UDID" "$BUNDLE_ID" 2>/dev/null || true
sleep 1
set +e
xcrun simctl openurl "$UDID" "$DEEP_LINK" > artifacts/openurl.txt 2>&1
echo "openurl_exit=$?" >> artifacts/openurl.txt
set -e
# "Open in Crazy Sounds?" is a SpringBoard alert *inside* the simulated
# iPhone, not a macOS dialog, so clicking Simulator.app buttons does nothing.
# The blue Open button is the default; with Simulator frontmost, Return is
# forwarded into the guest and dismisses it. A later Return may also hit
# the Google UMP "Continue" button after the app comes up.
osascript -e 'tell application "Simulator" to activate' >> artifacts/openurl.txt 2>&1 || true
sleep 2
osascript >> artifacts/openurl.txt 2>&1 || true <<'APPLESCRIPT'
tell application "Simulator" to activate
tell application "System Events"
  tell process "Simulator"
    set frontmost to true
  end tell
  delay 1
  keystroke return
end tell
APPLESCRIPT
echo "sent_return_for_open=1" >> artifacts/openurl.txt
sleep 6
osascript >> artifacts/openurl.txt 2>&1 || true <<'APPLESCRIPT'
tell application "Simulator" to activate
tell application "System Events"
  tell process "Simulator" to set frontmost to true
  delay 1
  keystroke return
end tell
APPLESCRIPT
echo "sent_return_for_consent=1" >> artifacts/openurl.txt
sleep 2
xcrun simctl io "$UDID" screenshot artifacts/simulator-after-return.png || true

# Wait for the shared player log, or a play failure, up to 90s.
for i in $(seq 1 90); do
  if grep -q "readyToPlay+playing" artifacts/sim-log.txt 2>/dev/null; then
    echo "Saw readyToPlay+playing at ${i}s"
    sleep 2
    break
  fi
  if grep -q "Couldn't play this sound" artifacts/sim-log.txt 2>/dev/null; then
    echo "Saw play failure at ${i}s"
    sleep 2
    break
  fi
  if grep -qi "debug-route ok" artifacts/sim-log.txt 2>/dev/null; then
    echo "Saw debug-route ok at ${i}s"
    sleep 2
    break
  fi
  sleep 1
done

xcrun simctl io "$UDID" screenshot artifacts/simulator.png || true

sleep 2
cleanup
trap - EXIT

{
  echo "===== inputs ====="
  cat artifacts/inputs.txt
  echo "===== simulator ====="
  cat artifacts/simulator.txt
  echo "===== openurl ====="
  cat artifacts/openurl.txt 2>/dev/null || true
  echo "===== sim-log ====="
  cat artifacts/sim-log.txt
} | tee artifacts/summary.txt

python3 scripts/judge-app.py
