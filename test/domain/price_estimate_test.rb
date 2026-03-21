require "test_helper"

class Domain::PriceEstimateTest < ActiveSupport::TestCase
  def valid_attrs
    {
      sale_mid: 200_000, sale_min: 150_000, sale_max: 250_000,
      sale_source_year: 2024, sale_source_quarter: 2,
      rent_mid: 800, rent_min: 600, rent_max: 1000,
      rent_source_year: 2023,
      surface_area: 80,
      municipality_name: "MADRID",
      ipv_adjustment_pct: 5.2,
      ipv_quarter: "T3 2025"
    }
  end

  test "creates a price estimate with all attributes" do
    est = Domain::PriceEstimate.new(**valid_attrs)
    assert_equal 200_000, est.sale_mid
    assert_equal 800,     est.rent_mid
    assert_equal 80,      est.surface_area
  end

  test "is immutable" do
    est = Domain::PriceEstimate.new(**valid_attrs)
    assert_raises(NoMethodError) { est.sale_mid = 999 }
  end

  test "allows nil sale or rent (only one source available)" do
    est = Domain::PriceEstimate.new(**valid_attrs.merge(sale_mid: nil, sale_min: nil, sale_max: nil, sale_source_year: nil, sale_source_quarter: nil))
    assert_nil est.sale_mid
    assert_equal 800, est.rent_mid
  end

  test "allows nil IPV fields when no adjustment is available" do
    est = Domain::PriceEstimate.new(**valid_attrs.merge(ipv_adjustment_pct: nil, ipv_quarter: nil))
    assert_nil est.ipv_adjustment_pct
    assert_nil est.ipv_quarter
  end
end
