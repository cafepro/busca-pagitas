module Domain
  # Immutable value object representing a price estimation for a property.
  # Calculated from official statistical sources (MITMA + SERPAVI),
  # dynamically adjusted by the Spanish INE housing price index (IPV).
  # All values are *estimates*; sale band uses EstimatePropertyPrice::FALLBACK_MARGIN_PERCENT on mid.
  PriceEstimate = Data.define(
    :sale_mid,             # Central estimated sale price (€), IPV-adjusted when IPV data exists
    :sale_min,             # Lower bound (sale_mid − margin %)
    :sale_max,             # Upper bound (sale_mid + margin %)
    :sale_source_year,     # Year of MITMA base data
    :sale_source_quarter,  # Quarter of MITMA base data
    :rent_mid,             # Central estimated monthly rent (€/month); not IPV-adjusted
    :rent_min,
    :rent_max,
    :rent_source_year,     # Year of SERPAVI base data
    :surface_area,         # Surface used for the calculation (m²)
    :municipality_name,    # Municipality the estimate is based on
    :ipv_adjustment_pct,   # % change applied via INE IPV (nil if not available)
    :ipv_quarter           # Latest IPV quarter used for adjustment (e.g. "T3 2025")
  )
end
