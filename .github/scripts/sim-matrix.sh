#!/usr/bin/env bash
#
# Simulator geometry matrix for the Ani shell's safe-area architecture.
#
# Runs the full AniTests suite once per device class:
#   - Dynamic Island phone   (e.g. iPhone 17 Pro / 16 Pro)  top inset = 59-62pt
#   - Notch phone            (e.g. iPhone 15 / 14)          top inset = 47-54pt
#   - Non-notch phone        (e.g. iPhone SE)               top inset = 20pt
#   - iPad                   (e.g. iPad Pro 13-inch (M5))   top inset = 24pt
#
# Device *names* are only a guess at the class: the installed runtime decides
# what hardware is actually available, and names can mislead (a current "non-Pro"
# iPhone has a Dynamic Island, not a notch). So every suite also reports the
# class it *measured* from the safe-area insets, and a mismatch is printed as a
# warning instead of being counted as coverage.
#
# Logs per device:  test-<slug>.log   (test.log = copy of the last run)
# Failure policy:   every device is run; the WORKFLOW-level failure signal is
#                   TEST_RC exported to $GITHUB_ENV (first nonzero suite exit
#                   code; 0 if all green). The "Enforce test result" step
#                   fails the job on TEST_RC != 0. A device class with no
#                   simulator on the runner is reported as not covered and does
#                   not fail the job.
#
set -o pipefail

echo "=== available iPhone/iPad simulators ==="
xcrun simctl list devices available | grep -E "iPhone|iPad" || true
echo "======================================="

# A self-hosted runner keeps its workspace, so last run's logs would otherwise be
# uploaded again and look like coverage this run did not produce.
rm -f test.log test-*.log
COVERAGE_FILE="matrix-coverage.txt"
rm -f "$COVERAGE_FILE"

# pick <regex> <exclusion-regex> : first available simulator device whose name
# matches <regex> and does not match <exclusion-regex>. simctl prints lines
# like "iPad Pro 13-inch (M5) (B385244C-....) (Shutdown)" — the device name
# itself may contain parenthesized suffixes, so only the parenthesized UUID
# (and everything after it) is stripped when deriving the destination name.
PICKED=""
pick() {
  local pat="$1" excl="$2" line
  # Clear the result for this attempt: an unmatched pattern must leave PICKED
  # empty so the caller skips that class, instead of silently re-using the
  # previous device (which made the "non-notch" slot re-run the notch device).
  PICKED=""
  line="$(xcrun simctl list devices available | grep -E "$pat" | grep -vE "$excl" | head -n 1)"
  [ -z "$line" ] && return 0
  PICKED="$(printf '%s' "$line" | sed -E 's/^ +//; s/[[:space:]]*\([0-9A-Fa-f]{8}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{12}\).*$//; s/ +$//')"
}

# expected_class <label> : the class the suite's measured-inset classifier must
# report for this slot to count as real coverage. "non-notch" and "ipad" share
# the small-inset token, so the reported window is what tells them apart.
expected_class() {
  case "$1" in
    dynamic-island) echo "dynamic-island-phone" ;;
    notch)          echo "notch-phone" ;;
    non-notch)      echo "small-inset-device" ;;
    ipad)           echo "small-inset-device" ;;
    *)              echo "unknown" ;;
  esac
}

# measured_coverage <logfile> : the class, top inset and window the run actually
# observed, read back from the suite's own geometry diagnostics.
measured_coverage() {
  local f="$1" cls inset win
  cls="$(grep -aho 'device=[a-z-]*' "$f" | sed 's/device=//' | sort -u | tr '\n' ',' | sed 's/,$//')"
  inset="$(grep -aho 'systemTopInset=[0-9.]*' "$f" | sed 's/systemTopInset=//' | sort -u | tr '\n' ',' | sed 's/,$//')"
  win="$(grep -aho 'window={{[0-9., ]*}, {[0-9., ]*}}' "$f" | sed 's/^window=//' | sort -u | head -n 1)"
  printf 'class=%s topInset=%s window=%s' "${cls:-unknown}" "${inset:-unknown}" "${win:-unknown}"
}

