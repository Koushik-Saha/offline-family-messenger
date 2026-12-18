# FamilyCircle — Tools

Small helper scripts for the monorepo. All are safe to run from any
working directory (they resolve the repo root from their own location)
and none of them touch the network, sign anything, or spend money.

| Script | What it does | Needs |
|---|---|---|
| [`generate-ios-project.sh`](generate-ios-project.sh) | `cd ios`, check for XcodeGen, generate `FamilyCircle.xcodeproj` from `ios/project.yml`, print how to open it | macOS + Xcode; XcodeGen (`brew install xcodegen`) |
| [`run-kmp-tests.sh`](run-kmp-tests.sh) | `cd shared/kmp-core`, run the KMP core tests via Gradle wrapper (preferred) or system `gradle` | JDK; `shared/kmp-core` (roadmap Phase 2 — may not exist yet) |
| [`check-tree.sh`](check-tree.sh) | List the repo tree and verify key paths exist; future paths are reported as warnings, not failures. Read-only | Nothing (POSIX shell + `find`) |

## Usage

```sh
tools/generate-ios-project.sh          # generate, then: open ios/FamilyCircle.xcodeproj
tools/generate-ios-project.sh --open   # generate and open in Xcode (macOS)
tools/run-kmp-tests.sh                 # ./gradlew check in shared/kmp-core
tools/run-kmp-tests.sh test            # pass a Gradle task through
tools/check-tree.sh                    # tree + required/future path report
```

## Notes

- The iOS spike build/run guide (signing, free Apple ID 7-day expiry,
  capabilities, the 5 spike tests) is [`../ios/README.md`](../ios/README.md);
  these scripts only automate the mechanical steps.
- `shared/kmp-core` and the Android shell are roadmap Phase 2/3
  ([`../ROADMAP.md`](../ROADMAP.md)). Until they land,
  `run-kmp-tests.sh` exits with an explanatory error and
  `check-tree.sh` lists them as "future" — that is expected, not a
  broken checkout.
- Scripts use `set -euo pipefail` and fail loudly with a fix hint
  rather than half-succeeding.
