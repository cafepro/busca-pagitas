module UseCases
  # Searches for cadastral properties by address.
  # Normalizes the street name before delegating to the Catastro port.
  #
  # Returns an array of Domain::Property objects.
  # Raises UseCases::CatastroError if the external service fails or returns no results.
  class SearchProperties
    # Street type prefixes users accidentally include in the street name field.
    # e.g. "Calle Quevedo" → "Quevedo", "Av. Gran Vía" → "Gran Vía"
    VIA_PREFIXES = /\A\s*(calle|cl\.?|avenida|av\.?|avda\.?|paseo|po\.?|plaza|pz\.?|
      camino|cm\.?|carretera|cr\.?|ronda|rd\.?|travesia|travesía|tr\.?|
      urbanizacion|urbanización|ur\.?|barrio|bo\.?|paraje|pj\.?)\s+/ix

    def initialize(catastro_port:)
      @catastro_port = catastro_port
    end

    def call(provincia:, municipio:, tipo_via:, calle:, numero:, **opts)
      normalized = normalize_street(calle)
      result = @catastro_port.search_by_address(
        provincia: provincia, municipio: municipio,
        tipo_via: tipo_via, calle: normalized, numero: numero,
        **opts
      )

      raise CatastroTimeoutError if result[:error] == :catastro_timeout
      raise CatastroError, result[:error] if result[:error]

      result[:properties]
    end

    private

    def normalize_street(name)
      name.to_s.strip.sub(VIA_PREFIXES, "").strip
    end
  end

  class CatastroError        < StandardError; end
  class CatastroTimeoutError < CatastroError; end
end
