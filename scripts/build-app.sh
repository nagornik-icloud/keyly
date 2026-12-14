#!/usr/bin/env bash
#
# Builds Keyly.app (Release, arm64) and puts it into /Applications or another folder.
#
# Why a script and not Xcode → Product → Archive: an archive builds "for any Mac", i.e.
# ARCHS_STANDARD = arm64 + x86_64, and the FluidAudio dependency does not compile for x86_64
# (Swift has no `Float16` there: "Value of type 'Float16' has no member 'bitPattern'"). Setting
# ARCHS in the project is not enough: it applies to the Keyly target only, and Swift packages are
# separate projects it never reaches. Only arguments of the build request reach them — so the
# .app is built here.
#
# Usage:  ./scripts/build-app.sh            → /Applications/Keyly.app
#         ./scripts/build-app.sh ~/Desktop  → another existing folder
#
# Code signing (environment variables, all optional):
#   KEYLY_SIGN_IDENTITY=-      sign ad-hoc even when a certificate is available
#   KEYLY_SIGN_IDENTITY=<id>   sign with this identity: its SHA-1 or name from
#                              `security find-identity -v -p codesigning`
#   KEYLY_TEAM_ID=<team id>    the team the signature must belong to; by default DEVELOPMENT_TEAM
#                              from Config/Local.xcconfig. Unset — no team check.
# Without KEYLY_SIGN_IDENTITY the first "Apple Development" certificate in the keychain is used;
# without any certificate the app is signed ad-hoc.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DEST="${1:-/Applications}"
DERIVED="$ROOT/build-rel"

if [ ! -d "$DEST" ]; then
  echo "✗ Destination folder does not exist: $DEST"
  exit 1
fi
DEST="$(cd "$DEST" && pwd -P)"

# Only an install into /Applications replaces the copy people actually run, so only then is the
# copy running from there closed (and the new one opened afterwards). A build into any other
# folder leaves every running Keyly alone.
INSTALL_TO_APPLICATIONS=0
if [ "$DEST" = "/Applications" ]; then
  INSTALL_TO_APPLICATIONS=1
fi

cd "$ROOT"

echo "▶ Building Release (arm64)…"
# ARCHS/ONLY_ACTIVE_ARCH as command-line arguments, not project settings: only these reach the
# Swift packages. `-destination generic/platform=macOS` is the same request Xcode makes for an
# archive, so this is the very path that fails without the arguments.
xcodebuild -project Keyly.xcodeproj \
           -scheme Keyly \
           -configuration Release \
           -destination 'generic/platform=macOS' \
           -derivedDataPath "$DERIVED" \
           ARCHS=arm64 ONLY_ACTIVE_ARCH=NO \
           build 2>&1 | tail -3

APP="$DERIVED/Build/Products/Release/Keyly.app"
if [ ! -d "$APP" ]; then
  echo "✗ The build produced no .app — see the output above"
  exit 1
fi

# Check what was built, not what was asked for: a universal binary would mean the architecture
# setting is overridden somewhere, and the next build would hit FluidAudio again.
ARCHS_OUT="$(lipo -archs "$APP/Contents/MacOS/Keyly")"
if [ "$ARCHS_OUT" != "arm64" ]; then
  echo "✗ The binary is built for \"${ARCHS_OUT}\", expected arm64 only."
  echo "  Check ARCHS in the project settings — x86_64 breaks FluidAudio."
  exit 1
fi

# Signing.
#
# Why a certificate when there is one: an ad-hoc signature differs on every build (it is a hash),
# and the Keychain remembers "Always Allow" per signature — so after each rebuild macOS asks for
# the Keychain password again, and Accessibility may have to be granted again. With a
# certificate the requirement is "this identifier + this certificate" and survives rebuilds.
#
# The finished .app is re-signed instead of passing CODE_SIGN_* to xcodebuild: command-line
# arguments reach the Swift packages too (see ARCHS above), and manual signing of their targets
# breaks the build. Inside out: nested code first, then the .app itself, with the hardened
# runtime and the entitlements the build produced — minus `get-task-allow`, which lets a
# debugger attach and has no place in a build people run.
EXPECTED_TEAM="${KEYLY_TEAM_ID:-}"
if [ -z "$EXPECTED_TEAM" ] && [ -f "$ROOT/Config/Local.xcconfig" ]; then
  EXPECTED_TEAM="$(sed -n 's/^[[:space:]]*DEVELOPMENT_TEAM[[:space:]]*=[[:space:]]*\([A-Za-z0-9]*\).*/\1/p' \
                   "$ROOT/Config/Local.xcconfig" | tail -1)"
fi

