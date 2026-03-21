module Adapters
  # Street-name autocomplete using the Catastro callejero endpoint.
  # Fetches the full street index for a municipality once and caches it for
  # CACHE_TTL (6 hours), then does fast prefix-matching locally.
  class CartociudadAdapter
    CALLEJERO_URL = "https://ovc.catastro.meh.es/OVCServWeb/OVCWcfCallejero/COVCCallejero.svc/json/ObtenerCallejero"
    CACHE_TTL     = 6.hours

    VIA_TYPE_LABELS = {
      "CL" => "Calle",        "AV" => "Avenida",  "PO" => "Paseo",
      "PZ" => "Plaza",        "CM" => "Camino",    "CR" => "Carretera",
      "RD" => "Ronda",        "TR" => "Travesía",  "UR" => "Urbanización",
      "GL" => "Glorieta",     "PS" => "Pasaje",    "LG" => "Lugar",
      "DS" => "Diseminado",   "BL" => "Bloque",    "ED" => "Edificio",
      "PB" => "Poblado",      "VI" => "Vial",      "BO" => "Barrio",
      "CP" => "Complejo",     "SU" => "Subida",    "BA" => "Bajada",
      "CJ" => "Callejón",     "PR" => "Prolongación"
    }.freeze

    # Returns up to `limit` streets whose name starts with `query` in the
    # given municipality.
    # Each result: { name: String, via_type_code: String, label: String }
    def suggest_streets(query:, provincia:, municipio:, limit: 8)
      return [] if query.to_s.strip.length < 2

      q_norm = normalize(query)
      street_index(provincia, municipio)
        .select { |s| s[:norm].start_with?(q_norm) }
        .first(limit)
        .map { |s| s.slice(:name, :via_type_code, :label) }
    rescue StandardError
      []
    end

    private

    # Returns an array of internal hashes including a :norm key for matching.
    def street_index(provincia, municipio)
      cache_key = "catastro_streets/#{provincia.upcase}/#{municipio.upcase}"
      Rails.cache.fetch(cache_key, expires_in: CACHE_TTL) do
        fetch_from_catastro(provincia, municipio)
      end
    end

    def fetch_from_catastro(provincia, municipio)
      conn = Faraday.new do |f|
        f.options.timeout      = 20
        f.options.open_timeout = 5
      end

      res = conn.get(CALLEJERO_URL, {
        Provincia: provincia.upcase, Municipio: municipio.upcase,
        TipoVia: "", NombreVia: "", NumFinca: "",
        Bloque: "", Escalera: "", Planta: "", Puerta: ""
      })
      return [] unless res.success?

      data   = JSON.parse(res.body)
      calles = data.dig("consulta_callejeroResult", "callejero", "calle")
      Array(calles).filter_map { |c| build_entry(c) }
    rescue StandardError
      []
    end

    def build_entry(calle)
      tv   = calle.dig("dir", "tv").to_s.strip
      name = calle.dig("dir", "nv").to_s.strip
      return nil if name.empty?

      label = "#{VIA_TYPE_LABELS.fetch(tv, tv)} #{name.split.map(&:capitalize).join(" ")}"

      {
        name:          name,
        via_type_code: tv,
        label:         label,
        norm:          normalize(name)
      }
    end

    def normalize(str)
      str.to_s
         .encode("UTF-8", invalid: :replace, undef: :replace, replace: "")
         .unicode_normalize(:nfd)
         .gsub(/\p{Mn}/, "")
         .upcase
         .gsub(/[^A-Z0-9\s]/, "")
         .strip
    end
  end
end
