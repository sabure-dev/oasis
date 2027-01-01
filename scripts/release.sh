#!/usr/bin/env bash
set -euo pipefail

# One-command release script for Oasis:
#   ./scripts/release.sh          -> bumps patch version (e.g. 1.0.4+5 -> 1.0.5+6)
#   ./scripts/release.sh minor    -> bumps minor version
#   ./scripts/release.sh major    -> bumps major version
#   ./scripts/release.sh 1.2.3    -> sets explicit version 1.2.3+(build+1)
#
# Env flags:
#   FULL_APK=1     -> build universal APK (arm32 + arm64 + x86_64) instead of arm64 only
#   CLOUD_BUILD=1  -> skip local build & push tag only (run release-apk workflow manually)

export PATH="$HOME/development/flutter/bin:/opt/homebrew/bin:/usr/local/bin:$PATH"

MODE="${1:-patch}"
REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP_DIR="$REPO_ROOT/mobile/oasis"
PUBSPEC="$APP_DIR/pubspec.yaml"
APK_PATH="$APP_DIR/build/app/outputs/flutter-apk/app-release.apk"
API_URL="${BACKEND_URL:-https://oasis-api-x1bv.onrender.com/api/v1}"

if [[ ! -f "$PUBSPEC" ]]; then
  echo "Error: pubspec.yaml not found at $PUBSPEC" >&2
  exit 1
fi

cd "$REPO_ROOT"

if [[ -n "$(git status --porcelain)" ]]; then
  if [[ "${YES:-0}" != "1" ]]; then
    echo "Warning: working tree has uncommitted changes."
    read -r -p "Stage and include ALL changes in this release commit? [y/N] " REPLY
    if [[ ! "$REPLY" =~ ^[Yy]$ ]]; then
      echo "Aborted. Commit or stash your changes first."
      exit 1
    fi
  fi
fi

read -r NEW_VERSION TAG_NAME < <(python3 - "$PUBSPEC" "$MODE" <<'PY'
import re, sys

pubspec_path, mode = sys.argv[1], sys.argv[2]
text = open(pubspec_path, "r", encoding="utf-8").read()
m = re.search(r'^version:\s*(\d+)\.(\d+)\.(\d+)\+(\d+)\s*$', text, re.MULTILINE)
if not m:
    sys.exit("Could not parse version: X.Y.Z+N in pubspec.yaml")

major, minor, patch, build = map(int, m.groups())
new_build = build + 1

if mode == "patch":
    patch += 1
elif mode == "minor":
    minor += 1
    patch = 0
elif mode == "major":
    major += 1
    minor = 0
    patch = 0
elif re.fullmatch(r'\d+\.\d+\.\d+', mode):
    major, minor, patch = map(int, mode.split("."))
else:
    sys.exit(f"Invalid bump mode '{mode}'. Use: patch | minor | major | X.Y.Z")

ver_core = f"{major}.{minor}.{patch}"
new_ver = f"{ver_core}+{new_build}"
updated = re.sub(
    r'^version:\s*\d+\.\d+\.\d+\+\d+\s*$',
    f'version: {new_ver}',
    text,
    count=1,
    flags=re.MULTILINE,
)
open(pubspec_path, "w", encoding="utf-8").write(updated)
print(f"{new_ver} v{ver_core}")
PY
)

echo "→ Bumped version to $NEW_VERSION (tag: $TAG_NAME)"

CAN_LOCAL_UPLOAD=0
if [[ "${CLOUD_BUILD:-0}" != "1" ]] && command -v flutter >/dev/null 2>&1 && command -v gh >/dev/null 2>&1; then
  if gh auth status >/dev/null 2>&1; then
    CAN_LOCAL_UPLOAD=1
  else
    echo "Warning: gh CLI is not authenticated. Run 'gh auth login' to enable instant local APK uploads."
  fi
fi

if command -v flutter >/dev/null 2>&1; then
  echo "→ Running flutter analyze & flutter test..."
  (cd "$APP_DIR" && flutter analyze --no-fatal-infos && flutter test)
fi

if [[ "$CAN_LOCAL_UPLOAD" == "1" ]]; then
  echo "→ Building release APK locally..."
  BUILD_ARGS=(--release "--dart-define=BACKEND_URL=$API_URL")
  if [[ "${FULL_APK:-0}" != "1" ]]; then
    BUILD_ARGS+=(--target-platform android-arm64)
    echo "  (target: android-arm64 for speed & smaller APK; set FULL_APK=1 for universal)"
  fi
  (cd "$APP_DIR" && flutter build apk "${BUILD_ARGS[@]}")
  ls -lh "$APK_PATH"
fi

git add -A
git commit -m "Release $TAG_NAME ($NEW_VERSION)"
git tag -a "$TAG_NAME" -m "Oasis $TAG_NAME"
git push origin HEAD
git push origin "$TAG_NAME"

if [[ "$CAN_LOCAL_UPLOAD" == "1" ]]; then
  echo "→ Uploading $APK_PATH to GitHub Release $TAG_NAME..."
  if gh release view "$TAG_NAME" >/dev/null 2>&1; then
    gh release upload "$TAG_NAME" "$APK_PATH" --clobber
  else
    gh release create "$TAG_NAME" "$APK_PATH" --title "$TAG_NAME" --generate-notes
  fi
  echo "✓ Released $TAG_NAME instantly from macOS!"
  echo "  https://github.com/sabure-dev/oasis/releases/tag/$TAG_NAME"
else
  echo "✓ Pushed $TAG_NAME."
  if command -v gh >/dev/null 2>&1 && gh auth status >/dev/null 2>&1; then
    echo "→ Triggering cloud APK workflow..."
    gh workflow run release-apk.yml -f tag="$TAG_NAME"
  else
    echo "  Tip: run 'gh auth login' once so future releases build locally in ~25s and upload instantly."
    echo "  Cloud build: https://github.com/sabure-dev/oasis/actions/workflows/release-apk.yml"
  fi
fi
