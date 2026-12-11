#!/bin/zsh
set -e

REPO_DIR="/Users/kemalpasaoglu/Documents/MacRay"
PBXPROJ="$REPO_DIR/MacRay.xcodeproj/project.pbxproj"
CHANGELOG_PATH="$REPO_DIR/CHANGELOG.md"
DERIVED_RELEASE="/Users/kemalpasaoglu/Library/Developer/Xcode/DerivedData/MacRay-fpobpelduviajegihqfzttcyskyz/Build/Products/Release/MacRay.app"
APP_DST="/Applications/MacRay.app"

BUMP_TYPE="${1:-patch}"
NOTE="${2:-}"

cd "$REPO_DIR"

RAW_SHORT=$(grep -m1 "MARKETING_VERSION = " "$PBXPROJ" | sed -E 's/.*MARKETING_VERSION = ([^;]+);.*/\1/' | tr -d '[:space:]')
RAW_BUILD=$(grep -m1 "CURRENT_PROJECT_VERSION = " "$PBXPROJ" | sed -E 's/.*CURRENT_PROJECT_VERSION = ([^;]+);.*/\1/' | tr -d '[:space:]')

[[ "$RAW_SHORT" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] && CUR_SHORT="$RAW_SHORT" || CUR_SHORT="2.3.1"
[[ "$RAW_BUILD" =~ ^[0-9]+$ ]] && CUR_BUILD="$RAW_BUILD" || CUR_BUILD="26"

IFS='.' read -r MAJOR MINOR PATCH <<< "$CUR_SHORT"
MAJOR=$((MAJOR))
MINOR=$((MINOR))
PATCH=$((PATCH))
CUR_BUILD=$((CUR_BUILD))

case "$BUMP_TYPE" in
  --minor|minor)
    MINOR=$((MINOR + 1))
    PATCH=0
    ;;
  --major|major)
    MAJOR=$((MAJOR + 1))
    MINOR=0
    PATCH=0
    ;;
  *)
    PATCH=$((PATCH + 1))
    ;;
esac

NEW_SHORT="${MAJOR}.${MINOR}.${PATCH}"
NEW_BUILD=$((CUR_BUILD + 1))

python3 - "$PBXPROJ" "$NEW_SHORT" "$NEW_BUILD" <<'PY'
import re, sys
from pathlib import Path

pbx_path = Path(sys.argv[1])
new_short = sys.argv[2]
new_build = sys.argv[3]
text = pbx_path.read_text(encoding="utf-8")
text = re.sub(r"(MARKETING_VERSION = )[^;]+;", rf"\g<1>{new_short};", text)
text = re.sub(r"(CURRENT_PROJECT_VERSION = )[^;]+;", rf"\g<1>{new_build};", text)
pbx_path.write_text(text, encoding="utf-8")
PY

TODAY=$(date "+%Y-%m-%d")
if [ -z "$NOTE" ]; then
  CHANGES=$(git log -n 5 --pretty=format:"- %s (%h)")
  [ -z "$CHANGES" ] && CHANGES="- Обновление интерфейса и логики MacRay"
else
  CHANGES="- $NOTE"
fi

SECTION="## [${NEW_SHORT}] (${NEW_BUILD}) - ${TODAY}\n\n### Added & Changed\n\n${CHANGES}\n\n"

if [ ! -f "$CHANGELOG_PATH" ]; then
  printf "# Changelog\n\nAll notable changes to **MacRay** are documented in this file.\n\n%b" "$SECTION" > "$CHANGELOG_PATH"
else
  TMP_LOG=$(mktemp)
  awk -v sec="$SECTION" '
    NR==1 { print; next }
    NR==2 { print; next }
    NR==3 { print; print ""; printf "%s", sec; next }
    { print }
  ' "$CHANGELOG_PATH" > "$TMP_LOG"
  mv "$TMP_LOG" "$CHANGELOG_PATH"
fi

python3 - "$REPO_DIR/Sources/MacRayCore/Config/AppUpdateConfig.swift" "$NEW_SHORT" <<'PY_CFG'
import re, sys
from pathlib import Path

p = Path(sys.argv[1])
ver = sys.argv[2]
txt = p.read_text(encoding="utf-8")
txt = re.sub(r'\?\? "[^"]+"', f'?? "{ver}"', txt, count=1)
p.write_text(txt, encoding="utf-8")
PY_CFG

xcodebuild build -project MacRay.xcodeproj -scheme MacRay -configuration Release -destination "platform=macOS,arch=arm64"

if [ -d "$DERIVED_RELEASE" ]; then
  pkill -x MacRay || true
  rm -rf "$APP_DST"
  cp -R "$DERIVED_RELEASE" "$APP_DST"
  open -a "$APP_DST"
fi

echo "Updated MacRay to v${NEW_SHORT} (${NEW_BUILD}) and logged to CHANGELOG.md"
