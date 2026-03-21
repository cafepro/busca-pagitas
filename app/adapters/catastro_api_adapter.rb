module Adapters
  # HTTP adapter for the Catastro public (non-protected) web services.
  # Docs: https://www.catastro.hacienda.gob.es/ayuda/servicios_web.htm
  #
  # Available without auth: RC, address, surface area, use, construction year, coordinates.
  # Protected data (valor catastral, owner) requires a formal Catastro agreement.
  class CatastroApiAdapter
    JSON_BASE = "https://ovc.catastro.meh.es/OVCServWeb/OVCWcfCallejero/COVCCallejero.svc/json"

    TIMEOUT_EXCEPTIONS = [ Faraday::TimeoutError, Faraday::ConnectionFailed,
                           Net::ReadTimeout, Net::OpenTimeout ].freeze

    def initialize(http_client: nil)
      @conn = http_client || Faraday.new do |f|
        f.options.open_timeout = 10
        f.options.timeout      = 25
      end
    end

    def provinces
      response = @conn.get("#{JSON_BASE}/ObtenerProvincias")
      return [] unless response.success?

      data = JSON.parse(response.body)
      raw  = dig(data, "consulta_provincieroResult", "provinciero", "prov")
      Array(raw).map { |p| { code: p["cpine"], name: normalize(p["np"]) } }
    rescue StandardError
      []
    end

    def municipalities(province_name)
      response = @conn.get("#{JSON_BASE}/ObtenerMunicipios", { "Provincia" => province_name, "Municipio" => "" })
      return [] unless response.success?

      data = JSON.parse(response.body)
      raw  = dig(data, "consulta_municipieroResult", "municipiero", "muni")
      Array(raw).map do |m|
        {
          code:     m.dig("loine", "cm") || m.dig("locat", "cmc"),
          ine_code: "#{m.dig('loine', 'cp')}#{m.dig('loine', 'cm')&.rjust(3, '0')}",
          name:     normalize(m["nm"])
        }
      end
    rescue StandardError
      []
    end

    # Returns { properties: [Domain::Property, ...] } or { error: String }
    def search_by_address(provincia:, municipio:, tipo_via:, calle:, numero:, bloque: nil, escalera: nil, planta: nil, puerta: nil)
      params = {
        "Provincia" => provincia, "Municipio" => municipio,
        "Sigla" => tipo_via, "Calle" => calle, "Numero" => numero,
        "Bloque" => bloque, "Escalera" => escalera, "Planta" => planta, "Puerta" => puerta
      }.compact

      with_retries do
        response = @conn.get("#{JSON_BASE}/Consulta_DNPLOC", params)
        return { error: "Sin respuesta de Catastro" } unless response.success?

        data   = JSON.parse(response.body)
        result = data["consulta_dnplocResult"] || {}

        if (err = result.dig("lerr", "err"))
          return { error: err["des"] || "Dirección no encontrada" }
        end

        raw = result.dig("lrcdnp", "rcdnp")
        return { error: "No se han encontrado inmuebles en esa dirección." } if raw.nil?

        { properties: Array(raw).filter_map { |r| build_property(r) } }
      end
    rescue StandardError => e
      { error: "Error consultando Catastro: #{e.message}" }
    end

    # Looks up a property using only its RC (no province/municipality needed).
    # Catastro resolves the location from the RC alone when both fields are blank.
    def property_details_by_rc(rc:)
      property_details(rc: rc, provincia: "", municipio: "")
    end

    # Returns Domain::Property or { error: String }
    def property_details(rc:, provincia:, municipio:)
      params   = { "Provincia" => provincia, "Municipio" => municipio, "RefCat" => rc[0, 14] }
      response = @conn.get("#{JSON_BASE}/Consulta_DNPRC", params)

      if response.success? && !response.body.strip.start_with?("<")
        data = (JSON.parse(response.body) rescue nil)
        if data
          result = data["consulta_dnprcResult"] || {}
          unless result.dig("lerr", "err")
            raw   = result.dig("lrcdnp", "rcdnp")
            match = Array(raw).find { |r| build_rc(r["rc"]) == rc } || Array(raw).first
            if match
              prop = build_property(match)
              return Domain::Property.new(**prop.to_h.merge(rc: rc)) if prop
            end
          end
        end
      end

      { error: "No se pudo obtener información del inmueble con RC #{rc}." }
    rescue StandardError => e
      { error: "Error obteniendo datos catastrales: #{e.message}" }
    end

    private

    def build_property(r)
      return nil unless r.is_a?(Hash)

      rc    = build_rc(r["rc"])
      dt    = r["dt"]    || {}
      debi  = r["debi"]  || {}
      lourb = dt.dig("locs", "lous", "lourb") || {}
      loint = lourb["loint"] || {}

      # La SEC (OVCConCiud) usa códigos de delegación/municipio catastral (locat), no los INE (loine).
      # p. ej. Gijón: loine cp=33 → del=52; Madrid capital: loine cm=79 → mun=900 (locat.cmc).
      del, mun = resolve_ovc_locat_codes(dt)

      Domain::Property.new(
        rc:                 rc,
        address:            build_address(dt),
        floor:              loint["pt"],
        door:               loint["pu"],
        staircase:          loint["es"].presence,
        use:                debi["luso"],
        surface_area:       debi["sfc"]&.to_i,
        construction_year:  debi["ant"]&.to_i,
        building_type:      debi["cpt"],
        postal_code:        lourb["dp"].presence,
        municipality:       dt["nm"],
        province:           dt["np"],
        reference_value_url: "https://www.sedecatastro.gob.es/Accesos/SECAccvrTC.aspx?destino=3&ejercicio=#{Date.current.year}&rc=#{rc}",
        catastro_url:        build_catastro_url(rc, del, mun)
      )
    end

    # Consulta_DNP no incluye locat; lo obtenemos de ObtenerMunicipios (caché 7 días).
    def resolve_ovc_locat_codes(dt)
      province     = dt["np"].presence
      ine_cp       = dt.dig("loine", "cp").presence
      ine_cm       = dt.dig("loine", "cm").presence
      mun_name     = dt["nm"].presence
      return [ nil, nil ] unless province && ine_cp && ine_cm

      cache_key = "catastro/ovc_locat/v1/#{province}/#{ine_cp}/#{ine_cm}"

      fetch_pair = lambda do
        lookup_locat_codes(province, ine_cp, ine_cm, mun_name) || [ nil, nil ]
      end

      if defined?(Rails) && Rails.respond_to?(:cache)
        Rails.cache.fetch(cache_key, expires_in: 7.days, &fetch_pair)
      else
        fetch_pair.call
      end
    rescue StandardError
      lookup_locat_codes(province, ine_cp, ine_cm, mun_name) || [ nil, nil ]
    end

    def lookup_locat_codes(province_name, ine_cp, ine_cm, municipality_name)
      response = @conn.get("#{JSON_BASE}/ObtenerMunicipios", { "Provincia" => province_name, "Municipio" => "" })
      return nil unless response.success?

      data = JSON.parse(response.body)
      raw  = dig(data, "consulta_municipieroResult", "municipiero", "muni")
      list = Array(raw)

      match = list.find { |m| loine_pair_matches?(m, ine_cp, ine_cm) }
      if match.nil? && municipality_name.present?
        match = list.find { |m| normalize(m["nm"]).casecmp?(normalize(municipality_name)) }
      end
      return nil unless match

      cd  = match.dig("locat", "cd").presence
      cmc = match.dig("locat", "cmc").presence
      return nil unless cd && cmc

      [ cd, cmc ]
    rescue StandardError
      nil
    end

    def loine_pair_matches?(muni_row, ine_cp, ine_cm)
      m_cp = muni_row.dig("loine", "cp")
      m_cm = muni_row.dig("loine", "cm")
      numeric_string_equal?(m_cp, ine_cp) && numeric_string_equal?(m_cm, ine_cm)
    end

    def numeric_string_equal?(a, b)
      return false if a.blank? || b.blank?

      if a.to_s.match?(/\A\d+\z/) && b.to_s.match?(/\A\d+\z/)
        Integer(a, 10) == Integer(b, 10)
      else
        a.to_s == b.to_s
      end
    end

    # URL oficial de ficha de inmueble (nuevo visor). Ver formato documentado en
    # https://www1.sedecatastro.gob.es/.../OVCConCiud.aspx?del=&mun=&UrbRus=U&RefC=...
    def build_catastro_url(rc, del, mun)
      if del.present? && mun.present?
        del_q = normalize_catastro_code_param(del)
        mun_q = normalize_catastro_code_param(mun)
        "https://www1.sedecatastro.gob.es/CYCBienInmueble/OVCConCiud.aspx" \
          "?del=#{del_q}&mun=#{mun_q}&UrbRus=U&RefC=#{CGI.escape(rc)}" \
          "&Apenom=&esBice=&RCBice1=&RCBice2=&DenoBice=&from=nuevoVisor&ZV=NO&anyoZV="
      else
        "https://www1.sedecatastro.gob.es/CYCBienInmueble/OVCBusqueda.aspx?pest=rc&RCCompleta=#{CGI.escape(rc)}"
      end
    end

    # Catastro suele usar códigos sin ceros a la izquierda en la query (ej. mun=24).
    def normalize_catastro_code_param(value)
      s = value.to_s.strip
      return s unless s.match?(/\A\d+\z/)

      Integer(s, 10).to_s
    end

    def build_rc(rc_hash)
      return "" unless rc_hash.is_a?(Hash)
      [ rc_hash["pc1"], rc_hash["pc2"], rc_hash["car"], rc_hash["cc1"], rc_hash["cc2"] ].join
    end

    def build_address(dt)
      return nil unless dt.is_a?(Hash)
      lourb = dt.dig("locs", "lous", "lourb") || {}
      dir   = lourb["dir"] || {}
      loint = lourb["loint"] || {}
      [
        [ dir["tv"], dir["nv"] ].compact.join(" ").presence,
        dir["pnp"].presence&.then { |n| "nº #{n}" },
        [ ("Pl. #{loint['pt']}" if loint["pt"].present?), ("Pta. #{loint['pu']}" if loint["pu"].present?) ].compact.join(" ").presence,
        dt["nm"]
      ].compact.join(", ")
    end

    def with_retries(attempts: 2, wait: 1.5)
      tries = 0
      begin
        yield
      rescue *TIMEOUT_EXCEPTIONS
        tries += 1
        sleep(wait) && retry if tries < attempts
        { error: :catastro_timeout }
      end
    end

    def dig(hash, *keys)
      keys.reduce(hash) { |h, k| h.is_a?(Hash) ? h[k] : nil }
    end

    def normalize(str)
      str.to_s.encode("UTF-8", invalid: :replace, undef: :replace).strip
    end
  end
end
