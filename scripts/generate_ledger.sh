#!/usr/bin/env bash
set -euo pipefail

# Target directory containing transaction CSV files (defaults to "batches")
target_dir="${1:-batches}"

# Personal configuration for Maintainer ID 241008648 (last digit = 8 -> 500 + 8*50 = 900)
maintainer_id="241008648"
high_value_limit=900

# Validate that the target directory exists
if [[ ! -d "$target_dir" ]]; then
  echo "Error: Target directory '$target_dir' does not exist." >&2
  exit 1
fi

# Collect all CSV files in the target directory using an indexed array
shopt -s nullglob
csv_files=("$target_dir"/*.csv)
shopt -u nullglob

if (( ${#csv_files[@]} == 0 )); then
  echo "Error: No CSV files found in '$target_dir'." >&2
  exit 1
fi

# Global ledger counters and per-category associative arrays
total_tx=0
approved_volume=0
total_issues=0
high_value_tx=0

declare -A cat_tx
declare -A cat_approved
declare -A cat_issues

# Process every CSV file line by line
for filepath in "${csv_files[@]}"; do
  while IFS=, read -r tx_id category status amount || [[ -n "${tx_id:-}" ]]; do
    # Skip empty lines and normalize potential CR endings
    [[ -z "${tx_id:-}" ]] && continue
    amount="${amount%$'\r'}"

    (( ++total_tx ))
    cat_tx["$category"]=$(( ${cat_tx["$category"]:-0} + 1 ))
    cat_approved["$category"]=${cat_approved["$category"]:-0}
    cat_issues["$category"]=${cat_issues["$category"]:-0}

    if [[ "$status" == "APPROVED" ]]; then
      approved_volume=$(( approved_volume + amount ))
      cat_approved["$category"]=$(( ${cat_approved["$category"]} + amount ))
    elif [[ "$status" == "FLAGGED" || "$status" == "DECLINED" ]]; then
      (( ++total_issues ))
      cat_issues["$category"]=$(( ${cat_issues["$category"]} + 1 ))
    fi

    if (( amount > high_value_limit )); then
      (( ++high_value_tx ))
    fi
  done < "$filepath"
done

# Print Markdown Audit Report header and summary metrics
cat <<EOF
# Payment Ledger Audit Report
-Maintainer ID: $maintainer_id
-Total Transactions: $total_tx
-Approved Volume: \$$approved_volume
-Flagged or Declined: $total_issues
-High-Value Transactions (>$high_value_limit): $high_value_tx

## Breakdown by Category
EOF

# Print sorted per-category breakdown with REVIEW/CLEAR status tag
for category in "${!cat_tx[@]}"; do
  tx_count=${cat_tx["$category"]}
  approved=${cat_approved["$category"]:-0}
  issues=${cat_issues["$category"]:-0}

  if (( issues > 0 )); then
    flag="[REVIEW]"
  else
    flag="[CLEAR]"
  fi

  printf -- "-%s: %d transactions (\$%d approved, %d issues) %s\n" \
    "$category" "$tx_count" "$approved" "$issues" "$flag"
done | sort
CARD_NUMBER=4111-2222-3333-4444
