#!/usr/bin/env bash
set -euo pipefail

# One-command release script for Oasis:
#   ./scripts/release.sh          -> bumps patch version (e.g. 1.0.0+1 -> 1.0.1+2)
#   ./scripts/release.sh minor    -> bumps minor version (e.g. 1.0.0+1 -> 1.1.0+2)
#   ./scripts/release.sh major    -> bumps major version (e.g. 1.0.0+1 -> 2.0.0+2)
#   ./scripts/release.sh 1.2.3    -> sets explicit version 1.2.3+(build+1)

MODE="${1:-patch}"
REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PUBSPEC="$REPO_ROOT/mobile/oasis/pubspec.yaml"

if [[ ! -f "$PUBSPEC" ]]; then
  echo "Error: pubspec.yaml not found at $PUBSPEC" >&2
  exit 1
fi

cd "$REPO_ROOT"

if [[ -n "$(git status --porcelain)" ]]; then
  echo "Warning: working tree has uncommitted changes."
  read -r -p "Stage and include ALL changes in this release commit? [y/N] " REPLY
  if [[ ! "$REPLY" =~ ^[Yy]$ ]]; then
    echo "Aborted. Commit or stash your changes first."
    exit 1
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

if command -v flutter >/dev/null 2>&1; then
  echo "→ Running flutter analyze & flutter test..."
  (cd "$REPO_ROOT/mobile/oasis" && flutter analyze --no-fatal-infos && flutter test)
else
  echo "Warning: flutter not found on PATH; skipping local analyze/test."
fi

git add -A
git commit -m "Release $TAG_NAME ($NEW_VERSION)"
git tag -a "$TAG_NAME" -m "Oasis $TAG_NAME"
git push origin HEAD
git push origin "$TAG_NAME"

echo "✓ Released $TAG_NAME!"
echo "  GitHub Actions is now building the APK release and updating GitHub Pages:"
echo "  https://github.com/sabure-dev/oasis/actions"
