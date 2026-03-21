module Adapters
  # AR-backed repository for SERPAVI rental reference prices per municipality.
  # Returns plain hashes (no AR objects leak into the domain layer).
  class SerpaviPriceRepository
    # Returns [{year:, price_per_sqm:}, ...] ordered chronologically.
    def price_history_for(municipality_code)
      SerpaviPrice
        .where(municipality_code: municipality_code.to_s)
        .where.not(price_per_sqm: nil)
        .order(:year)
        .pluck(:year, :price_per_sqm)
        .map { |r| { year: r[0], price_per_sqm: r[1].to_f } }
    rescue ActiveRecord::StatementInvalid => e
      raise e unless missing_serpavi_table?(e)

      []
    end

    # Returns { price_per_sqm:, price_p25:, price_p75:, year:, municipality_name: } or nil
    def latest_price_for(municipality_code)
      row = SerpaviPrice
        .where(municipality_code: municipality_code.to_s)
        .order(year: :desc)
        .pick(:price_per_sqm, :price_p25, :price_p75, :year, :municipality_name)

      return nil if row.nil?

      { price_per_sqm: row[0], price_p25: row[1], price_p75: row[2],
        year: row[3], municipality_name: row[4] }
    rescue ActiveRecord::StatementInvalid => e
      raise e unless missing_serpavi_table?(e)

      nil
    end

    private

    def missing_serpavi_table?(error)
      error.message.include?("serpavi_prices")
    end
  end
end
