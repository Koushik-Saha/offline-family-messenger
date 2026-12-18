#!/usr/bin/env bash
# Run the Kotlin Multiplatform shared-core tests (shared/kmp-core).
# Usage: tools/run-kmp-tests.sh [gradle-task...]   (default task: check)
# Prefers the Gradle wrapper (./gradlew); falls back to a system gradle.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
KMP_DIR="${REPO_ROOT}/shared/kmp-core"

if [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
  echo "Usage: $0 [gradle-task...]   (default: check)"
  echo "Runs Gradle in shared/kmp-core via ./gradlew if present, else system gradle."
  exit 0
fi

if [[ ! -d "${KMP_DIR}" ]]; then
  echo "error: ${KMP_DIR} does not exist yet." >&2
  echo "       The KMP shared core is roadmap Phase 2 (see ROADMAP.md, docs/decisions/ADR-005-kmp-shared-core.md)." >&2
  echo "       Until it lands there are no KMP tests to run; iOS spike tests live in ios/Tests/." >&2
  exit 1
fi

cd "${KMP_DIR}"

TASKS=("$@")
if [[ ${#TASKS[@]} -eq 0 ]]; then
  TASKS=(check)
fi

if [[ -x "./gradlew" ]]; then
  echo "Running: ./gradlew ${TASKS[*]}  (in ${KMP_DIR})"
  ./gradlew "${TASKS[@]}"
elif command -v gradle >/dev/null 2>&1; then
  echo "note: no ./gradlew wrapper found; using system gradle." >&2
  echo "Running: gradle ${TASKS[*]}  (in ${KMP_DIR})"
  gradle "${TASKS[@]}"
else
  echo "error: no Gradle wrapper (./gradlew) in ${KMP_DIR} and no 'gradle' on PATH." >&2
  echo "       Fix: generate the wrapper once with 'gradle wrapper' (needs a Gradle install)," >&2
  echo "       or install Gradle: https://gradle.org/install/  (a JDK is also required)." >&2
  exit 1
fi
