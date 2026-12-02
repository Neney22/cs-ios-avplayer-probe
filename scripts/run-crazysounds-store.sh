#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
mkdir -p artifacts
ARTIFACT_URL="${ARTIFACT_URL:?ARTIFACT_URL is required}"
BUNDLE_ID="${BUNDLE_ID:-NekleInc.Crazy-Sounds}"
DEVICE_CLASS="${DEVICE_CLASS:-iphone}"

xcodebuild -version | tee artifacts/xcode-version.txt
echo "artifact_url=$ARTIFACT_URL" > artifacts/inputs.txt
echo "bundle_id=$BUNDLE_ID" >> artifacts/inputs.txt
echo "device_class=$DEVICE_CLASS" >> artifacts/inputs.txt
echo "mode=store" >> artifacts/inputs.txt

echo "Downloading EAS simulator artifact…"
curl -L --fail --retry 3 -A 'cs-ios-sim-probe' -o artifacts/app.tar.gz "$ARTIFACT_URL"
mkdir -p artifacts/extracted
tar -tzf artifacts/app.tar.gz > artifacts/tar-list.txt
tar -xzf artifacts/app.tar.gz -C artifacts/extracted
APP="$(find artifacts/extracted -name '*.app' -type d | head -n 1)"
if [[ -z "$APP" ]]; then
  echo "No .app in artifact" >&2
  exit 1
fi
echo "APP=$APP" | tee artifacts/app-path.txt
/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$APP/Info.plist" 2>/dev/null | tee artifacts/bundle-from-app.txt || true

UDID="$(python3 scripts/pick-sim-store.py)"
echo "Using simulator $UDID"
cat artifacts/simulator.txt

xcrun simctl boot "$UDID" || true
xcrun simctl bootstatus "$UDID" -b
xcrun simctl uninstall "$UDID" "$BUNDLE_ID" 2>/dev/null || true
xcrun simctl install "$UDID" "$APP"
xcrun simctl privacy "$UDID" grant all "$BUNDLE_ID" 2>/dev/null || true

# Record the real screen; audio is stripped later so the preview has no music.
xcrun simctl io "$UDID" recordVideo --codec=h264 --force artifacts/raw-preview.mov &
RECPID=$!
sleep 1
xcrun simctl terminate "$UDID" "$BUNDLE_ID" 2>/dev/null || true
xcrun simctl launch --console-pty --terminate-running-process "$UDID" "$BUNDLE_ID" > artifacts/launch.txt 2>&1 &

# Tour timings can drift; take stills often and also keep the raw video for accurate cuts on pepa.
sleep 10
xcrun simctl io "$UDID" screenshot artifacts/shot-10s.png || true
sleep 5
xcrun simctl io "$UDID" screenshot artifacts/shot-15s.png || true
sleep 5
xcrun simctl io "$UDID" screenshot artifacts/shot-20s.png || true
sleep 5
xcrun simctl io "$UDID" screenshot artifacts/shot-25s.png || true
sleep 5
xcrun simctl io "$UDID" screenshot artifacts/shot-30s.png || true
sleep 5
xcrun simctl io "$UDID" screenshot artifacts/shot-35s.png || true
sleep 5
xcrun simctl io "$UDID" screenshot artifacts/shot-40s.png || true
sleep 2
kill -INT "$RECPID" 2>/dev/null || true
# simctl recordVideo exits on SIGINT and finalizes the file
wait "$RECPID" 2>/dev/null || true
sleep 2
xcrun simctl io "$UDID" screenshot artifacts/shot-end.png || true

# Transcode to the App Store preview size (886x1920, H.264, no audio) and stills.
python3 scripts/transcode-store-assets.py || echo "transcode skipped (pepa will finish stills from raw video)"
