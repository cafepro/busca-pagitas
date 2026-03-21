require "test_helper"

class Domain::PropertyTest < ActiveSupport::TestCase
  def valid_attrs
    {
      rc: "0847106VK4704F0001OE",
      address: "CL GRAN VIA, nº 1, MADRID",
      floor: "01", door: "DR", staircase: "1",
      use: "Residencial", surface_area: 85,
      construction_year: 1965, building_type: "5,000000",
      postal_code: "28013",
      municipality: "MADRID", province: "MADRID",
      reference_value_url: "https://www.sedecatastro.gob.es",
      catastro_url: "https://www1.sedecatastro.gob.es/CYCBienInmueble/OVCConCiud.aspx?RC=0847106VK4704F"
    }
  end

  test "creates a property with all attributes" do
    prop = Domain::Property.new(**valid_attrs)
    assert_equal "0847106VK4704F0001OE", prop.rc
    assert_equal 85, prop.surface_area
    assert_equal "Residencial", prop.use
    assert_equal 1965, prop.construction_year
  end

  test "is immutable — raises on attribute assignment" do
    prop = Domain::Property.new(**valid_attrs)
    assert_raises(NoMethodError) { prop.rc = "OTHER" }
  end

  test "two properties with identical attributes are equal" do
    a = Domain::Property.new(**valid_attrs)
    b = Domain::Property.new(**valid_attrs)
    assert_equal a, b
  end

  test "two properties with different RC are not equal" do
    a = Domain::Property.new(**valid_attrs)
    b = Domain::Property.new(**valid_attrs.merge(rc: "DIFFERENT_RC"))
    refute_equal a, b
  end

  test "allows nil optional fields" do
    prop = Domain::Property.new(**valid_attrs.merge(floor: nil, door: nil, use: nil))
    assert_nil prop.floor
    assert_nil prop.door
  end
end
