#!/usr/bin/env bash
# Builds build/ZapTicket.app. Usage: scripts/build-app.sh [--install]
#   --install  copies the app to /Applications and (re)launches it.
# Signing: ad-hoc unless you set $SIGN_IDENTITY (or scripts/signing.local) to a certificate you own. Never picks
# one from the keychain by itself (they may belong to someone else's team).
# A stable identity matters: macOS ties the Input Monitoring grant to the signature,
# so ad-hoc builds need the permission re-granted after every rebuild.
set -euo pipefail
cd "$(dirname "$0")/.."

swift build -c release
BIN="$(swift build -c release --show-bin-path)/ZapTicket"

APP="build/ZapTicket.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/ZapTicket"
cp Support/Info.plist "$APP/Contents/Info.plist"

# App icon (rendered once, reused until scripts/assets/draw.swift changes).
ICNS="build/AppIcon.icns"
if [[ ! -f "$ICNS" || scripts/assets/draw.swift -nt "$ICNS" ]]; then
  TMP="build/iconwork"; rm -rf "$TMP"; mkdir -p "$TMP/AppIcon.iconset"
  swift scripts/assets/draw.swift icon "$TMP/icon.png"
  for s in 16 32 128 256 512; do
    sips -z $s $s "$TMP/icon.png" --out "$TMP/AppIcon.iconset/icon_${s}x${s}.png" >/dev/null
    sips -z $((s*2)) $((s*2)) "$TMP/icon.png" --out "$TMP/AppIcon.iconset/icon_${s}x${s}@2x.png" >/dev/null
  done
  iconutil -c icns "$TMP/AppIcon.iconset" -o "$ICNS"
fi
cp "$ICNS" "$APP/Contents/Resources/AppIcon.icns"

# Your explicit signing choice, kept out of git (see scripts/signing.local.example).
[[ -z "${SIGN_IDENTITY:-}" && -f scripts/signing.local ]] && source scripts/signing.local
IDENTITY="${SIGN_IDENTITY:-}"   # local builds only: shown, not asked
codesign --force --options runtime --sign "${IDENTITY:--}" "$APP" >/dev/null
if [[ -n "$IDENTITY" ]]; then echo "Built $APP (signed with \"$IDENTITY\")"; else echo "Built $APP (ad-hoc signed)"; fi

if [[ "${1:-}" == "--install" ]]; then
  pkill -x ZapTicket 2>/dev/null && sleep 1 || true
  rm -rf /Applications/ZapTicket.app
  cp -R "$APP" /Applications/
  open /Applications/ZapTicket.app
  echo "Installed to /Applications and launched"
fi
