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

: > artifacts/sim-log.txt
xcrun simctl spawn "$UDID" log stream --style compact --level default \
  --predicate 'eventMessage CONTAINS "cs-play" OR eventMessage CONTAINS "CS-AUDIO" OR eventMessage CONTAINS "Couldn'"'"'t play this sound" OR subsystem CONTAINS "AVF"' \
  > artifacts/sim-log.txt 2>&1 &
LOGPID=$!
cleanup() { kill "$LOGPID" 2>/dev/null || true; }
trap cleanup EXIT

# Cold-start via the debug deep link so expo-router opens debug/play.
xcrun simctl openurl "$UDID" "$DEEP_LINK" > artifacts/openurl.txt 2>&1 || true
sleep 4
# If the process is not up yet, launch then open the URL again.
if ! xcrun simctl get_app_container "$UDID" "$BUNDLE_ID" data >/dev/null 2>&1; then
  echo "relaunch" >> artifacts/openurl.txt
fi
xcrun simctl launch --console-pty "$UDID" "$BUNDLE_ID" > artifacts/launch.txt 2>&1 &
LAUNCHPID=$!
sleep 8
xcrun simctl openurl "$UDID" "$DEEP_LINK" >> artifacts/openurl.txt 2>&1 || true

# Wait for the shared player log.
for i in $(seq 1 90); do
  if grep -q "readyToPlay+playing" artifacts/sim-log.txt artifacts/launch.txt 2>/dev/null; then
    echo "Saw readyToPlay+playing at ${i}s"
    sleep 2
    break
  fi
  if grep -q "Couldn't play this sound" artifacts/sim-log.txt artifacts/launch.txt 2>/dev/null; then
    echo "Saw play failure at ${i}s"
    sleep 2
    break
  fi
  sleep 1
done

# Best-effort real tap if the deep link did not already play.
if ! grep -q "readyToPlay+playing" artifacts/sim-log.txt artifacts/launch.txt 2>/dev/null; then
  bash scripts/try-axe.sh "$UDID" artifacts/axe.txt || true
  sleep 8
  xcrun simctl io "$UDID" screenshot artifacts/simulator-before-tap.png || true
fi

xcrun simctl io "$UDID" screenshot artifacts/simulator.png || true

kill "$LAUNCHPID" 2>/dev/null || true
sleep 2
cleanup
trap - EXIT

{
  echo "===== inputs ====="
  cat artifacts/inputs.txt
  echo "===== simulator ====="
  cat artifacts/simulator.txt
  echo "===== sim-log ====="
  cat artifacts/sim-log.txt
  echo "===== launch ====="
  cat artifacts/launch.txt 2>/dev/null || true
  echo "===== openurl ====="
  cat artifacts/openurl.txt 2>/dev/null || true
} | tee artifacts/summary.txt

python3 scripts/judge-app.py
