#!/bin/bash

APP_NAME="ZapTicket"
APP_DIR="/Users/nbjorken/Library/Developer/Xcode/DerivedData/ZapTicket-baqlyhcxylxlimblbggtxsrbzcad/Build/Products/Release"
DMG_PATH="../dist/${APP_NAME}.dmg"

cd "prepare"

rm -f "$DMG_PATH"

cp -r "$APP_DIR/$APP_NAME.app" .

create-dmg \
  --volname "${APP_NAME} Installer" \
  --background ../zapticketinstaller-cloud2.png \
  --window-size 500 380 \
  --icon-size 100 \
  --icon "${APP_NAME}.app" 180 195 \
  --app-drop-link 330 195 \
  "$DMG_PATH" \
  "$APP_NAME"

rm -rf "../prepare/${APP_NAME}.app"
