# Prices are in cents/kWh; the spot input is in EUR/MWh. Each slot
# passes its own Europe/Brussels timestamp, not the feed publication time.
def uses_2027_tariff($local_time): $local_time[0:10] >= "2027-01-01";

def consumption_price($spot; $local_time; $taxes_2026):
  if uses_2027_tariff($local_time) then
    # EUR/kWh: supplier (includes GSC and WKK) + Imewo import + excise.
    ($spot * 0.00102 + 0.01892 + 0.0554341 + 0.03920) * 106
  else
    ($spot * 0.00102 + 0.004) * 106 + $taxes_2026
  end;

def injection_price($spot; $local_time):
  # Residential injection is exempt from VAT.
  ($spot * 0.00098 - (if uses_2027_tariff($local_time) then 0.014 else 0.015 end)) * 100;
