module UseCases
  # Returns active housing/rehabilitation subsidies for a given province,
  # optionally narrowed to a specific municipality.
  # Always returns an array (empty on error — subsidies are non-critical).
  class FindSubsidies
    def initialize(bdns_port:)
      @bdns_port = bdns_port
    end

    def call(province_name:, municipality_name: nil)
      @bdns_port.subsidies_by_sector(
        province_name:     province_name,
        municipality_name: municipality_name
      )
    rescue StandardError
      []
    end
  end
end
