module Domain
  # Immutable value object representing a public housing subsidy (convocatoria).
  # Sourced from BDNS (Base de Datos Nacional de Subvenciones).
  Subsidy = Data.define(:id, :title, :organism, :amount, :deadline, :url, :region)
end
