#!/usr/bin/env bash
set -u

failures=0

check_structure() {
  local dir
  for dir in batches scripts tests/sample_batches; do
    if [[ ! -d "$dir" ]]; then
      echo "[FAIL] Missing required directory: $dir" >&2
      ((failures++))
    fi
  done

  if [[ ! -f "tests/expected_output.txt" ]]; then
    echo "[FAIL] Missing required file: tests/expected_output.txt" >&2
    ((failures++))
  fi
}

check_scripts() {
  local script first_line
  for script in scripts/*.sh; do
    [[ ! -f "$script" ]] && continue
    IFS= read -r first_line < "$script"
    if [[ "$first_line" != "#!/usr/bin/env bash" && "$first_line" != "#!/bin/bash" ]]; then
      echo "[FAIL] Invalid shebang in $script: $first_line" >&2
      ((failures++))
    fi
    if [[ ! -x "$script" ]]; then
      echo "[FAIL] Script is not executable: $script" >&2
      ((failures++))
    fi
    if ! bash -n "$script"; then
      echo "[FAIL] Syntax error in $script" >&2
      ((failures++))
    fi
  done
}

check_secrets() {
  if grep -rnE --exclude="check_ledger.sh" '(CARD_NUMBER|CVV|SECRET_KEY)=' batches/ scripts/; then
    echo "[FAIL] Potential secret pattern detected in batches/ or scripts/" >&2
    ((failures++))
  fi
}

check_batches() {
  local csv_file tx_id category status amount extra
  for csv_file in batches/*.csv; do
    [[ ! -f "$csv_file" ]] && continue
    if [[ ! -s "$csv_file" ]]; then
      echo "[FAIL] Empty CSV file: $csv_file" >&2
      failures=$((failures + 1))
      continue
    fi
    while IFS=, read -r tx_id category status amount extra; do
      if [[ -z "$tx_id" || -z "$category" || -n "$extra" ]]; then
        echo "[FAIL] Invalid column count in $csv_file: tx_id='$tx_id' category='$category' extra='$extra'" >&2
        failures=$((failures + 1))
        continue
      fi
      if [[ ! "$status" =~ ^(APPROVED|DECLINED|FLAGGED)$ ]]; then
        echo "[FAIL] Invalid status '$status' in $csv_file for $tx_id" >&2
        failures=$((failures + 1))
      fi
      if [[ ! "$amount" =~ ^[0-9]+$ ]]; then
        echo "[FAIL] Invalid amount '$amount' in $csv_file for $tx_id" >&2
        failures=$((failures + 1))
      fi
    done < "$csv_file"
  done
}

check_functional_test() {
  if ! diff -u <(./scripts/generate_ledger.sh tests/sample_batches) tests/expected_output.txt; then
    echo "[FAIL] Functional test failed against tests/expected_output.txt" >&2
    failures=$((failures + 1))
  fi
}

check_structure
check_scripts
check_secrets
check_batches
check_functional_test

if (( failures == 0 )); then
  echo "RESULT: ALL CHECKS PASSED!"
  exit 0
else
  echo "RESULT: $failures CHECK(S) FAILED!" >&2
  exit 1
fi
