module UseCases
  # Estimates sale and rental prices for a property by combining:
  #   - Surface area (from Catastro)
  #   - Average sale price per m² for the municipality (MITMA port) as base
  #   - Reference rental price per m² (SERPAVI port) as base
  #   - Optional: INE IPV quarterly index (ipv_port) to adjust base prices
  #     forward to the current quarter, reflecting recent market trends.
  #
  # Price ranges use real statistical spreads from the source data:
  #   - Rent min/max: SERPAVI P25/P75 percentiles for the municipality.
  #   - Sale min/max: MITMA appraisal values for old (>5 years) vs new (≤5 years)
  #     housing. When unavailable, falls back to ±FALLBACK_MARGIN_PERCENT.
  #
  # Returns a Domain::PriceEstimate or nil if no price data is available.
  class EstimatePropertyPrice
    FALLBACK_MARGIN_PERCENT = 20

    def initialize(mitma_port:, serpavi_port:, ipv_port: nil)
      @mitma_port   = mitma_port
      @serpavi_port = serpavi_port
      @ipv_port     = ipv_port
    end

    def call(municipality_code:, surface_area:, municipality_name: nil)
      surface = surface_area.to_f
      return nil if surface <= 0

      sale   = @mitma_port.latest_price_for(municipality_code.to_s, municipality_name: municipality_name)
      rental = @serpavi_port.latest_price_for(municipality_code.to_s)
      return nil if sale.nil? && rental.nil?

      province_code = municipality_code.to_s[0, 2]
      ipv           = fetch_ipv_adjustment(province_code, sale)

      sale_mid, sale_min, sale_max     = compute_sale_prices(sale, surface, ipv)
      rental_mid, rental_min, rental_max = compute_rental_prices(rental, surface)

      Domain::PriceEstimate.new(
        sale_mid:            sale_mid,
        sale_min:            sale_min,
        sale_max:            sale_max,
        sale_source_year:    sale&.dig(:year),
        sale_source_quarter: sale&.dig(:quarter),
        rent_mid:            rental_mid,
        rent_min:            rental_min,
        rent_max:            rental_max,
        rent_source_year:    rental&.dig(:year),
        surface_area:        surface.to_i,
        municipality_name:   sale&.dig(:municipality_name) || rental&.dig(:municipality_name),
        ipv_adjustment_pct:  ipv ? ((ipv[:factor] - 1) * 100).round(1) : nil,
        ipv_quarter:         ipv&.dig(:quarter)
      )
    end

    private

    def compute_sale_prices(sale, surface, ipv)
      return [ nil, nil, nil ] unless sale

      ipv_factor = ipv ? ipv[:factor] : 1.0

      mid = (surface * sale[:price_per_sqm].to_f * ipv_factor).round

      # Use new/old housing appraisal spread when both are available.
      if sale[:price_new].present? && sale[:price_old].present?
        min_price = [ sale[:price_old].to_f, sale[:price_new].to_f ].min * ipv_factor
        max_price = [ sale[:price_old].to_f, sale[:price_new].to_f ].max * ipv_factor
        min = (surface * min_price).round
        max = (surface * max_price).round
      else
        min = apply_margin(mid, :low)
        max = apply_margin(mid, :high)
      end

      [ mid, min, max ]
    end

    def compute_rental_prices(rental, surface)
      return [ nil, nil, nil ] unless rental

      mid = (surface * rental[:price_per_sqm].to_f).round

      if rental[:price_p25].present? && rental[:price_p75].present?
        min = (surface * rental[:price_p25].to_f).round
        max = (surface * rental[:price_p75].to_f).round
      else
        min = apply_margin(mid, :low)
        max = apply_margin(mid, :high)
      end

      [ mid, min, max ]
    end

    def fetch_ipv_adjustment(province_code, sale)
      return nil unless @ipv_port && sale

      ccaa = Domain::CcaaProvinceMapping.ccaa_for(province_code)
      return nil unless ccaa

      @ipv_port.adjustment_factor(
        ccaa_name:    ccaa,
        base_year:    sale[:year],
        base_quarter: sale[:quarter]
      )
    end

    def apply_margin(value, direction)
      return nil unless value
      factor = direction == :low ? (1 - FALLBACK_MARGIN_PERCENT / 100.0) : (1 + FALLBACK_MARGIN_PERCENT / 100.0)
      (value * factor).round
    end
  end
end
