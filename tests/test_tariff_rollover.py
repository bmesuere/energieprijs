"""Run with python3 -m unittest discover -s tests."""
import json
import os
from pathlib import Path
import subprocess
import unittest


REPO = Path(__file__).resolve().parents[1]
TIMES = ["2026-12-31 23:45:00", "2027-01-01 00:00:00"]

# The two providers represent the same slots differently: Nord Pool uses UTC
# and EUR/MWh; EpexPredictor uses Brussels offsets and cents/kWh.
NORD_POOL = [
    {"multiAreaEntries": [{"deliveryStart": utc, "entryPerArea": {"BE": 100}}]}
    for utc in ["2026-12-31T22:45:00Z", "2026-12-31T23:00:00Z"]
]
FORECAST = {
    "knownUntil": "2027-01-01T00:00:00+01:00",
    "prices": [
        {"startsAt": slot.replace(" ", "T") + "+01:00", "total": 10}
        for slot in TIMES
    ],
}

MOCKS = """
date() {
    case "$*" in
        '-v +1d') return 1 ;;
        '+%Y-%m-%d') printf '%s\\n' 2026-12-31 ;;
        "-d tomorrow +%Y-%m-%d") printf '%s\\n' 2027-01-01 ;;
        *) return 2 ;;
    esac
}
curl() {
    case "$*" in
        *nordpoolgroup.com*date=2026-12-31*) printf '%s\\n' "$NORD_POOL_DECEMBER" ;;
        *nordpoolgroup.com*date=2027-01-01*) printf '%s\\n' "$NORD_POOL_JANUARY" ;;
        *epexpredictor.batzill.com*) printf '%s\\n' "$FORECAST" ;;
        *) return 2 ;;
    esac
}
export -f date curl
exec bash "$1"
"""


class TariffRolloverTest(unittest.TestCase):
    def test_both_feeds_use_brussels_delivery_date(self):
        december_taxes = float(subprocess.check_output(
            ["bash", "-c", 'source ./ecopower_constants.sh; printf "%s" "$taxes_cents"'],
            cwd=REPO, text=True,
        ))
        env = dict(os.environ, NORD_POOL_DECEMBER=json.dumps(NORD_POOL[0]),
                   NORD_POOL_JANUARY=json.dumps(NORD_POOL[1]),
                   FORECAST=json.dumps(FORECAST))
        for script in ("ecopower_dynamisch.sh", "epex_forecast.sh"):
            with self.subTest(script=script):
                output = subprocess.check_output(
                    ["bash", "-c", MOCKS, "test", str(REPO / script)],
                    env=env, text=True,
                )
                prices = json.loads(output)
                if script == "epex_forecast.sh":
                    self.assertEqual(prices.pop("known_until"), TIMES[1])
                self.assertEqual(set(prices), {"raw_data", "consumption_data", "injection_data"})
                expected = {
                    "raw_data": [10, 10],
                    "consumption_data": [(0.102 + 0.004) * 106 + december_taxes, 22.8487346],
                    "injection_data": [8.3, 8.4],
                }
                for series, values in expected.items():
                    self.assertEqual([row["time"] for row in prices[series]], TIMES)
                    for row, value in zip(prices[series], values):
                        self.assertAlmostEqual(row["price"], value, places=7)
