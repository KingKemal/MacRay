#!/usr/bin/env bash
set -euo pipefail

PROJECT_DIR="/Users/kemalpasaoglu/Documents/MacRay"
RELEASE_APP="$PROJECT_DIR/.build/Build/Products/Release/MacRay.app"
INSTALLER_DIR="$PROJECT_DIR/MacRay-Installer"
DMG_STAGE="$(mktemp -d /tmp/macray-dmg-stage.XXXXXX)"

trap 'rm -rf "$DMG_STAGE"' EXIT

if [ ! -d "$RELEASE_APP" ]; then
    echo "ERROR: Release MacRay.app not found at $RELEASE_APP"
    exit 1
fi

mkdir -p "$INSTALLER_DIR"
rm -rf "$INSTALLER_DIR/MacRay.app" "$INSTALLER_DIR/MacRay.dmg" "$INSTALLER_DIR/Установка_MacRay.txt"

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
echo "=== Designated Requirement ==="
codesign -d -r - "$INSTALLER_DIR/MacRay.app" 2>&1 || true

cp -R "$INSTALLER_DIR/MacRay.app" "$DMG_STAGE/MacRay.app"
ln -s /Applications "$DMG_STAGE/Applications"

hdiutil create \
    -volname "MacRay 2.3.1 Installer" \
    -srcfolder "$DMG_STAGE" \
    -ov \
    -format UDZO \
    "$INSTALLER_DIR/MacRay.dmg"

xattr -cr "$INSTALLER_DIR/MacRay.dmg"

cat <<'EOF' > "$INSTALLER_DIR/Установка_MacRay.txt"
MacRay v2.3.1 — Установка и первый запуск (Apple Silicon, macOS 26/27+)
=======================================================================

1. УСТАНОВКА
   - Откройте MacRay.dmg и перетащите MacRay.app в папку «Программы» (Applications),
     либо перетащите MacRay.app из этой папки напрямую в /Applications.
   - Запустите MacRay из папки «Программы» — иконка появится в строке меню (Menu Bar).
   - В дальнейшем MacRay обновляется в 1 клик прямо из Настроек → Основные → «Обновить сейчас».

2. РАЗРЕШЕНИЯ
   - Обязательно для автопереключения раскладки: «Универсальный доступ»
     (Системные настройки → Конфиденциальность и безопасность → Универсальный доступ → включите MacRay).
   - Если ранее в списке была старая версия MacRay — удалите её кнопкой «−» и добавьте новый MacRay.app.
   - Микрофон, камера и сторонние разрешения не требуются (для голосового ввода используется системная диктовка macOS).

3. ОСНОВНЫЕ ГОРЯЧИЕ КЛАВИШИ
   - Умное автопереключение раскладки (RU ↔ EN): работает автоматически после пробела / Enter.
   - ⌥ + Space (Option + Пробел): исправить последнее слово или выделение (повторное нажатие отменяет).
   - ⌥ + T (Option + T): открыть переводчик в стиле Liquid Glass.
   - ⌘ + ⇧ + F: открепить/развернуть плавающее окно переводчика для длинных текстов.
   - ⌘ + ↩: вставить перевод сразу в активное окно.

4. ПЕРЕВОДЧИК, ОФЛАЙН-ОРФОГРАФИЯ, AI-ПРОВАЙДЕРЫ И ДИАГНОСТИКА
   - Встроенная 100% бесплатная офлайн-проверка орфографии macOS в поле ввода переводчика:
     подчёркивает ошибки, исправляет опечатки и показывает всплывающие варианты замены прямо над словом по левому клику (плюс «Запомнить» и «Пропустить»).
   - По умолчанию работает 100% бесплатный офлайн Apple Translation (`Apple Offline`).
   - В Настройках (⚙ в правом нижнем углу переводчика) → «Переводчик» можно опционально подключить:
     * Бесплатные OpenAI-совместимые провайдеры без банковской карты: Groq (`openai/gpt-oss-120b`), OpenRouter (`openrouter/free`), Local Ollama (`http://localhost:11434/v1`, `gemma3`) или Custom endpoint;
     * Google Gemini API (ключи `AIza…` и Vertex AI Express `AQ.…`; в зависимости от проекта Google Cloud может требоваться биллинг);
     * Для обоих блоков доступна кнопка «Проверить ключ» с точной HTTP-диагностикой (`401/402/403/404/429`).
     При отсутствии сети или ошибке API MacRay автоматически переключится на Apple Offline и покажет краткую причину.
   - История переводов выключена по умолчанию ради минимализма и включается тумблером в настройках.
   - В Настройках → «Основные» доступны проверка обновлений GitHub Releases, а также кнопки
     «Открыть лог ошибок» (~/Library/Logs/MacRay/macray.log) и «Скопировать отчёт об ошибке».
   - Сайт и поддержка (KMLD MUSIC LAB): https://kingkemal.github.io/MacRay/ и https://github.com/KingKemal/MacRay/issues.
EOF

echo "=== Installer Summary (v2.3.1) ==="
echo "Signing Identity: $SIGN_IDENTITY"
ls -lh "$INSTALLER_DIR"
du -sh "$INSTALLER_DIR/MacRay.app" "$INSTALLER_DIR/MacRay.dmg"
lipo -info "$INSTALLER_DIR/MacRay.app/Contents/MacOS/MacRay"
defaults read "$INSTALLER_DIR/MacRay.app/Contents/Info" CFBundleShortVersionString
defaults read "$INSTALLER_DIR/MacRay.app/Contents/Info" CFBundleVersion
