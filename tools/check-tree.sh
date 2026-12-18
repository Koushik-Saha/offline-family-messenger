#!/usr/bin/env bash
# List the repo tree and verify key paths exist. Read-only: writes nothing.
# Required paths missing  -> error, exit 1.
# Future (roadmap) paths  -> warning only, exit stays 0.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

cd "${REPO_ROOT}"

echo "== Tree: ${REPO_ROOT} =="
# Prune VCS/build/generated noise; cap depth so output stays readable.
find . \
  \( -name .git -o -name build -o -name .gradle -o -name DerivedData \
     -o -name '*.xcodeproj' -o -name Pods -o -name node_modules \) -prune \
  -o -maxdepth 4 -print | sort

echo
echo "== Required paths =="
REQUIRED=(
  "CONCEPT.md"
  "PROTOCOL_AND_SECURITY.md"
  "ROADMAP.md"
  "docs/README.md"
  "docs/architecture.md"
  "docs/accessibility.md"
  "docs/threat-model.md"
  "docs/decisions/ADR-001-ble-only.md"
  "docs/decisions/ADR-002-libsignal.md"
  "docs/decisions/ADR-003-pairwise-fanout.md"
  "docs/decisions/ADR-004-no-server.md"
  "docs/decisions/ADR-005-kmp-shared-core.md"
  "docs/testing/spike-tests.md"
  "tools/README.md"
  "tools/generate-ios-project.sh"
  "tools/run-kmp-tests.sh"
  "tools/check-tree.sh"
  "ios/README.md"
  "ios/project.yml"
)

missing=0
for path in "${REQUIRED[@]}"; do
  if [[ -e "${path}" ]]; then
    echo "  ok       ${path}"
  else
    echo "  MISSING  ${path}" >&2
    missing=$((missing + 1))
  fi
done

echo
echo "== Future paths (roadmap; absence is a warning, not an error) =="
FUTURE=(
  "android"          # Phase 3 Kotlin/Compose shell (skeleton may exist)
  "shared"           # Phase 2 KMP core parent dir (may exist empty)
  "shared/kmp-core"  # Phase 2 KMP shared core (ADR-005)
)
for path in "${FUTURE[@]}"; do
  if [[ -e "${path}" ]]; then
    echo "  present  ${path}"
  else
    echo "  future   ${path} (not created yet)"
  fi
done

echo
if [[ "${missing}" -gt 0 ]]; then
  echo "FAIL: ${missing} required path(s) missing." >&2
  exit 1
fi
echo "OK: all required paths present."
