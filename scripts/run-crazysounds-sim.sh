#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
mkdir -p artifacts

ARTIFACT_URL="${ARTIFACT_URL:?ARTIFACT_URL is required}"
BUNDLE_ID="${BUNDLE_ID:-NekleInc.Crazy-Sounds}"
YEET_ID="${YEET_ID:-5c3ed8a6-ef04-4dcf-9dc6-f01e44df4239}"
MODE="${MODE:-play}"
DEEP_LINK="crazysounds://debug/play?id=${YEET_ID}"

xcodebuild -version | tee artifacts/xcode-version.txt
echo "artifact_url=$ARTIFACT_URL" > artifacts/inputs.txt
echo "bundle_id=$BUNDLE_ID" >> artifacts/inputs.txt
echo "yeet_id=$YEET_ID" >> artifacts/inputs.txt
echo "mode=$MODE" >> artifacts/inputs.txt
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
  --predicate 'processImagePath CONTAINS "CrazySounds" OR eventMessage CONTAINS "cs-play" OR eventMessage CONTAINS "cs-upload" OR eventMessage CONTAINS "debug play" OR eventMessage CONTAINS "debug upload" OR eventMessage CONTAINS "upload ok" OR eventMessage CONTAINS "Couldn'"'"'t play this sound" OR eventMessage CONTAINS "Couldn'"'"'t publish" OR eventMessage CONTAINS "cs-play-stress" OR composedMessage CONTAINS "cs-play" OR composedMessage CONTAINS "cs-play-stress" OR composedMessage CONTAINS "cs-upload" OR eventMessage CONTAINS "debug play stress"' \
  > artifacts/sim-log.txt 2>&1 &
LOGPID=$!
cleanup() { kill "$LOGPID" 2>/dev/null || true; }
trap cleanup EXIT

# Launch the app normally. The simulator-autoplay EAS build bakes
# EXPO_PUBLIC_CS_AUTOPLAY_ID and skips the UMP form, so a pad plays
# without crazysounds:// (which shows an "Open in … ?" SpringBoard alert).
xcrun simctl terminate "$UDID" "$BUNDLE_ID" 2>/dev/null || true
sleep 1
xcrun simctl launch --console-pty --terminate-running-process "$UDID" "$BUNDLE_ID" > artifacts/launch.txt 2>&1 &
LAUNCHPID=$!
echo "launch_pid=$LAUNCHPID" > artifacts/openurl.txt
echo "mode=simctl-launch-autoplay" >> artifacts/openurl.txt

# Cold start + feed fetch, or a live API convert+upload, needs more than a couple of seconds.
if [[ "$MODE" == "upload" ]]; then
  WAIT_FOR=75
  PATTERN='ok id='
elif [[ "$MODE" == "stress" ]]; then
  WAIT_FOR=150
  PATTERN='cs-play-stress.*done|\[cs-play-stress\] done'
else
  WAIT_FOR=35
  PATTERN='readyToPlay\+playing|\[cs-play\]'
fi
DEADLINE=$((SECONDS+WAIT_FOR))
while (( SECONDS < DEADLINE )); do
  if grep -E -q "$PATTERN" artifacts/sim-log.txt artifacts/launch.txt 2>/dev/null; then
    sleep 2
    break
  fi
  sleep 1
done
xcrun simctl io "$UDID" screenshot artifacts/simulator.png || true
sleep 1
xcrun simctl io "$UDID" screenshot artifacts/simulator-after-wait.png || true

cleanup
trap - EXIT

{
  echo "===== inputs ====="
  cat artifacts/inputs.txt
  echo "===== simulator ====="
  cat artifacts/simulator.txt
  echo "===== openurl ====="
  cat artifacts/openurl.txt 2>/dev/null || true
  echo "===== launch ====="
  cat artifacts/launch.txt 2>/dev/null || true
  echo "===== sim-log ====="
  cat artifacts/sim-log.txt
} | tee artifacts/summary.txt

MODE="$MODE" python3 scripts/judge-app.py
