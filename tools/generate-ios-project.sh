#!/usr/bin/env bash
# Generate the FamilyCircle iOS Xcode project from ios/project.yml (XcodeGen).
# Usage: tools/generate-ios-project.sh [--open]
# Safe: only writes the generated .xcodeproj (and Info.plists) inside ios/.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
IOS_DIR="${REPO_ROOT}/ios"

OPEN_AFTER=0
case "${1:-}" in
  "") ;;
  --open) OPEN_AFTER=1 ;;
  -h|--help)
    echo "Usage: $0 [--open]"
    echo "Generates ios/FamilyCircle.xcodeproj via XcodeGen; --open also opens it in Xcode (macOS)."
    exit 0
    ;;
  *)
    echo "error: unknown argument: $1 (expected --open or nothing)" >&2
    exit 2
    ;;
esac

if [[ ! -f "${IOS_DIR}/project.yml" ]]; then
  echo "error: ${IOS_DIR}/project.yml not found." >&2
  echo "       Run this from a full offline-family-messenger checkout; see ios/README.md." >&2
  exit 1
fi

if ! command -v xcodegen >/dev/null 2>&1; then
  echo "error: xcodegen not found on PATH." >&2
  echo "       Install it with:  brew install xcodegen" >&2
  echo "       (No Homebrew? https://brew.sh — or use the no-XcodeGen fallback in ios/README.md.)" >&2
  exit 1
fi

cd "${IOS_DIR}"
echo "Generating Xcode project in ${IOS_DIR} ..."
xcodegen generate

PROJECT="${IOS_DIR}/FamilyCircle.xcodeproj"
if [[ ! -d "${PROJECT}" ]]; then
  echo "error: xcodegen ran but ${PROJECT} was not created." >&2
  echo "       Check ios/project.yml and the xcodegen output above." >&2
  exit 1
fi

echo "Done: ${PROJECT}"
if [[ "${OPEN_AFTER}" -eq 1 ]]; then
  if command -v open >/dev/null 2>&1; then
    echo "Opening in Xcode ..."
    open "${PROJECT}"
  else
    echo "note: 'open' not available on this OS; open the project manually in Xcode." >&2
  fi
else
  echo "Next: open \"${PROJECT}\"   # then set signing per ios/README.md (both targets)"
fi