export TEST_RC=0

run_suite() {
  local label="$1" dev="$2" logfile rc measured expected
  logfile="test-${label}.log"
  echo ""
  echo "=== AniTests on [${label}] ${dev} ==="
  rc=0
  xcodebuild test \
    -workspace Ani.xcworkspace \
    -scheme Ani \
    -configuration Debug \
    -destination "platform=iOS Simulator,name=${dev}" \
    -derivedDataPath "build-test-${label}" \
    COMPILER_INDEX_STORE_ENABLE=NO \
    2>&1 | tee "$logfile" | tail -n 25 || rc=$?
  echo "TEST_RC[${label}]=${rc}"
  cp "$logfile" test.log
  if [ "$rc" -ne 0 ] && [ "$TEST_RC" -eq 0 ]; then
    TEST_RC="$rc"
  fi

  measured="$(measured_coverage "$logfile")"
  expected="$(expected_class "$label")"
  echo "MEASURED[${label}] ${measured}"
  printf '%s | %s | %s\n' "$label" "$dev" "$measured" >> "$COVERAGE_FILE"
  case "$measured" in
    *"class=${expected}"*) : ;;
    *) echo "::warning::[${label}] intended class ${expected} but measured [${measured}] — count this as a coverage gap, not as coverage" ;;
  esac
}

# Every "iPhone ... Pro" from iPhone 14 Pro onward has a Dynamic Island.
pick 'iPhone 1[4-9].*Pro' 'ZZZNOMATCH'; DI="$PICKED"
echo "Dynamic Island candidate: ${DI:-none}"

# Notch phone: the legacy standard/notch-era models and the "e" line are the
# candidates. iPhone 15 and later non-Pro models have a Dynamic Island, so a
# name match here is only an expectation — MEASURED below is the authority.
pick 'iPhone (1[2-4])|iPhone 1[5-9]e' 'Pro|Plus|mini'; NOTCH="$PICKED"
echo "Notch candidate: ${NOTCH:-none}"

# Non-notch phone: iPhone SE (skipped when unavailable).
pick 'iPhone SE' 'ZZZNOMATCH'; SE="$PICKED"
echo "Non-notch candidate: ${SE:-none}"

# iPad: any iPad line. The UUID-strip above preserves name-internal suffixes
# such as "(M5)", so the destination name stays valid for xcodebuild.
pick 'iPad' 'ZZZNOMATCH'; PAD="$PICKED"
echo "iPad candidate: ${PAD:-none}"

RAN=0

if [ -n "$DI" ];    then run_suite "dynamic-island" "$DI";    RAN=$((RAN+1)); fi
if [ -n "$NOTCH" ]; then run_suite "notch" "$NOTCH";           RAN=$((RAN+1)); fi
if [ -n "$SE" ];    then run_suite "non-notch" "$SE";          RAN=$((RAN+1)); fi
if [ -n "$PAD" ];   then run_suite "ipad" "$PAD";              RAN=$((RAN+1)); fi

if [ "$RAN" -eq 0 ]; then
  echo "::error::no suitable simulators found"
  TEST_RC=1
fi

echo ""
echo "=== matrix summary ==="
echo "devices run: ${RAN}; first failing rc: ${TEST_RC}"
echo "--- measured coverage (label | device | measured class/inset/window) ---"
cat "$COVERAGE_FILE" 2>/dev/null || true
echo "--- classes with no simulator on this runner (NOT covered) ---"
[ -z "$DI" ]    && echo "dynamic-island: not covered (no Dynamic Island iPhone simulator available)"
[ -z "$NOTCH" ] && echo "notch: not covered (no notch-era iPhone simulator available)"
[ -z "$SE" ]    && echo "non-notch: not covered (no iPhone SE simulator available)"
[ -z "$PAD" ]   && echo "ipad: not covered (no iPad simulator available)"

# Export the matrix result to the workflow environment so the
# "Enforce test result" step can fail the job on any device failure.
{
  echo "TEST_RC=${TEST_RC}"
} >> "$GITHUB_ENV"

exit 0