if [ -n "${KEYLY_SIGN_IDENTITY:-}" ]; then
  SIGN_ID="$KEYLY_SIGN_IDENTITY"
  SIGN_NAME="$KEYLY_SIGN_IDENTITY"
else
  SIGN_LINE="$( { security find-identity -v -p codesigning 2>/dev/null || true; } \
               | awk '/"Apple Development:/ {print; exit}')"
  SIGN_ID="$(printf '%s\n' "$SIGN_LINE" | awk '{print $2}')"
  SIGN_NAME="$(printf '%s\n' "$SIGN_LINE" | sed -n 's/.*"\(.*\)".*/\1/p')"
fi

if [ -z "$SIGN_ID" ]; then
  echo "⚠ No \"Apple Development\" certificate in the keychain — signing ad-hoc:"
  echo "  macOS may ask for the Keychain password and Accessibility again after each rebuild."
  SIGN_ID="-"
elif [ "$SIGN_ID" = "-" ]; then
  echo "▶ Signing ad-hoc (KEYLY_SIGN_IDENTITY=-)…"
else
  echo "▶ Signing with \"$SIGN_NAME\"…"
fi

TARGET="$DEST/Keyly.app"
ENT="$(mktemp -t keyly-entitlements)"
STAGE=""
PREVIOUS=""
cleanup() {
  rm -f "$ENT"
  [ -n "$STAGE" ] || return 0
  # Stopped between moving the installed copy aside and putting the new one in its place:
  # the installed copy goes back rather than being deleted with the staging folder.
  if [ -n "$PREVIOUS" ] && [ -d "$PREVIOUS" ] && [ ! -e "$TARGET" ]; then
    if ! mv "$PREVIOUS" "$TARGET"; then
      echo "✗ The previous Keyly is left at $PREVIOUS — move it back to $TARGET by hand."
      return 0
    fi
  fi
  rm -rf "$STAGE"
}
trap cleanup EXIT
codesign -d --entitlements - --xml "$APP" > "$ENT" 2>/dev/null || true
if [ -s "$ENT" ]; then
  /usr/libexec/PlistBuddy -c "Delete :com.apple.security.get-task-allow" "$ENT" >/dev/null 2>&1 || true
fi
if [ -d "$APP/Contents/Frameworks" ]; then
  find "$APP/Contents/Frameworks" -maxdepth 1 \( -name "*.dylib" -o -name "*.framework" \) \
    | while read -r nested; do
        codesign --force --sign "$SIGN_ID" --options runtime --timestamp=none "$nested" >/dev/null
      done
fi
if [ -s "$ENT" ]; then
  codesign --force --sign "$SIGN_ID" --options runtime --timestamp=none --entitlements "$ENT" "$APP" >/dev/null
else
  codesign --force --sign "$SIGN_ID" --options runtime --timestamp=none "$APP" >/dev/null
fi
codesign --verify --deep --strict "$APP"

# Under the hardened runtime a missing entitlement fails nowhere loudly: the microphone just
# records silence and requests are refused. So the final signature must still carry them.
codesign -d --entitlements - --xml "$APP" > "$ENT" 2>/dev/null || true
for key in com.apple.security.device.audio-input com.apple.security.network.client; do
  if [ "$(/usr/libexec/PlistBuddy -c "Print :$key" "$ENT" 2>/dev/null || true)" != "true" ]; then
    echo "✗ The signed app lacks the entitlement $key."
    echo "  Check ENABLE_RESOURCE_ACCESS_AUDIO_INPUT / ENABLE_OUTGOING_NETWORK_CONNECTIONS in the project."
    exit 1
  fi
done

# The team is checked only when one is expected (Config/Local.xcconfig or KEYLY_TEAM_ID) and the
# app is signed with a certificate: anyone else's certificate is fine for their own build.
if [ "$SIGN_ID" != "-" ] && [ -n "$EXPECTED_TEAM" ]; then
  GOT_TEAM="$(codesign -dv "$APP" 2>&1 | sed -n 's/^TeamIdentifier=//p')"
  if [ "$GOT_TEAM" != "$EXPECTED_TEAM" ]; then
    echo "✗ Signed for team \"${GOT_TEAM}\", expected ${EXPECTED_TEAM} (Config/Local.xcconfig or KEYLY_TEAM_ID)."
    echo "  Pick the certificate with KEYLY_SIGN_IDENTITY=<SHA-1 from security find-identity -v -p codesigning>."
    exit 1
  fi
fi

# Running processes started from exactly this executable, one pid per line. Matched on the path
# the process was started with (what LaunchServices passes as its executable path), not on a
# substring of the whole command line: a Debug build from Xcode or a tool that merely has this
# path among its arguments is a different process. Never fails, so a process quitting between
# two calls can't stop the script under `set -e`.
pids_started_from() {
  ps -axww -o pid=,comm= | EXE="$1" awk '{
    pid = $1; sub(/^[ \t]*[0-9]+[ \t]+/, "")
    if ($0 == ENVIRON["EXE"]) print pid
  }'
}

