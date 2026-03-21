module UseCases
  # Fetches historical price evolution for a municipality:
  #   - Sale: quarterly MITMA appraisal values (€/m², 2005–present)
  #   - Rent: annual SERPAVI reference prices (€/m²/month, 2011–2023)
  #
  # Returns { sale: [...], rent: [...] } where each element is a hash
  # with :label (human-readable period) and :price_per_sqm.
  # Returns nil when no data is available for either series.
  class GetPriceTrend
    YEARS_TO_SHOW = 15

    def initialize(mitma_port:, serpavi_port:)
      @mitma_port   = mitma_port
      @serpavi_port = serpavi_port
    end

    def call(municipality_code:, municipality_name: nil)
      cutoff = Date.today.year - YEARS_TO_SHOW

      sale_raw = @mitma_port.price_history_for(
        municipality_code.to_s, municipality_name: municipality_name
      ).select { |r| r[:year] >= cutoff }

      rent_raw = @serpavi_port.price_history_for(municipality_code.to_s)
                              .select { |r| r[:year] >= cutoff }

      return nil if sale_raw.empty? && rent_raw.empty?

      {
        sale: sale_raw.map { |r| { label: "#{r[:year]} T#{r[:quarter]}", price_per_sqm: r[:price_per_sqm] } },
        rent: rent_raw.map { |r| { label: r[:year].to_s, price_per_sqm: r[:price_per_sqm] } }
      }
    end
  end
end
