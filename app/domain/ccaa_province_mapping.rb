module Domain
  # Maps 2-digit INE province codes to the exact CCAA name used by the INE IPV API.
  # The names must match the "Nombre" field returned by:
  #   https://servicios.ine.es/wstempus/js/ES/DATOS_TABLA/76201
  module CcaaProvinceMapping
    # Province code (String) → CCAA name as used in INE IPV series
    TABLE = {
      "01" => "País Vasco",
      "02" => "Castilla-La Mancha",
      "03" => "Comunitat Valenciana",
      "04" => "Andalucía",
      "05" => "Castilla y León",
      "06" => "Extremadura",
      "07" => "Balears, Illes",
      "08" => "Cataluña",
      "09" => "Castilla y León",
      "10" => "Extremadura",
      "11" => "Andalucía",
      "12" => "Comunitat Valenciana",
      "13" => "Castilla-La Mancha",
      "14" => "Andalucía",
      "15" => "Galicia",
      "16" => "Castilla-La Mancha",
      "17" => "Cataluña",
      "18" => "Andalucía",
      "19" => "Castilla-La Mancha",
      "20" => "País Vasco",
      "21" => "Andalucía",
      "22" => "Aragón",
      "23" => "Andalucía",
      "24" => "Castilla y León",
      "25" => "Cataluña",
      "26" => "Rioja, La",
      "27" => "Galicia",
      "28" => "Madrid, Comunidad de",
      "29" => "Andalucía",
      "30" => "Murcia, Región de",
      "31" => "Navarra, Comunidad Foral de",
      "32" => "Galicia",
      "33" => "Asturias, Principado de",
      "34" => "Castilla y León",
      "35" => "Canarias",
      "36" => "Galicia",
      "37" => "Castilla y León",
      "38" => "Canarias",
      "39" => "Cantabria",
      "40" => "Castilla y León",
      "41" => "Andalucía",
      "42" => "Castilla y León",
      "43" => "Cataluña",
      "44" => "Aragón",
      "45" => "Castilla-La Mancha",
      "46" => "Comunitat Valenciana",
      "47" => "Castilla y León",
      "48" => "País Vasco",
      "49" => "Castilla y León",
      "50" => "Aragón",
      "51" => "Ceuta",
      "52" => "Melilla"
    }.freeze

    def self.ccaa_for(province_code)
      TABLE[province_code.to_s.rjust(2, "0")]
    end
  end
end
