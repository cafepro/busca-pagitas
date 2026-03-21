# frozen_string_literal: true

require "open-uri"

module PriceData
  # Downloads and imports SERPAVI rental reference XLSX into +SerpaviPrice+.
  # Supports full synchronous import (+import_all!+) or chunked streaming (+import_chunk!+)
  # for Solid Queue jobs (bounded CPU / memory per job).
  class SerpaviImporter
    DOWNLOAD_URL = "https://cdn.mivau.gob.es/portal-web-mivau/vivienda/serpavi/2025-09-10_bd_SERPAVI_2011-2023.xlsx"
    DEFAULT_PATH = Rails.root.join("db/price_data/serpavi_precios.xlsx")
    BATCH_SIZE = Integer(ENV.fetch("PRICE_IMPORT_SERPAVI_BATCH", "400"))

    def initialize(path = DEFAULT_PATH, logger: Rails.logger)
      @path   = path
      @logger = logger
    end

    def file_present? = File.exist?(@path)

    # Rake-friendly download (stdout messages optional).
    def download!(io: nil)
      label = "SERPAVI"
      if File.exist?(@path)
        age_days = (Time.current - File.mtime(@path)) / 86_400
        if age_days < 85
          msg = "[#{label}] Local cache file (#{age_days.to_i} days old). Skipping download."
          io ? io.puts(msg) : @logger.info(msg)
          return
        end
        msg = "[#{label}] Local file is #{age_days.to_i} days old (>85). Refreshing..."
        io ? io.puts(msg) : @logger.info(msg)
      else
        msg = "[#{label}] Downloading from #{DOWNLOAD_URL} ..."
        io ? io.puts(msg) : @logger.info(msg)
      end

      FileUtils.mkdir_p(File.dirname(@path))

      URI.open(DOWNLOAD_URL,
        "User-Agent" => "Mozilla/5.0 (compatible; catastro-plus/1.0)",
        read_timeout: 300
      ) do |remote|
        File.binwrite(@path, remote.read)
      end

      msg = "[#{label}] Saved to #{@path} (#{(File.size(@path) / 1024.0).round(1)} KB)"
      io ? io.puts(msg) : @logger.info(msg)
    rescue OpenURI::HTTPError, SocketError, Errno::ECONNREFUSED => e
      msg = "[#{label}] Download error: #{e.message}"
      io ? io.puts(msg) : @logger.error(msg)
      msg = "[#{label}] Manual download: #{DOWNLOAD_URL}"
      io ? io.puts(msg) : @logger.info(msg)
      raise
    end

    # Full import in the current process (original rake behaviour).
    def import_all!(io: nil)
      import_chunk!(start_row: 2, max_municipality_rows: nil, io: io).slice(:imported, :errors)
    end

    # Stream from Excel row +start_row+ (>= 2). Stops after +max_municipality_rows+ valid municipality
    # rows when that value is set; otherwise runs until EOF.
    # Returns: { imported:, errors:, next_start_row: Integer or nil }
    def import_chunk!(start_row:, max_municipality_rows:, io: nil)
      require "roo"

      unless file_present?
        msg = "[SERPAVI] File missing at #{@path}. Aborting chunk."
        io ? io.puts(msg) : @logger.error(msg)
        return { imported: 0, errors: 0, next_start_row: nil }
      end

      xlsx = Roo::Spreadsheet.open(@path.to_s, extension: :xlsx)
      xlsx.default_sheet = "Municipios"

      header = xlsx.row(1).map { |v| v.to_s.strip }
      year_suffixes = header
        .grep(/\AALQM2_LV_M_VC_(\d{2})\z/) { $1 }
        .map(&:to_i)
        .sort

      if year_suffixes.empty?
        msg = "[SERPAVI] No ALQM2_LV_M_VC_xx columns found in header row."
        io ? io.puts(msg) : @logger.error(msg)
        return { imported: 0, errors: 0, next_start_row: nil }
      end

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
      municipalities_in_chunk = 0
      row_index = 1
      next_start_row = nil

      flush_batch = lambda do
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
        row_index += 1
        next if row_index < start_row

        values = row.map { |c| c&.value }
        next if values.compact.empty?

        province_code     = values[0]&.to_s&.strip&.rjust(2, "0").presence
        municipality_code = values[2]&.to_s&.strip&.rjust(5, "0").presence
        municipality_name = values[3]&.to_s&.strip.presence

        if [ province_code, municipality_code, municipality_name ].any?(&:nil?)
          next
        end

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

          flush_batch.call if batch.size >= BATCH_SIZE
        end

        municipalities_in_chunk += 1
        if max_municipality_rows && municipalities_in_chunk >= max_municipality_rows
          flush_batch.call
          next_start_row = row_index + 1
          break
        end
      rescue StandardError => e
        errors += 1
        if errors <= 5
          msg = "  Row skipped: #{e.message}"
          io ? io.puts(msg) : @logger.warn(msg)
        end
      end

      flush_batch.call if batch.any?

      xlsx = nil
      GC.start

      { imported: imported, errors: errors, next_start_row: next_start_row }
    end

    private

    def parse_price(value)
      return nil if value.nil?
      str = value.to_s.strip
      return nil if str.empty? || str.casecmp("n.r").zero? || str == "-"
      f = str.to_f
      f > 0 ? f.round(2) : nil
    end
  end
end
