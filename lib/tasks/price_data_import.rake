# rake price_data:import_mitma     — downloads + imports MITMA sale prices per municipality
# rake price_data:import_serpavi   — downloads + imports SERPAVI rental reference prices
# rake price_data:import_all       — runs both
#
# Both tasks auto-download the source files if not cached locally (or older than 85 days).

namespace :price_data do
  # Fewer DB round-trips; GC between batches helps small VPS containers (MITMA XLS is memory-heavy in Roo).
  MITMA_UPSERT_BATCH_SIZE   = Integer(ENV.fetch("PRICE_IMPORT_MITMA_BATCH", "400"))
  SERPAVI_UPSERT_BATCH_SIZE = Integer(ENV.fetch("PRICE_IMPORT_SERPAVI_BATCH", "400"))

  MITMA_SOURCES = {
    # Free-housing appraised values — municipalities >25k inhabitants (MITMA/Fomento)
    # Multi-sheet XLS: one sheet per quarter (e.g. "T4A2025").
    # Updated quarterly. Province+name based, no INE municipality codes.
    download_url: "https://apps.fomento.gob.es/BoletinOnline2/sedal/35103500.XLS",
    local_path: Rails.root.join("db/price_data/mitma_precios_municipios.xls")
  }.freeze

  SERPAVI_SOURCES = {
    # Spanish national rental index database (MIVAU CDN)
    # Wide-format XLSX: one row per municipality, columns per year (suffix _11.._23).
    download_url: "https://cdn.mivau.gob.es/portal-web-mivau/vivienda/serpavi/2025-09-10_bd_SERPAVI_2011-2023.xlsx",
    local_path: Rails.root.join("db/price_data/serpavi_precios.xlsx")
  }.freeze

  # Province name (as it appears in MITMA files) → 2-digit INE province code.
  # Includes common variants found in the source XLS (typos, bilingual names, all-caps).
  PROVINCE_NAME_TO_CODE = {
    # Andalusia
    "Almería" => "04", "Cádiz" => "11", "Córdoba" => "14", "Granada" => "18",
    "Huelva" => "21", "Jaén" => "23", "Málaga" => "29", "Sevilla" => "41",
    # Aragon
    "Huesca" => "22", "Teruel" => "44", "Zaragoza" => "50",
    # Asturias (appears as all-caps in MITMA)
    "Asturias" => "33", "ASTURIAS" => "33",
    # Baleares (appears in Catalan)
    "Islas Baleares" => "07", "Illes Balears" => "07", "ILLES BALEARS" => "07",
    # Canarias (cut across two lines in some MITMA editions)
    "Las Palmas" => "35",
    "Santa Cruz de Tenerife" => "38", "Santa Cruz de" => "38", "Tenerife" => "38",
    # Cantabria (appears with accent on 'i' in some editions)
    "Cantabria" => "39", "Cantabría" => "39",
    # Castile and León
    "Ávila" => "05", "Burgos" => "09", "León" => "24", "Palencia" => "34",
    "Salamanca" => "37", "Segovia" => "40", "Soria" => "42",
    "Valladolid" => "47", "Valladodid" => "47",  # typo in source
    "Zamora" => "49",
    # Castilla-La Mancha
    "Albacete" => "02", "Ciudad Real" => "13", "Cuenca" => "16",
    "Guadalajara" => "19", "Toledo" => "45",
    # Catalonia
    "Barcelona" => "08", "Girona" => "17", "Lleida" => "25", "Tarragona" => "43",
    # Comunidad Valenciana (bilingual names in some editions)
    "Alicante" => "03", "Alicante/Alacant" => "03",
    "Castellón" => "12", "Castellón/Castelló" => "12",
    "Valencia" => "46", "Valencia/València" => "46",
    # Extremadura
    "Badajoz" => "06", "Cáceres" => "10",
    # Galicia (historical 'La' vs 'A')
    "A Coruña" => "15", "La Coruña" => "15", "Lugo" => "27",
    "Ourense" => "32", "Pontevedra" => "36",
    # Madrid
    "Madrid" => "28",
    # Murcia
    "Murcia" => "30",
    # Navarra
    "Navarra" => "31",
    # Basque Country (bilingual names in source)
    "Álava" => "01", "Araba/Alava" => "01", "Araba/Álava" => "01",
    "Gipuzkoa" => "20", "Guipúzcoa" => "20",
    "Bizkaia" => "48", "Vizcaya" => "48",
    # La Rioja
    "La Rioja" => "26",
    # Autonomous cities
    "Ceuta" => "51", "Melilla" => "52"
  }.freeze

  # ─── MITMA ────────────────────────────────────────────────────────────────

  desc "Import MITMA average sale prices per municipality (auto-downloads if needed)"
  task import_mitma: :environment do
    path = MITMA_SOURCES[:local_path]
    download_if_needed(MITMA_SOURCES[:download_url], path, "MITMA")

    unless File.exist?(path)
      puts "[MITMA] Could not obtain file. Aborting."
      next
    end

    puts "[MITMA] Importing from #{path}..."
    require "roo"
    require "roo-xls"

    begin
      xlsx = Roo::Spreadsheet.open(path.to_s, extension: :xls)

      # All sheets follow the pattern TxAyyyy (e.g. T4A2025).
      all_sheets = xlsx.sheets
        .map { |s| { name: s, parsed: parse_sheet_name(s) } }
        .select { |s| s[:parsed] }
        .sort_by { |s| [ s[:parsed][:year], s[:parsed][:quarter] ] }

      if all_sheets.empty?
        puts "[MITMA] No sheet matched TxAyyyy pattern. Aborting."
        next
      end

      puts "[MITMA] #{all_sheets.size} sheets to import " \
           "(#{all_sheets.first[:name].strip}…#{all_sheets.last[:name].strip})"

      imported = 0
      errors   = 0
      batch    = []

      flush_mitma_batch = lambda do
        return if batch.empty?

        MitmaPrice.upsert_all(
          batch.dup,
          unique_by:   %i[province_code municipality_name year quarter],
          update_only: %i[price_per_sqm price_new price_old transaction_count municipality_code updated_at]
        )
        imported += batch.size
        batch.clear
        GC.start
      rescue StandardError
        batch.each do |record|
          MitmaPrice.upsert(record,
            unique_by:   %i[province_code municipality_name year quarter],
            update_only: %i[price_per_sqm price_new price_old transaction_count municipality_code updated_at])
          imported += 1
        rescue StandardError
          errors += 1
        end
        batch.clear
        GC.start
      end

      all_sheets.each do |sheet_info|
        year    = sheet_info[:parsed][:year]
        quarter = sheet_info[:parsed][:quarter]
        xlsx.default_sheet = sheet_info[:name]

        current_prov = nil
        last_row     = xlsx.last_row

        # Data rows start at 18; province name (col B, index 1) fills down,
        # municipality (col C, index 2), total price (col F, index 5),
        # new ≤5y (col D, index 3), old >5y (col E, index 4).
        (18..last_row).each do |row_num|
          values = xlsx.row(row_num)
          next if values.compact.empty?

          prov_name = values[1]&.to_s&.strip.presence
          muni_name = values[2]&.to_s&.strip.presence
          price     = parse_price(values[5])

          current_prov = prov_name if prov_name
          next if muni_name.nil? || current_prov.nil? || price.nil?

          prov_code = province_code_for(current_prov)
          unless prov_code
            errors += 1
            next
          end

          batch << {
            province_code:     prov_code,
            municipality_code: nil,
            municipality_name: muni_name,
            year:              year,
            quarter:           quarter,
            price_per_sqm:     price,
            price_new:         parse_price(values[3]),
            price_old:         parse_price(values[4]),
            transaction_count: parse_count(values[9]),
            created_at:        Time.current,
            updated_at:        Time.current
          }

          flush_mitma_batch.call if batch.size >= MITMA_UPSERT_BATCH_SIZE
        rescue StandardError
          errors += 1
        end

        flush_mitma_batch.call
        GC.start
      end

      xlsx = nil
      GC.start

      puts "[MITMA] Imported: #{imported} rows, errors: #{errors}"
    rescue StandardError => e
      puts "[MITMA] Error reading file: #{e.message}"
      raise
    end
  end

  # ─── SERPAVI ──────────────────────────────────────────────────────────────

  desc "Import SERPAVI rental reference prices per municipality (auto-downloads if needed)"
  task import_serpavi: :environment do
    path = SERPAVI_SOURCES[:local_path]
    download_if_needed(SERPAVI_SOURCES[:download_url], path, "SERPAVI")

    unless File.exist?(path)
      puts "[SERPAVI] Could not obtain file. Aborting."
      next
    end

    puts "[SERPAVI] Importing from #{path}..."
    require "roo"

    begin
      xlsx = Roo::Spreadsheet.open(path.to_s, extension: :xlsx)
      xlsx.default_sheet = "Municipios"

      header = xlsx.row(1).map { |v| v.to_s.strip }

      # Find ALL available year suffixes (e.g. [11, 12, ..., 23] → 2011…2023)
      year_suffixes = header
        .grep(/\AALQM2_LV_M_VC_(\d{2})\z/) { $1 }
        .map(&:to_i)
        .sort

      if year_suffixes.empty?
        puts "[SERPAVI] No ALQM2_LV_M_VC_xx columns found in header row."
        next
      end

      puts "[SERPAVI] #{year_suffixes.size} years to import " \
           "(#{2000 + year_suffixes.first}…#{2000 + year_suffixes.last})"

      # Pre-compute column indices for each year so we don't call .index inside the loop
      year_cols = year_suffixes.map do |suffix|
        {
          year:    2000 + suffix,
          mid_idx: header.index("ALQM2_LV_M_VC_#{suffix}"),
          p25_idx: header.index("ALQM2_LV_25_VC_#{suffix}"),
          p75_idx: header.index("ALQM2_LV_75_VC_#{suffix}")
        }
      end

      imported = 0
      errors   = 0
      batch    = []

      flush_serpavi_batch = lambda do
        return if batch.empty?

        SerpaviPrice.upsert_all(
          batch.dup,
          unique_by:   %i[municipality_code year],
          update_only: %i[price_per_sqm price_p25 price_p75 municipality_name updated_at]
        )
        imported += batch.size
        batch.clear
        GC.start
      rescue StandardError
        batch.each do |record|
          SerpaviPrice.upsert(record,
            unique_by:   %i[municipality_code year],
            update_only: %i[price_per_sqm price_p25 price_p75 municipality_name updated_at])
          imported += 1
        rescue StandardError
          errors += 1
        end
        batch.clear
        GC.start
      end

      xlsx.each_row_streaming(offset: 1, pad_cells: true) do |row|
        values = row.map { |c| c&.value }
        next if values.compact.empty?

        province_code     = values[0]&.to_s&.strip&.rjust(2, "0").presence
        municipality_code = values[2]&.to_s&.strip&.rjust(5, "0").presence
        municipality_name = values[3]&.to_s&.strip.presence

        next if [ province_code, municipality_code, municipality_name ].any?(&:nil?)

        year_cols.each do |yc|
          price = parse_price(values[yc[:mid_idx]])
          next if price.nil?

          batch << {
            province_code:     province_code,
            municipality_code: municipality_code,
            municipality_name: municipality_name,
            year:              yc[:year],
            price_per_sqm:     price,
            price_p25:         yc[:p25_idx] && parse_price(values[yc[:p25_idx]]),
            price_p75:         yc[:p75_idx] && parse_price(values[yc[:p75_idx]]),
            created_at:        Time.current,
            updated_at:        Time.current
          }

          flush_serpavi_batch.call if batch.size >= SERPAVI_UPSERT_BATCH_SIZE
        end
      rescue StandardError => e
        errors += 1
        puts "  Row skipped: #{e.message}" if errors <= 5
      end

      flush_serpavi_batch.call
      xlsx = nil
      GC.start

      puts "[SERPAVI] Imported: #{imported} rows, errors: #{errors}"
    rescue StandardError => e
      puts "[SERPAVI] Error reading file: #{e.message}"
      raise
    end
  end

  desc "Import all price data (MITMA + SERPAVI)"
  task import_all: %i[import_mitma import_serpavi]

  private

  def download_if_needed(url, path, label)
    if File.exist?(path)
      age_days = (Time.current - File.mtime(path)) / 86_400
      if age_days < 85
        puts "[#{label}] Local cache file (#{age_days.to_i} days old). Skipping download."
        return
      end
      puts "[#{label}] Local file is #{age_days.to_i} days old (>85). Refreshing..."
    else
      puts "[#{label}] Downloading from #{url} ..."
    end

    require "open-uri"
    FileUtils.mkdir_p(File.dirname(path))

    URI.open(url,
      "User-Agent" => "Mozilla/5.0 (compatible; catastro-plus/1.0)",
      read_timeout: 300
    ) do |remote|
      File.binwrite(path, remote.read)
    end

    puts "[#{label}] Saved to #{path} (#{(File.size(path) / 1024.0).round(1)} KB)"
  rescue OpenURI::HTTPError, SocketError, Errno::ECONNREFUSED => e
    puts "[#{label}] Download error: #{e.message}"
    puts "[#{label}] Manual download: #{url}"
  end

  # Parses sheet name like "T4A2025" or "T2A2024 " → { year:, quarter: }
  def parse_sheet_name(name)
    m = name.to_s.strip.match(/\AT(\d)A(\d{4})\z/)
    return nil unless m
    { quarter: m[1].to_i, year: m[2].to_i }
  end

  # Returns a Float price or nil; handles "n.r" (not reported) and blank values.
  def parse_price(value)
    return nil if value.nil?
    str = value.to_s.strip
    return nil if str.empty? || str.casecmp("n.r").zero? || str == "-"
    f = str.to_f
    f > 0 ? f.round(2) : nil
  end

  # Case-insensitive, accent-insensitive lookup of province code.
  def province_code_for(name)
    normalized = name.to_s.unicode_normalize(:nfd).gsub(/\p{Mn}/, "").downcase.strip
    PROVINCE_NAME_TO_CODE.each do |k, v|
      k_norm = k.unicode_normalize(:nfd).gsub(/\p{Mn}/, "").downcase
      return v if k_norm == normalized
    end
    nil
  end

  def parse_count(value)
    return nil if value.nil?
    i = value.to_s.to_i
    i > 0 ? i : nil
  end
end
