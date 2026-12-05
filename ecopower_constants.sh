# Shared Ecopower tariff constants, sourced by ecopower_dynamisch.sh and
# epex_forecast.sh. Update tax rates here so both outputs stay in sync.

# Individual taxes (EUR/kWh)
groenestroomcertificaten=0.0110
wkk=0.00392
distributie=0.0522864
bijdrage_energie=0
# Gewoon niet-zakelijk verbruik, vanaf 1 november 2026 (wet betreffende de energienorm, art. 2 en 6).
accijns=0.0422

# Sum taxes and add 6% VAT, then convert to cents/kWh
taxes_cents=$(
  echo "scale=10; (($groenestroomcertificaten + $wkk + $distributie + $bijdrage_energie + $accijns) * 1.06) * 100" | bc
)
