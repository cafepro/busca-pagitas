module Adapters
  # Fetches the Spanish INE housing price index (IPV; INE table 76201).
  # https://servicios.ine.es/wstempus/js/ES/DATOS_TABLA/76201
  #
  # The IPV is a quarterly index (base 2015 = 100) published by INE for each
  # autonomous community (CCAA). We use it to adjust MITMA/SERPAVI base prices
  # forward to the current quarter, reflecting recent market trends.
  #
  # Data is cached in Rails.cache for 12 hours — the INE API updates quarterly.
  class IneIpvAdapter
    INE_TABLE_URL = "https://servicios.ine.es/wstempus/js/ES/DATOS_TABLA/76201"
    CACHE_KEY     = "ine_ipv_data_v1"
    CACHE_TTL     = 12.hours

    def initialize(http_client: nil)
      @conn = http_client || Faraday.new { |f| f.options.timeout = 10 }
    end

    # Returns the ratio (current_index / base_index) for a CCAA.
    # base_year and base_quarter identify the quarter of the MITMA/SERPAVI data.
    # Returns nil if data cannot be fetched or the base quarter is not found.
    def adjustment_factor(ccaa_name:, base_year:, base_quarter:)
      series = fetch_index_series(ccaa_name)
      return nil if series.nil? || series.empty?

      base    = series.find { |d| d[:year] == base_year && d[:quarter] == base_quarter }
      current = series.max_by { |d| [ d[:year], d[:quarter] ] }

      return nil if base.nil? || current.nil? || base[:index].to_f.zero?
      return nil if base == current  # no adjustment needed

      {
        factor:  (current[:index].to_f / base[:index].to_f).round(6),
        quarter: "T#{current[:quarter]} #{current[:year]}"
      }
    rescue StandardError
      nil
    end

    private

    def fetch_index_series(ccaa_name)
      all_series = fetch_all_ccaa_data
      all_series&.dig(ccaa_name)
    end

    # Fetches and caches all CCAA series whose INE label matches /General\. Índice/.
    # Returns Hash: { ccaa_name => [{year:, quarter:, index:}, ...] }
    def fetch_all_ccaa_data
      Rails.cache.fetch(CACHE_KEY, expires_in: CACHE_TTL) do
        response = @conn.get("#{INE_TABLE_URL}?nult=20")
        return nil unless response.success?

        raw = JSON.parse(response.body)
        parse_index_series(raw)
      end
    rescue StandardError
      nil
    end

    def parse_index_series(raw)
      raw.each_with_object({}) do |series, acc|
        name = series["Nombre"].to_s
        next unless name.match?(/General\. Índice/)

        ccaa = name.split(".").first.strip
        data = series["Data"].filter_map { |d| parse_data_point(d) }

        acc[ccaa] = data.sort_by { |d| [ d[:year], d[:quarter] ] } if data.any?
      end
    end

    def parse_data_point(d)
      return nil if d["Secreto"]
      return nil if d["Valor"].nil?

      date    = Time.at(d["Fecha"] / 1000.0).utc
      quarter = (date.month / 3.0).ceil

      { year: date.year, quarter: quarter, index: d["Valor"].to_f }
    end
  end
end
