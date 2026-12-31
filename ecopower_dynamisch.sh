#!/usr/bin/env bash
set -euo pipefail

# --- Constants ---------------------------------------------------------------

# Pre-2027 taxes. The January tariff and rollover live in ecopower_tariff.jq.
script_dir=$(dirname "$0")
source "$script_dir/ecopower_constants.sh"

BRUSSELS_TZ="Europe/Brussels"


# --- Date strings for the nord pool API (Brussels local) --------------------------
# Nord Pool endpoint wants a date=YYYY-MM-DD in local market convention.
# We query "today" and "tomorrow" and convert delivery timestamps to Brussels wall-clock time.

if date -v +1d >/dev/null 2>&1; then
  # BSD/macOS
  today_local=$(TZ="$BRUSSELS_TZ" date +%Y-%m-%d)
  tomorrow_local=$(TZ="$BRUSSELS_TZ" date -v+1d +%Y-%m-%d)
else
  # GNU/Linux
  today_local=$(TZ="$BRUSSELS_TZ" date +%Y-%m-%d)
  tomorrow_local=$(TZ="$BRUSSELS_TZ" date -d 'tomorrow' +%Y-%m-%d)
fi

# --- Fetch + transform -------------------------------------------------------

export TZ="$BRUSSELS_TZ"

API_BASE="https://dataportal-api.nordpoolgroup.com/api/DayAheadPrices"
Q_PARAMS="market=DayAhead&deliveryArea=BE&currency=EUR"

# Fetch today & tomorrow (quietly fail with non-zero if HTTP error)
json_today=$(
  curl --fail --silent "${API_BASE}?date=${today_local}&${Q_PARAMS}"
)
json_tomorrow=$(
  curl --fail --silent "${API_BASE}?date=${tomorrow_local}&${Q_PARAMS}"
)

# Merge, normalize to Brussels time, and emit the three price series
printf '%s\n%s\n' "$json_today" "$json_tomorrow" \
| jq --slurp -L "$script_dir" --argjson taxes "$taxes_cents" '
  include "ecopower_tariff";

  # Helpers ------------------------------------------------------------
  def to_local_str(ts):
    (ts | fromdateiso8601 | localtime | strftime("%Y-%m-%d %H:%M:%S"));
  def eurmwh_to_ctkwh(p): (p / 10.0);

  # Slurp both docs, concatenate all quarter-hours
  map(select(. != null and . != ""))
  | map(.multiAreaEntries) | add
  # Keep only entries that have a BE price (defensive)
  | map(select(.entryPerArea and (.entryPerArea | has("BE"))))
  # Build the three views using your formulas
  | {
      raw_data: (map({
        time:  to_local_str(.deliveryStart),
        price: eurmwh_to_ctkwh(.entryPerArea.BE)
      })),

      consumption_data: (map({
        time:  to_local_str(.deliveryStart),
        # Here, .entryPerArea.BE is €/MWh
        price: consumption_price(.entryPerArea.BE; to_local_str(.deliveryStart); $taxes)
      })),

      injection_data: (map({
        time:  to_local_str(.deliveryStart),
        price: injection_price(.entryPerArea.BE; to_local_str(.deliveryStart))
      }))
    }
'