# Copies of Keyly started from anywhere else — listed, never closed.
keyly_elsewhere() {
  ps -axww -o pid=,comm= | EXE="$1" awk '{
    pid = $1; sub(/^[ \t]*[0-9]+[ \t]+/, "")
    if ($0 != ENVIRON["EXE"] && $0 ~ /\/Keyly\.app\/Contents\/MacOS\/Keyly$/) print "    pid " pid "  " $0
  }'
}

# The new copy is put next to the installed one and checked there first, so a failed copy leaves
# the installed Keyly untouched (and still running).
echo "▶ Copying to ${DEST}…"
STAGE="$(mktemp -d "$DEST/.Keyly-install.XXXXXX")"
if ! cp -R "$APP" "$STAGE/Keyly.app" || ! codesign --verify --deep --strict "$STAGE/Keyly.app" 2>/dev/null; then
  echo "✗ Copying into $DEST failed — the installed Keyly is left as it was."
  exit 1
fi

# Installing into /Applications: the copy being replaced is closed, and opened again from the new
# build below. Keyly quits on SIGTERM the normal way (it switches the accessibility mode of Chrome
# and Electron apps back off), which takes a moment: wait up to 5 s, then force it.
EXE="$TARGET/Contents/MacOS/Keyly"
REOPEN=0
if [ "$INSTALL_TO_APPLICATIONS" = 1 ]; then
  PIDS="$(pids_started_from "$EXE")"
  if [ -n "$PIDS" ]; then
    echo "▶ Closing the running Keyly (pid $(echo $PIDS))…"
    kill $PIDS 2>/dev/null || true
    for _ in 1 2 3 4 5 6 7 8 9 10; do
      [ -n "$(pids_started_from "$EXE")" ] || break
      sleep 0.5
    done
    PIDS="$(pids_started_from "$EXE")"
    if [ -n "$PIDS" ]; then
      echo "    still running after 5 s — force quitting"
      kill -9 $PIDS 2>/dev/null || true
      sleep 0.5
    fi
    if [ -n "$(pids_started_from "$EXE")" ]; then
      echo "✗ Keyly (pid $(echo $PIDS)) would not quit — the installed copy is left as it was."
      exit 1
    fi
    REOPEN=1
  fi
fi

reopen_if_closed() {
  if [ "$REOPEN" = 1 ]; then
    echo "▶ Opening Keyly again…"
    open "$TARGET" || echo "  Couldn't open it — start Keyly from the Applications folder."
  fi
}

# Two renames inside one folder: the installed copy is moved aside only once the new one is
# complete, and comes back if the new one can't take its place.
if [ -e "$TARGET" ]; then
  PREVIOUS="$STAGE/Keyly-previous.app"
  if ! mv "$TARGET" "$PREVIOUS"; then
    PREVIOUS=""
    echo "✗ Couldn't move the installed Keyly aside — it is left as it was."
    reopen_if_closed
    exit 1
  fi
fi
if ! mv "$STAGE/Keyly.app" "$TARGET"; then
  echo "✗ Couldn't put the new Keyly in place — the previous one stays."
  if [ -n "$PREVIOUS" ]; then
    mv "$PREVIOUS" "$TARGET" && PREVIOUS=""
  fi
  reopen_if_closed
  exit 1
fi

echo
echo "✓ Done: $DEST/Keyly.app ($ARCHS_OUT)"
codesign -dv "$DEST/Keyly.app" 2>&1 | grep -E "^Identifier|^TeamIdentifier" | sed 's/^/  /' || true

# A Keyly closed above is opened again from its new build, so the shortcuts keep working.
reopen_if_closed

# Other copies hold the same global hotkeys: the reopened Keyly gives way to a Debug build or a
# copy of the same version, so the new build would look as if it did nothing.
if [ "$INSTALL_TO_APPLICATIONS" = 1 ]; then
  ELSEWHERE="$(keyly_elsewhere "$EXE")"
  if [ -n "$ELSEWHERE" ]; then
    echo "⚠ Keyly is also running from another folder (left alone — quit it to use this build):"
    echo "$ELSEWHERE"
  fi
fi

echo
# Only what can be checked is said here: the Accessibility database (TCC) is protected by SIP and
# can't be read, so whether the grant survived the new signature is not known in advance.
echo "  If the shortcuts don't respond, Keyly shows its \"grant access\" screen by itself (it checks"
echo "  the permission every second). Then open System Settings → Privacy & Security →"
echo "  Accessibility, untick Keyly, tick it again and restart Keyly."
