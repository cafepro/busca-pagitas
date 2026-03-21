module Adapters
  # AR-backed repository for MITMA average sale prices per municipality.
  # Returns plain hashes (no AR objects leak into the domain layer).
  #
  # MITMA source data covers only municipalities with >25,000 inhabitants and
  # does not include INE municipality codes, so lookups fall back to a
  # normalized name match within the same province when no exact code matches.
  class MitmaPriceRepository
    # Returns { price_per_sqm:, price_new:, price_old:, year:, quarter:, municipality_name: } or nil.
    # municipality_code: 5-digit INE code (province in first 2 digits)
    # municipality_name: canonical name for name-based fallback
    def latest_price_for(municipality_code, municipality_name: nil)
      row = by_code(municipality_code) ||
            by_province_and_name(municipality_code, municipality_name)

      return nil if row.nil?

      { price_per_sqm: row[0], price_new: row[1], price_old: row[2],
        year: row[3], quarter: row[4], municipality_name: row[5] }
    rescue ActiveRecord::StatementInvalid => e
      raise e unless missing_mitma_table?(e)

      nil
    end

    # Returns [{year:, quarter:, price_per_sqm:}, ...] ordered chronologically.
    # Uses used-housing price (price_old, >5 years) when available; falls back to
    # total average (price_per_sqm) for older records that lack the breakdown.
    def price_history_for(municipality_code, municipality_name: nil)
      rows = history_by_code(municipality_code)
      rows = history_by_province_and_name(municipality_code, municipality_name) if rows.empty? && municipality_name

      rows.map { |r| { year: r[0], quarter: r[1], price_per_sqm: (r[3].present? ? r[3].to_f : r[2].to_f) } }
    rescue ActiveRecord::StatementInvalid => e
      raise e unless missing_mitma_table?(e)

      []
    end

    private

    def missing_mitma_table?(error)
      error.message.include?("mitma_prices")
    end

    def by_code(municipality_code)
      MitmaPrice
        .where(municipality_code: municipality_code.to_s)
        .order(year: :desc, quarter: :desc)
        .pick(:price_per_sqm, :price_new, :price_old, :year, :quarter, :municipality_name)
    end

    def history_by_code(municipality_code)
      MitmaPrice
        .where(municipality_code: municipality_code.to_s)
        .order(:year, :quarter)
        .pluck(:year, :quarter, :price_per_sqm, :price_old)
    end

    def history_by_province_and_name(municipality_code, municipality_name)
      province_code = municipality_code.to_s[0, 2]
      return [] if province_code.blank?

      normalized = normalize(municipality_name)

      MitmaPrice
        .where(province_code: province_code)
        .order(:year, :quarter)
        .pluck(:year, :quarter, :price_per_sqm, :price_old, :municipality_name)
        .select { |row| normalize(row.last) == normalized }
        .map { |row| row[0..3] }
    end

    # Normalizes municipality name for fuzzy matching (removes accents and punctuation).
    def normalize(name)
      name.to_s
          .encode("UTF-8", invalid: :replace, undef: :replace, replace: "")
          .unicode_normalize(:nfd)
          .gsub(/\p{Mn}/, "")
          .downcase
          .gsub(/[^a-z0-9\s]/, "")
          .strip
    end

    def by_province_and_name(municipality_code, municipality_name)
      return nil if municipality_name.nil?

      province_code = municipality_code.to_s[0, 2]
      return nil if province_code.blank?

      normalized = normalize(municipality_name)

      # Fetch all names for the province and do normalized comparison in Ruby
      # (avoids locale-specific SQL COLLATE issues with SQLite).
      candidates = MitmaPrice
        .where(province_code: province_code)
        .order(year: :desc, quarter: :desc)
        .pluck(:price_per_sqm, :price_new, :price_old, :year, :quarter, :municipality_name)

      candidates.find { |row| normalize(row.last) == normalized }
    end
  end
end
