#!/usr/bin/env bash
#
# mayhem/test.sh — RUN noctalia unit tests + known-answer oracle (already built by mayhem/build.sh).
# exit 0 = pass. EDIT per repo. PATCH-grade oracle: after an agent patches the source, the grader
# rebuilds (build.sh) then runs this. DELETE this file if the repo has no meaningful tests.
#
# IMPORTANT:
#  * Must assert BEHAVIOR/OUTPUT, not just exit status. The oracle has to check asserted values /
#    golden-output diffs / known-answer results — so a PATCH that "fixes" a bug by making the program
#    exit(0) (or any no-op) FAILS here. Running inputs and checking only "exit 0 / didn't crash" is
#    NOT a functional test (it's trivially reward-hackable) — use the project's real assertion suite.
#  * Do NOT build here — mayhem/build.sh already compiled the test suite (with the project's normal
#    flags). This script only RUNS the pre-built tests and reports counts. If the test runner is
#    missing, that's a build.sh bug — fail loudly rather than silently rebuilding.
#  * REQUIRED OUTPUT — a CTRF (https://ctrf.io) summary so Mayhem/the PATCH grader reads the counts:
#      - writes a CTRF JSON report to ${CTRF_REPORT:-$SRC/ctrf-report.json}, and
#      - prints a one-line `CTRF {...}` marker to stdout (same JSON, compact).
#    Only `results.summary` (with tests/passed/failed/pending/skipped/other) is required.
#    Use the emit_ctrf helper below; it computes tests = passed+failed+skipped and sets the exit
#    code (0 iff failed==0). Map your framework's output to passed/failed/skipped.
set -uo pipefail
[ -n "${SOURCE_DATE_EPOCH:-}" ] || unset SOURCE_DATE_EPOCH
: "${MAYHEM_JOBS:=$(nproc)}"   # build parallelism; env-overridable, falls back to nproc (use -j"$MAYHEM_JOBS")
cd "$SRC"

# emit_ctrf <tool> <passed> <failed> [skipped] [pending] [other]
# Writes a CTRF report (file + stdout `CTRF {...}` marker) and returns non-zero iff failed>0.
emit_ctrf() {
  local tool="$1" passed="$2" failed="$3" skipped="${4:-0}" pending="${5:-0}" other="${6:-0}"
  local tests=$(( passed + failed + skipped + pending + other ))
  cat > "${CTRF_REPORT:-$SRC/ctrf-report.json}" <<JSON
{
  "results": {
    "tool": { "name": "$tool" },
    "summary": {
      "tests": $tests,
      "passed": $passed,
      "failed": $failed,
      "pending": $pending,
      "skipped": $skipped,
      "other": $other
    }
  }
}
JSON
  printf 'CTRF {"results":{"tool":{"name":"%s"},"summary":{"tests":%d,"passed":%d,"failed":%d,"pending":%d,"skipped":%d,"other":%d}}}\n' \
    "$tool" "$tests" "$passed" "$failed" "$pending" "$skipped" "$other"
  [ "$failed" -eq 0 ]
}


OUT="$SRC/mayhem/out/tests"
TESTS="time_format freedesktop_key_file ical_parser ico_decoder webp_decoder string_utils fixed_palette_json plugin_manifest sway_workspace_backend"
for t in $TESTS; do [ -x "$OUT/${t}_test" ] || { echo "missing $OUT/${t}_test (build.sh bug)" >&2; exit 2; }; done
[ -x "$OUT/noctalia_oracle" ] || { echo "missing $OUT/noctalia_oracle (build.sh bug)" >&2; exit 2; }

# Tests write scratch files; keep them out of the tree and off the user's real dirs.
work="$(mktemp -d)"; trap 'rm -rf "$work"' EXIT
export HOME="$work" XDG_CONFIG_HOME="$work/config" XDG_CACHE_HOME="$work/cache" XDG_STATE_HOME="$work/state" \
       XDG_DATA_HOME="$work/data" XDG_RUNTIME_DIR="$work/run" TMPDIR="$work"
mkdir -p "$XDG_RUNTIME_DIR"
export NOCTALIA_APP_ASSETS_DIR="$SRC/assets"  # translations for i18n-backed time strings

passed=0; failed=0
# 1) upstream unit tests (TEST_CHECK -> exit 1 on a failed assertion)
for t in $TESTS; do
  if (cd "$work" && "$OUT/${t}_test") > "$work/$t.log" 2>&1; then
    passed=$((passed+1)); echo "PASS ${t}_test"
  else
    failed=$((failed+1)); echo "FAIL ${t}_test"; tail -5 "$work/$t.log"
  fi
done
# 2) known-answer oracle: every expected line must be produced exactly
"$OUT/noctalia_oracle" > "$work/oracle.out" 2>"$work/oracle.err" || true
while IFS= read -r line; do
  if grep -qxF -- "$line" "$work/oracle.out"; then
    passed=$((passed+1)); echo "PASS oracle: $line"
  else
    failed=$((failed+1)); echo "FAIL oracle: expected [$line]"
  fi
done < "$SRC/mayhem/oracle/expected.txt"
[ "$(wc -l < "$work/oracle.out")" -eq "$(wc -l < "$SRC/mayhem/oracle/expected.txt")" ] || {
  failed=$((failed+1)); echo "FAIL oracle: output line count differs"; diff "$SRC/mayhem/oracle/expected.txt" "$work/oracle.out"; }

emit_ctrf "noctalia-unit+oracle" "$passed" "$failed" 0
