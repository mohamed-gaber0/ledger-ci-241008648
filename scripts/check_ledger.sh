#!/usr/bin/env bash

# Global failure counter across all 5 CI quality gate phases
failures=0

# Phase 1 — Verify required directory and fixture layout
check_structure() {
  echo "=== Phase 1: Structure Check ==="
  local required_dirs=("batches" "scripts" "tests/sample_batches")
  local required_file="tests/expected_output.txt"
  local di
  local phase_ok=true

  for dir in "${required_dirs[@]}"; do
    if [[ ! -d "$dir" ]]; then
      echo "[FAIL] Missing required directory: $dir"
      (( ++failures ))
      phase_ok=false
    fi
  done

  if [[ ! -f "$required_file" ]]; then
    echo "[FAIL] Missing required file: $required_file"
    (( ++failures ))
    phase_ok=false
  fi

  if [[ "$phase_ok" == true ]]; then
    echo "[PASS] Repository directory and test fixture structure verified."
  fi
}

# Phase 2 — Verify shebang, executable permission, and Bash syntax for scripts
check_scripts() {
  echo "=== Phase 2: Script Hygiene & Syntax Check ==="
  local scripts_list
  local script
  local first_line

  shopt -s nullglob
  scripts_list=(scripts/*.sh)
  shopt -u nullglob

  if (( ${#scripts_list[@]} == 0 )); then
    echo "[FAIL] No shell scripts found under scripts/."
    (( ++failures ))
    return
  fi

  for script in "${scripts_list[@]}"; do
    first_line=$(head -n 1 "$script" | tr -d '\r')
    if [[ "$first_line" != "#!/usr/bin/env bash" && "$first_line" != "#!/bin/bash" ]]; then
      echo "[FAIL] $script: Invalid or missing bash shebang ('$first_line')."
      (( ++failures ))
    else
      echo "[PASS] $script: Valid bash shebang."
    fi

    if [[ ! -x "$script" ]]; then
      echo "[FAIL] $script: Script is not executable (+x)."
      (( ++failures ))
    else
      echo "[PASS] $script: Executable permission set."
    fi

    if ! bash -n "$script"; then
      echo "[FAIL] $script: Bash syntax check failed."
      (( ++failures ))
    else
      echo "[PASS] $script: Bash syntax check passed."
    fi
  done
}

# Phase 3 — Scan batches/ and scripts/ for leaked sensitive keys
check_secrets() {
  echo "=== Phase 3: Secret Scan ==="
  local matches

  matches=$(grep -rnE --exclude="check_ledger.sh" '(CARD_NUMBER|CVV|SECRET_KEY)=' batches/ scripts/ 2>/dev/null || true)
  if [[ -n "$matches" ]]; then
    echo "[FAIL] Prohibited credential pattern detected:"
    echo "$matches"
    (( ++failures ))
  else
    echo "[PASS] No leaked secrets found in batches/ or scripts/."
  fi
}

# Phase 4 — Validate non-empty CSV files and strict 4-column row schema
check_batches() {
  echo "=== Phase 4: CSV Schema Validation ==="
  local csv_list
  local csv_file
  local line_num
  local tx_id category status amount extra
  local file_ok

  shopt -s nullglob
  csv_list=(batches/*.csv)
  shopt -u nullglob

  if (( ${#csv_list[@]} == 0 )); then
    echo "[FAIL] No batch CSV files found in batches/."
    (( ++failures ))
    return
  fi

  for csv_file in "${csv_list[@]}"; do
    if [[ ! -s "$csv_file" ]]; then
      echo "[FAIL] $csv_file: File is empty."
      (( ++failures ))
      continue
    fi

    line_num=0
    file_ok=true
    while IFS=, read -r tx_id category status amount extra || [[ -n "${tx_id:-}" ]]; do
      (( ++line_num ))
      amount="${amount%$'\r'}"

      if [[ -z "${tx_id:-}" || -z "${category:-}" || -n "${extra:-}" ]]; then
        echo "[FAIL] $csv_file:$line_num: Expected exactly 4 non-empty columns."
        (( ++failures ))
        file_ok=false
        continue
      fi

      if [[ ! "${status:-}" =~ ^(APPROVED|DECLINED|FLAGGED)$ ]]; then
        echo "[FAIL] $csv_file:$line_num: Invalid STATUS '$status' (expected APPROVED, DECLINED, or FLAGGED)."
        (( ++failures ))
        file_ok=false
      fi

      if [[ ! "${amount:-}" =~ ^[0-9]+$ ]]; then
        echo "[FAIL] $csv_file:$line_num: Invalid AMOUNT '$amount' (expected positive integer)."
        (( ++failures ))
        file_ok=false
      fi
    done < "$csv_file"

    if [[ "$file_ok" == true ]]; then
      echo "[PASS] $csv_file: All $line_num rows passed schema validation."
    fi
  done
}

# Phase 5 — Run functional regression test against expected_output.txt
check_functional_test() {
  echo "=== Phase 5: Automated Functional Test ==="
  if diff -u <(./scripts/generate_ledger.sh tests/sample_batches) tests/expected_output.txt; then
    echo "[PASS] Functional test output matches tests/expected_output.txt."
  else
    echo "[FAIL] Functional test output does not match tests/expected_output.txt."
    (( ++failures ))
  fi
}

# Execute all 5 CI gate phases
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
