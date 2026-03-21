module UseCases
  # Retrieves full non-protected cadastral data for a known RC.
  # Returns a Domain::Property object.
  # Raises UseCases::PropertyNotFoundError if the RC cannot be resolved.
  class GetPropertyDetails
    def initialize(catastro_port:)
      @catastro_port = catastro_port
    end

    def call(rc:, provincia:, municipio:)
      result = @catastro_port.property_details(rc: rc, provincia: provincia, municipio: municipio)

      raise PropertyNotFoundError, result[:error] if result.is_a?(Hash) && result[:error]

      result
    end
  end

  class PropertyNotFoundError < StandardError; end
end
