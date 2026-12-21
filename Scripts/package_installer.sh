#!/usr/bin/env bash
set -euo pipefail

PROJECT_DIR="/Users/kemalpasaoglu/Documents/MacRay"
PBXPROJ="$PROJECT_DIR/MacRay.xcodeproj/project.pbxproj"

VERSION="$(grep -m1 "MARKETING_VERSION = " "$PBXPROJ" | sed -E 's/.*MARKETING_VERSION = ([^;]+);.*/\1/' | tr -d '[:space:]')"
BUILD="$(grep -m1 "CURRENT_PROJECT_VERSION = " "$PBXPROJ" | sed -E 's/.*CURRENT_PROJECT_VERSION = ([^;]+);.*/\1/' | tr -d '[:space:]')"

RELEASE_APP="${1:-}"
if [ -z "$RELEASE_APP" ]; then
    if [ -d "$PROJECT_DIR/.build/Build/Products/Release/MacRay.app" ]; then
        RELEASE_APP="$PROJECT_DIR/.build/Build/Products/Release/MacRay.app"
    else
        DERIVED_CANDIDATE="$(ls -td "$HOME"/Library/Developer/Xcode/DerivedData/MacRay-*/Build/Products/Release/MacRay.app 2>/dev/null | head -n 1 || true)"
        RELEASE_APP="$DERIVED_CANDIDATE"
    fi
fi

INSTALLER_DIR="$PROJECT_DIR/MacRay-Installer"
VERSIONED_DMG="$INSTALLER_DIR/MacRay-v${VERSION}.dmg"
GENERIC_DMG="$INSTALLER_DIR/MacRay.dmg"
DMG_STAGE="$(mktemp -d /tmp/macray-dmg-stage.XXXXXX)"

trap 'rm -rf "$DMG_STAGE"' EXIT

if [ -z "$RELEASE_APP" ] || [ ! -d "$RELEASE_APP" ]; then
    echo "ERROR: Release MacRay.app not found. Build Release first with xcodebuild."
    exit 1
fi

echo "Packaging MacRay v${VERSION} (${BUILD}) from: $RELEASE_APP"
echo "(Safety guard: /Applications/MacRay.app is NEVER touched by this script.)"

mkdir -p "$INSTALLER_DIR"
rm -rf "$INSTALLER_DIR/MacRay.app" "$VERSIONED_DMG" "$GENERIC_DMG" "$INSTALLER_DIR"/MacRay-v*.dmg "$INSTALLER_DIR/Установка_MacRay.txt"

cp -R "$RELEASE_APP" "$INSTALLER_DIR/MacRay.app"
xattr -cr "$INSTALLER_DIR/MacRay.app"

IDENTITIES="$(security find-identity -v -p codesigning 2>/dev/null || true)"
SIGN_IDENTITY="-"

APPLE_DEV_ID="$(printf '%s\n' "$IDENTITIES" | sed -n 's/.*"\(Apple Development: [^"]*\)".*/\1/p' | head -n 1)"
if [ -n "$APPLE_DEV_ID" ]; then
    SIGN_IDENTITY="$APPLE_DEV_ID"
    echo "Signing with persistent Apple Development certificate: $SIGN_IDENTITY"
    codesign --force --deep --sign "$SIGN_IDENTITY" \
        --entitlements "$PROJECT_DIR/Resources/MacRay.entitlements" \
        "$INSTALLER_DIR/MacRay.app"
elif printf '%s\n' "$IDENTITIES" | grep -Fq '"MacRay Local Sign"'; then
    SIGN_IDENTITY="MacRay Local Sign"
    echo "Signing with persistent local certificate: $SIGN_IDENTITY (stable Designated Requirement)"
    codesign --force --deep --sign "$SIGN_IDENTITY" \
        --requirements '=designated => identifier "com.kingkemal.macray" and certificate leaf[subject.CN] = "MacRay Local Sign"' \
        --entitlements "$PROJECT_DIR/Resources/MacRay.entitlements" \
        "$INSTALLER_DIR/MacRay.app"
else
    echo "WARNING: Neither 'Apple Development' nor 'MacRay Local Sign' found in Keychain; falling back to ad-hoc signature (-)."
    codesign --force --deep --sign "-" \
        --entitlements "$PROJECT_DIR/Resources/MacRay.entitlements" \
        "$INSTALLER_DIR/MacRay.app"
fi

codesign --verify --deep --strict "$INSTALLER_DIR/MacRay.app"
echo "=== Code Signature Details ==="
codesign -dv --verbose=2 "$INSTALLER_DIR/MacRay.app" 2>&1 || true

cp -R "$INSTALLER_DIR/MacRay.app" "$DMG_STAGE/MacRay.app"
ln -s /Applications "$DMG_STAGE/Applications"

hdiutil create \
    -volname "MacRay ${VERSION} Installer" \
    -srcfolder "$DMG_STAGE" \
    -ov \
    -format UDZO \
    "$VERSIONED_DMG"

xattr -cr "$VERSIONED_DMG"
cp "$VERSIONED_DMG" "$GENERIC_DMG"

cat <<EOF > "$INSTALLER_DIR/Установка_MacRay.txt"
MacRay v${VERSION} (${BUILD}) — Установка и первый запуск (Apple Silicon, arm64)
================================================================================

1. УСТАНОВКА
   - Откройте MacRay-v${VERSION}.dmg и перетащите MacRay.app в папку «Программы» (Applications).
   - Запустите MacRay из папки «Программы» — чёткий значок появится в строке меню macOS.

2. РАЗРЕШЕНИЯ
   - Выдайте разрешение «Универсальный доступ» (Системные настройки → Конфиденциальность и безопасность → Универсальный доступ → включите MacRay).
   - Микрофон и камера на macOS не запрашиваются.

3. ОСНОВНЫЕ ШОРТКАТЫ (Настройки → Шорткаты)
   - ⌥T — открыть/закрыть главное окно переводчика Liquid Glass.
   - ⌥⇧T — открыть всплывающую инлайн-панель у выделенного текста (с заменой по ⌘↩).
   - ⌥Space — исправить/отменить раскладку последнего слова или выделения.
   - ⌃⌥C — переключить регистр выделенного текста.
   - ⌃⌥D — добавить слово в словарь исключений.

4. САЙТ И ПОДДЕРЖКА (KMLD MUSIC LAB)
   - Сайт (RU / EN / TH): https://kingkemal.github.io/MacRay/
   - GitHub Releases: https://github.com/KingKemal/MacRay/releases
   - Поддержка: https://github.com/KingKemal/MacRay/issues
EOF

echo "=== Installer Summary (v${VERSION} build ${BUILD}) ==="
echo "Signing Identity: $SIGN_IDENTITY"
shasum -a 256 "$VERSIONED_DMG"
ls -lh "$INSTALLER_DIR"
lipo -info "$INSTALLER_DIR/MacRay.app/Contents/MacOS/MacRay"
defaults read "$INSTALLER_DIR/MacRay.app/Contents/Info" CFBundleShortVersionString
defaults read "$INSTALLER_DIR/MacRay.app/Contents/Info" CFBundleVersion
