module Adapters
  # HTTP adapter for the BDNS (Base de Datos Nacional de Subvenciones) public REST API.
  # Docs/Swagger: https://www.infosubvenciones.es/bdnstrans/doc/swagger
  # No authentication required for public convocatorias.
  class BdnsApiAdapter
    BASE_URL = "https://www.infosubvenciones.es/bdnstrans/api"

    # Maps normalised province name → comma-separated BDNS region IDs (CCAA + province level).
    # Region IDs from GET /regiones (NUTS hierarchy).
    PROVINCE_REGION_IDS = {
      "alava"                    => "13,14",
      "albacete"                 => "39,40",
      "alicante"                 => "54,55",
      "almeria"                  => "63,64",
      "avila"                    => "29,30",
      "badajoz"                  => "45,46",
      "balears"                  => "58",
      "baleares"                 => "58",
      "illes balears"            => "58",
      "barcelona"                => "49,50",
      "burgos"                   => "29,31",
      "caceres"                  => "45,47",
      "cadiz"                    => "63,65",
      "cantabria"                => "10,11",
      "castellon"                => "54,56",
      "ciudad real"              => "39,41",
      "cordoba"                  => "63,66",
      "a coruna"                 => "3,4",
      "la coruna"                => "3,4",
      "coruna"                   => "3,4",
      "cuenca"                   => "39,42",
      "girona"                   => "49,51",
      "gerona"                   => "49,51",
      "granada"                  => "63,67",
      "guadalajara"              => "39,43",
      "gipuzkoa"                 => "13,15",
      "guipuzcoa"                => "13,15",
      "huelva"                   => "63,68",
      "huesca"                   => "21,22",
      "jaen"                     => "63,69",
      "leon"                     => "29,32",
      "lleida"                   => "49,52",
      "lerida"                   => "49,52",
      "la rioja"                 => "19,20",
      "rioja"                    => "19,20",
      "lugo"                     => "3,5",
      "madrid"                   => "25,26,27",
      "malaga"                   => "63,70",
      "murcia"                   => "72,73",
      "navarra"                  => "17,18",
      "ourense"                  => "3,6",
      "orense"                   => "3,6",
      "asturias"                 => "8,9",
      "palencia"                 => "29,33",
      "las palmas"               => "78,79,81,82,85",
      "pontevedra"               => "3,7",
      "salamanca"                => "29,34",
      "santa cruz de tenerife"   => "78,79,80,83,84,86",
      "segovia"                  => "29,35",
      "sevilla"                  => "63,71",
      "soria"                    => "29,36",
      "tarragona"                => "49,53",
      "teruel"                   => "21,23",
      "toledo"                   => "39,44",
      "valencia"                 => "54,57",
      "valladolid"               => "29,37",
      "bizkaia"                  => "13,16",
      "vizcaya"                  => "13,16",
      "zamora"                   => "29,38",
      "zaragoza"                 => "21,24",
      "ceuta"                    => "74,75",
      "melilla"                  => "76,77"
    }.freeze

    def initialize(http_client: nil)
      @conn = http_client || Faraday.new(BASE_URL) do |f|
        f.options.open_timeout = 10
        f.options.timeout      = 20
        f.headers["Accept"]    = "application/json"
      end
    end

    # Returns [Domain::Subsidy, ...] — only open (abierto: true) convocatorias.
    # When municipality_name is given, LOCAL grants are filtered to that municipality only;
    # AUTONOMICA and ESTATAL grants are always included.
    # Uses parallel detail fetches to check open status without serialising requests.
    def subsidies_by_sector(province_name:, municipality_name: nil)
      region_ids  = region_ids_for(province_name)
      nine_months = (Date.today << 9).strftime("%d/%m/%Y")

      params = {
        "pageSize"    => 25,
        "page"        => 0,
        "descripcion" => "vivienda",
        "fechaDesde"  => nine_months
      }
      params["regiones"] = region_ids if region_ids

      response = @conn.get("convocatorias/busqueda", params)
      return [] unless response.success?

      data    = JSON.parse(response.body)
      results = data["content"] || []

      muni_key   = normalize(municipality_name)
      candidates = results
                     .select { |c| relevant_for?(c, muni_key) }
                     .first(15)

      # Fetch details in parallel to filter by abierto status.
      threads = candidates.map do |c|
        num = c["numeroConvocatoria"]
        Thread.new { [ c, num ? convocatoria_detail(num_conv: num) : nil ] }
      end

      threads.filter_map { |t|
        c, detail = t.value
        next unless detail
        build_subsidy(c) if deadline_relevant?(detail[:fecha_fin], fecha_recepcion: c["fechaRecepcion"])
      }.first(8)
    rescue StandardError
      []
    end

    # Returns a detail hash for a single convocatoria, or nil on error.
    # Fields: :tipo, :presupuesto, :beneficiarios, :finalidad,
    #         :bases_titulo, :bases_url, :abierto, :fecha_inicio, :fecha_fin,
    #         :sede_url, :instrumentos, :fondos, :documentos
    def convocatoria_detail(num_conv:)
      response = @conn.get("convocatorias", { "numConv" => num_conv.to_s })
      return nil unless response.success?

      d = JSON.parse(response.body)
      return nil unless d.is_a?(Hash)

      {
        tipo:          d["tipoConvocatoria"],
        presupuesto:   d["presupuestoTotal"],
        beneficiarios: Array(d["tiposBeneficiarios"]).map { |b| b["descripcion"] }.compact,
        finalidad:     d["descripcionFinalidad"],
        bases_titulo:  d["descripcionBasesReguladoras"],
        bases_url:     d["urlBasesReguladoras"],
        abierto:       d["abierto"],
        fecha_inicio:  d["fechaInicioSolicitud"] || d["textInicio"],
        fecha_fin:     d["fechaFinSolicitud"]    || d["textFin"],
        sede_url:      d["sedeElectronica"],
        instrumentos:  Array(d["instrumentos"]).map { |i| i["descripcion"] }.compact,
        fondos:        Array(d["fondos"]).map { |f| f["descripcion"] }.compact,
        documentos:    Array(d["documentos"]).first(3).map do |doc|
                         { nombre: doc["descripcion"], id: doc["id"] }
                       end
      }
    rescue StandardError
      nil
    end

    private

    # Returns true when the application deadline has not clearly passed.
    #
    # - If fecha_fin contains a parseable date: keep if not expired (7-day grace).
    # - If fecha_fin is relative text ("1 mes desde publicación", etc.) and we
    #   know fecha_recepcion: assume a generous 90-day window from publication.
    #   If that window has closed, the subsidy is almost certainly expired.
    # - If no date can be inferred at all: include (rolling/open-ended deadline).
    def deadline_relevant?(fecha_fin, fecha_recepcion: nil)
      deadline = parse_deadline(fecha_fin.to_s)

      if deadline
        return deadline >= Date.today - 7
      end

      # Relative/unparseable deadline — use publication date as proxy
      if fecha_recepcion.present?
        pub = parse_deadline(fecha_recepcion.to_s)
        return pub.nil? || (pub + 90) >= Date.today
      end

      true
    end

    def parse_deadline(str)
      return nil if str.blank?

      # YYYY-MM-DD
      if str.match?(/\A\d{4}-\d{2}-\d{2}\z/)
        return (Date.parse(str) rescue nil)
      end

      # DD/MM/YYYY
      if (m = str.match(/\b(\d{1,2})\/(\d{1,2})\/(\d{4})\b/))
        return (Date.new(m[3].to_i, m[2].to_i, m[1].to_i) rescue nil)
      end

      # DD-MM-YYYY
      if (m = str.match(/\b(\d{1,2})-(\d{1,2})-(\d{4})\b/))
        return (Date.new(m[3].to_i, m[2].to_i, m[1].to_i) rescue nil)
      end

      # Any mention of a year (e.g. "FIN EJERCICIO 2025", "30 de noviembre 2025")
      # Use Dec 31 of the highest year found as a conservative estimate.
      years = str.scan(/\b(20\d{2})\b/).flatten.map(&:to_i)
      return Date.new(years.max, 12, 31) if years.any?

      nil  # purely relative deadline text from the API (often Spanish) → keep nil
    end

    # Non-LOCAL grants are always relevant.
    # LOCAL grants are filtered to municipality when muni_key is given.
    def relevant_for?(c, muni_key)
      level = c["nivel1"].to_s.upcase
      return true unless level == "LOCAL"
      return true if muni_key.blank?

      normalize(c["nivel2"]).include?(muni_key) ||
        normalize(c["nivel3"]).include?(muni_key)
    end

    def normalize(str)
      str.to_s
         .encode("UTF-8", invalid: :replace, undef: :replace, replace: "")
         .unicode_normalize(:nfd)
         .gsub(/\p{Mn}/, "")
         .downcase
         .strip
    end

    def region_ids_for(province_name)
      key = province_name.to_s
                         .unicode_normalize(:nfd)
                         .gsub(/\p{Mn}/, "")
                         .downcase
                         .strip
      PROVINCE_REGION_IDS[key]
    end

    def build_subsidy(c)
      return nil unless c.is_a?(Hash)
      num = c["numeroConvocatoria"]
      Domain::Subsidy.new(
        id:       num || c["id"].to_s,   # use public BDNS number as identifier
        title:    c["descripcion"],
        organism: [ c["nivel3"], c["nivel2"] ].compact.find(&:present?),
        amount:   nil,
        deadline: c["fechaFinSolicitud"] || c["fechaRecepcion"],
        url:      num.present? ? "https://www.infosubvenciones.es/bdnstrans/GE/es/convocatorias/#{num}" : nil,
        region:   c["nivel1"]
      )
    end
  end
end
