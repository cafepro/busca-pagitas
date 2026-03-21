require "test_helper"

class UseCases::SearchPropertiesTest < ActiveSupport::TestCase
  # Minimal stub of the Catastro port that records what calle it received
  class FakeCatastroPort
    attr_reader :last_call

    def initialize(response)
      @response = response
    end

    def search_by_address(**args)
      @last_call = args
      @response
    end
  end

  def make_property(rc: "RC001")
    Domain::Property.new(
      rc: rc, address: "CL TEST, nº 1", floor: nil, door: nil, staircase: nil,
      use: "Residencial", surface_area: 80, construction_year: 2000,
      building_type: nil, postal_code: nil,
      municipality: "MADRID", province: "MADRID",
      reference_value_url: "https://example.com",
      catastro_url: nil
    )
  end

  test "returns properties from the catastro port" do
    props = [ make_property ]
    port  = FakeCatastroPort.new({ properties: props })
    use_case = UseCases::SearchProperties.new(catastro_port: port)

    result = use_case.call(provincia: "MADRID", municipio: "MADRID", tipo_via: "CL", calle: "Gran Via", numero: "1")
    assert_equal props, result
  end

  test "strips 'Calle' prefix from street name before calling port" do
    port = FakeCatastroPort.new({ properties: [ make_property ] })
    UseCases::SearchProperties.new(catastro_port: port).call(
      provincia: "MADRID", municipio: "MADRID", tipo_via: "CL", calle: "Calle Quevedo", numero: "2"
    )
    assert_equal "Quevedo", port.last_call[:calle]
  end

  test "strips 'Avenida' prefix from street name" do
    port = FakeCatastroPort.new({ properties: [ make_property ] })
    UseCases::SearchProperties.new(catastro_port: port).call(
      provincia: "MADRID", municipio: "MADRID", tipo_via: "AV", calle: "Avenida Gran Via", numero: "1"
    )
    assert_equal "Gran Via", port.last_call[:calle]
  end

  test "strips abbreviated prefix 'cl.' case-insensitively" do
    port = FakeCatastroPort.new({ properties: [ make_property ] })
    UseCases::SearchProperties.new(catastro_port: port).call(
      provincia: "MADRID", municipio: "MADRID", tipo_via: "CL", calle: "CL. Quevedo", numero: "2"
    )
    assert_equal "Quevedo", port.last_call[:calle]
  end

  test "leaves street name unchanged when no prefix present" do
    port = FakeCatastroPort.new({ properties: [ make_property ] })
    UseCases::SearchProperties.new(catastro_port: port).call(
      provincia: "ASTURIAS", municipio: "GIJON", tipo_via: "CL", calle: "Quevedo", numero: "70"
    )
    assert_equal "Quevedo", port.last_call[:calle]
  end

  test "raises CatastroError when port returns an error" do
    port = FakeCatastroPort.new({ error: "Dirección no encontrada" })
    use_case = UseCases::SearchProperties.new(catastro_port: port)

    error = assert_raises(UseCases::CatastroError) do
      use_case.call(provincia: "MADRID", municipio: "MADRID", tipo_via: "CL", calle: "X", numero: "1")
    end
    assert_equal "Dirección no encontrada", error.message
  end
end
