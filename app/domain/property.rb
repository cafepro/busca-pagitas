module Domain
  # Immutable value object representing a cadastral property unit.
  # Built from Catastro non-protected data (no auth required).
  Property = Data.define(
    :rc,                   # Referencia catastral (20 chars)
    :address,              # Full formatted address
    :floor,                # Floor identifier (BJ, 01, 02…)
    :door,                 # Door identifier (DR, IZ, 01…)
    :staircase,            # Staircase identifier (loint["es"])
    :use,                  # Primary use (Residencial, Comercial…)
    :surface_area,         # Built surface in m²
    :construction_year,    # Year of construction
    :building_type,        # Participation coefficient (cpt)
    :postal_code,          # Postal code (lourb["dp"])
    :municipality,         # Municipality name
    :province,             # Province name
    :reference_value_url,  # Link to Catastro reference value page (specific RC)
    :catastro_url          # Link to the full property record on Catastro
  )
end
