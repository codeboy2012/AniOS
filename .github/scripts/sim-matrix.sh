#!/usr/bin/env bash
#
# Simulator geometry matrix for the Ani shell's safe-area architecture.
#
# Runs the full AniTests suite once per device class:
#   - Dynamic Island phone   (e.g. iPhone 17 Pro / 16 Pro)  top inset = 59pt
#   - Notch phone            (e.g. iPhone 15 / 14)          top inset = 47-54pt
#   - Non-notch phone        (e.g. iPhone SE)               top inset = 20pt
#   - iPad                   (top inset = 24pt, split-view geometry)
#
# Logs per device:  test-<slug>.log   (test.log = copy of the last run)
# Failure policy:   every device is run; TEST_RC is the first nonzero exit
#                   code (0 if all green). The workflow's "Enforce test result"
#                   step fails the job on TEST_RC != 0.
#
set -o pipefail

echo "=== available iPhone/iPad simulators ==="
xcrun simctl list devices available | grep -E "iPhone|iPad" || true
echo "======================================="

pick() {
  # pick <regex> <exclusion-regex> : first available simulator device whose
  # name matches <regex> and does not match <exclusion-regex>
  local pat="$1" excl="$2" line
  line="$(xcrun simctl list devices available | grep -E "$pat" | grep -vE "$excl" | head -n 1)"
  [ -n "$line" ] && printf '%s' "$(printf '%s' "$line" | sed -E 's/^ +//; s/ \(.*//')"
}

export TEST_RC=0

run_suite() {
  local label="$1" dev="$2" logfile rc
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
}

# Every "iPhone ... Pro" from iPhone 14 Pro onward has a Dynamic Island.
DI="$(pick 'iPhone 1[4-9].*Pro' 'ZZZNOMATCH')"
echo "Dynamic Island candidate: ${DI}"

# Notch phone: standard (non-Pro, non-SE, non-Plus, non-mini) iPhone.
NOTCH="$(pick 'iPhone [0-9]' 'Pro|Plus|SE|mini|e \(')"
echo "Notch candidate: ${NOTCH}"

# Non-notch phone: iPhone SE (skipped when unavailable).
SE="$(pick 'iPhone SE' 'ZZZNOMATCH')"
echo "Non-notch candidate: ${SE}"

# iPad.
PAD="$(pick 'iPad' 'ZZZNOMATCH')"
echo "iPad candidate: ${PAD}"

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
exit 0
