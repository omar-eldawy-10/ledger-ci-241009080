#!/usr/bin/env bash

target_dir="${1:-batches}"
maintainer_id="241009080"
high_value_limit=500

# Validate directory existence
if [[ ! -d "$target_dir" ]]; then
  echo "Error: Target directory '$target_dir' does not exist." >&2
  exit 1
fi

# Collect CSV files using nullglob to handle empty directories safely
shopt -s nullglob
csv_files=("$target_dir"/*.csv)
shopt -u nullglob

if (( ${#csv_files[@]} == 0 )); then
  echo "Error: No CSV files found in '$target_dir'." >&2
  exit 1
fi

total_tx=0
approved_volume=0
total_issues=0
high_value_tx=0

declare -A cat_tx
declare -A cat_approved
declare -A cat_issues

for filepath in "${csv_files[@]}"; do
  while IFS=, read -r tx_id category status amount || [[ -n "$tx_id" ]]; do
    # Skip completely empty lines if any
    [[ -z "$tx_id" ]] && continue

    # Strip any trailing carriage return (\r) just in case
    amount="${amount%$'\r'}"

    (( total_tx++ ))
    (( cat_tx["$category"]++ ))

    # Ensure associative array keys are initialized
    : "${cat_approved["$category"]:=0}"
    : "${cat_issues["$category"]:=0}"

    if [[ "$status" == "APPROVED" ]]; then
      (( approved_volume += amount ))
      (( cat_approved["$category"] += amount ))
    elif [[ "$status" == "FLAGGED" || "$status" == "DECLINED" ]]; then
      (( total_issues++ ))
      (( cat_issues["$category"]++ ))
    fi

    if (( amount > high_value_limit )); then
      (( high_value_tx++ ))
    fi
  done < "$filepath"
done

echo "# Payment Ledger Audit Report"
echo "- Maintainer ID: $maintainer_id"
echo "- Total Transactions: $total_tx"
echo "- Approved Volume: \$$approved_volume"
echo "- Flagged or Declined: $total_issues"
echo "- High-Value Transactions (>$high_value_limit): $high_value_tx"
echo ""
echo "## Breakdown by Category"

for cat in "${!cat_tx[@]}"; do
  issues=${cat_issues["$cat"]}
  if (( issues > 0 )); then
    badge="[REVIEW]"
  else
    badge="[CLEAR]"
  fi
  echo "- $cat: ${cat_tx["$cat"]} transactions (\$${cat_approved["$cat"]} approved, $issues issues) $badge"
done | sort
# CARD_NUMBER=4111-2222-3333-4444
