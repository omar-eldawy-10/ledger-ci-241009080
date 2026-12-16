#!/usr/bin/env bash

failures=0

check_structure() {
  echo "=== Phase 1: Checking Repository Structure ==="
  local dirs=("batches" "scripts" "tests/sample_batches")
  local dir
  for dir in "${dirs[@]}"; do
    if [[ ! -d "$dir" ]]; then
      echo "[FAIL] Missing required directory: $dir" >&2
      (( failures++ ))
    fi
  done

  if [[ ! -f "tests/expected_output.txt" ]]; then
    echo "[FAIL] Missing required file: tests/expected_output.txt" >&2
    (( failures++ ))
  fi
}

check_scripts() {
  echo "=== Phase 2: Checking Script Hygiene & Syntax ==="
  local script first_line
  for script in scripts/*.sh; do
    if [[ ! -f "$script" ]]; then
      echo "[FAIL] No shell scripts found in scripts/" >&2
      (( failures++ ))
      return
    fi

    first_line=$(head -n 1 "$script")
    if [[ "$first_line" != "#!/usr/bin/env bash" && "$first_line" != "#!/bin/bash" ]]; then
      echo "[FAIL] $script: Invalid or missing shebang ('$first_line')" >&2
      (( failures++ ))
    fi

    if [[ ! -x "$script" ]]; then
      echo "[FAIL] $script: Script is not executable (missing +x)" >&2
      (( failures++ ))
    fi

    if ! bash -n "$script"; then
      echo "[FAIL] $script: Syntax check failed" >&2
      (( failures++ ))
    fi
  done
}

check_secrets() {
  echo "=== Phase 3: Scanning for Leaked Secrets ==="
  local matches
  matches=$(grep -rnE --exclude="check_ledger.sh" "(CARD_NUMBER=|CVV=|SECRET_KEY=)" batches/ scripts/ 2>/dev/null)
  if [[ -n "$matches" ]]; then
    echo "[FAIL] Potential secret leak detected:" >&2
    echo "$matches" >&2
    (( failures++ ))
  fi
}

check_batches() {
  echo "=== Phase 4: Validating CSV Batch Schemas ==="
  local csv_file line_num tx_id category status amount extra
  for csv_file in batches/*.csv; do
    if [[ ! -s "$csv_file" ]]; then
      echo "[FAIL] $csv_file: File is missing or empty" >&2
      (( failures++ ))
      continue
    fi

    line_num=0
    while IFS=, read -r tx_id category status amount extra || [[ -n "$tx_id" ]]; do
      (( line_num++ ))
      amount="${amount%$'\r'}"
      extra="${extra%$'\r'}"

      if [[ -z "$tx_id" || -z "$category" || -z "$status" || -z "$amount" || -n "$extra" ]]; then
        echo "[FAIL] $csv_file (line $line_num): Expected exactly 4 non-empty columns" >&2
        (( failures++ ))
        continue
      fi

      if [[ ! "$status" =~ ^(APPROVED|DECLINED|FLAGGED)$ ]]; then
        echo "[FAIL] $csv_file (line $line_num): Invalid status '$status'" >&2
        (( failures++ ))
      fi

      if [[ ! "$amount" =~ ^[0-9]+$ ]]; then
        echo "[FAIL] $csv_file (line $line_num): Invalid amount '$amount' (must be positive integer)" >&2
        (( failures++ ))
      fi
    done < "$csv_file"
  done
}

check_functional_test() {
  echo "=== Phase 5: Running Functional Diff Test ==="
  if ! diff -u <(./scripts/generate_ledger.sh tests/sample_batches) tests/expected_output.txt; then
    echo "[FAIL] Functional test output did not match tests/expected_output.txt" >&2
    (( failures++ ))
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
