require "test_helper"

class UseCases::EstimatePropertyPriceTest < ActiveSupport::TestCase
  FALLBACK_MARGIN = UseCases::EstimatePropertyPrice::FALLBACK_MARGIN_PERCENT / 100.0

  # MITMA data with new/old housing prices for a realistic spread
  def mitma_data(price: 2000.0, price_new: 2400.0, price_old: 1800.0)
    { price_per_sqm: price, price_new: price_new, price_old: price_old,
      year: 2024, quarter: 2, municipality_name: "MADRID" }
  end

  # MITMA data without new/old breakdown (fallback margin path)
  def mitma_data_no_spread
    { price_per_sqm: 2000.0, price_new: nil, price_old: nil,
      year: 2024, quarter: 2, municipality_name: "MADRID" }
  end

  # SERPAVI data with P25/P75 percentiles
  def serpavi_data(price: 10.0, p25: 7.5, p75: 13.0)
    { price_per_sqm: price, price_p25: p25, price_p75: p75,
      year: 2023, municipality_name: "MADRID" }
  end

  # SERPAVI data without percentiles (fallback margin path)
  def serpavi_data_no_percentiles
    { price_per_sqm: 10.0, price_p25: nil, price_p75: nil,
      year: 2023, municipality_name: "MADRID" }
  end

  class FakeRepo
    def initialize(data) = @data = data
    def latest_price_for(*_args, **_kwargs) = @data
  end

  # Records arguments passed to #latest_price_for (MITMA port).
  class SpyMitmaRepo < FakeRepo
    attr_reader :calls

    def initialize(data)
      super(data)
      @calls = []
    end

    def latest_price_for(code, municipality_name: nil)
      @calls << { code: code, municipality_name: municipality_name }
      @data
    end
  end

  class FakeIpvPort
    def initialize(result) = @result = result
    def adjustment_factor(**) = @result
  end

  def use_case(mitma: mitma_data, serpavi: serpavi_data, ipv_port: nil)
    UseCases::EstimatePropertyPrice.new(
      mitma_port:   FakeRepo.new(mitma),
      serpavi_port: FakeRepo.new(serpavi),
      ipv_port:     ipv_port
    )
  end

  # ── Basic guards ──────────────────────────────────────────────────────────

  test "returns nil when surface_area is zero" do
    assert_nil use_case.call(municipality_code: "28079", surface_area: 0)
  end

  test "returns nil when surface_area is negative" do
    assert_nil use_case.call(municipality_code: "28079", surface_area: -10)
  end

  test "returns nil when both repositories have no data" do
    uc = UseCases::EstimatePropertyPrice.new(
      mitma_port: FakeRepo.new(nil), serpavi_port: FakeRepo.new(nil)
    )
    assert_nil uc.call(municipality_code: "28079", surface_area: 80)
  end

  test "returns Domain::PriceEstimate" do
    assert_instance_of Domain::PriceEstimate, use_case.call(municipality_code: "28079", surface_area: 80)
  end

  # ── Mid prices ────────────────────────────────────────────────────────────

  test "calculates sale_mid as surface × price_old when used-housing price is present" do
    est = use_case.call(municipality_code: "28079", surface_area: 80)
    assert_equal (80 * 1800.0).round, est.sale_mid
  end

  test "calculates sale_mid from price_per_sqm when price_old is absent" do
    est = use_case(mitma: mitma_data_no_spread).call(municipality_code: "28079", surface_area: 80)
    assert_equal (80 * 2000.0).round, est.sale_mid
  end

  test "calculates rent_mid as surface × price_per_sqm" do
    est = use_case.call(municipality_code: "28079", surface_area: 80)
    assert_equal (80 * 10.0).round, est.rent_mid
  end

  # ── Sale min/max: margin applied to IPV-adjusted sale_mid (used-housing base) ─

  test "sale_min is sale_mid minus fallback margin percent" do
    est = use_case.call(municipality_code: "28079", surface_area: 80)
    mid = (80 * 1800.0).round
    assert_equal (mid * (1 - FALLBACK_MARGIN)).round, est.sale_min
  end

  test "sale_max is sale_mid plus fallback margin percent" do
    est = use_case.call(municipality_code: "28079", surface_area: 80)
    mid = (80 * 1800.0).round
    assert_equal (mid * (1 + FALLBACK_MARGIN)).round, est.sale_max
  end

  test "sale range falls back to margin when new/old prices are missing" do
    est = use_case(mitma: mitma_data_no_spread).call(municipality_code: "28079", surface_area: 80)
    mid = (80 * 2000.0).round
    assert_equal (mid * (1 - FALLBACK_MARGIN)).round, est.sale_min
    assert_equal (mid * (1 + FALLBACK_MARGIN)).round, est.sale_max
  end

  # ── Real spread: SERPAVI P25/P75 percentiles ─────────────────────────────

  test "rent_min uses SERPAVI P25 percentile" do
    est = use_case.call(municipality_code: "28079", surface_area: 80)
    assert_equal (80 * 7.5).round, est.rent_min
  end

  test "rent_max uses SERPAVI P75 percentile" do
    est = use_case.call(municipality_code: "28079", surface_area: 80)
    assert_equal (80 * 13.0).round, est.rent_max
  end

  test "rent range falls back to margin when percentiles are missing" do
    est = use_case(serpavi: serpavi_data_no_percentiles).call(municipality_code: "28079", surface_area: 80)
    mid = (80 * 10.0).round
    assert_equal (mid * (1 - FALLBACK_MARGIN)).round, est.rent_min
    assert_equal (mid * (1 + FALLBACK_MARGIN)).round, est.rent_max
  end

  # ── Partial data ──────────────────────────────────────────────────────────

  test "works with only MITMA data available" do
    uc = UseCases::EstimatePropertyPrice.new(
      mitma_port: FakeRepo.new(mitma_data), serpavi_port: FakeRepo.new(nil)
    )
    est = uc.call(municipality_code: "28079", surface_area: 80)
    assert_not_nil est.sale_mid
    assert_nil     est.rent_mid
  end

  test "works with only SERPAVI data available" do
    uc = UseCases::EstimatePropertyPrice.new(
      mitma_port: FakeRepo.new(nil), serpavi_port: FakeRepo.new(serpavi_data)
    )
    est = uc.call(municipality_code: "28079", surface_area: 80)
    assert_nil     est.sale_mid
    assert_not_nil est.rent_mid
  end

  test "populates source year and quarter" do
    est = use_case.call(municipality_code: "28079", surface_area: 80)
    assert_equal 2024, est.sale_source_year
    assert_equal 2,    est.sale_source_quarter
    assert_equal 2023, est.rent_source_year
  end

  # ── IPV adjustment ────────────────────────────────────────────────────────

  test "applies IPV factor to sale_mid (on used-housing base price)" do
    ipv = FakeIpvPort.new({ factor: 1.10, quarter: "T3 2025" })
    est = use_case(ipv_port: ipv).call(municipality_code: "28079", surface_area: 80)
    mid = (80 * 1800.0 * 1.10).round
    assert_equal mid, est.sale_mid
  end

  test "applies IPV to sale_mid then margin to sale_min and sale_max" do
    ipv = FakeIpvPort.new({ factor: 1.10, quarter: "T3 2025" })
    est = use_case(ipv_port: ipv).call(municipality_code: "28079", surface_area: 80)
    mid = (80 * 1800.0 * 1.10).round
    assert_equal (mid * (1 - FALLBACK_MARGIN)).round, est.sale_min
    assert_equal (mid * (1 + FALLBACK_MARGIN)).round, est.sale_max
  end

  test "does not apply IPV to rent prices" do
    ipv = FakeIpvPort.new({ factor: 1.10, quarter: "T3 2025" })
    est = use_case(ipv_port: ipv).call(municipality_code: "28079", surface_area: 80)
    assert_equal (80 * 10.0).round, est.rent_mid
    assert_equal (80 * 7.5).round,  est.rent_min
    assert_equal (80 * 13.0).round, est.rent_max
  end

  test "populates ipv_adjustment_pct and ipv_quarter" do
    ipv = FakeIpvPort.new({ factor: 1.052, quarter: "T3 2025" })
    est = use_case(ipv_port: ipv).call(municipality_code: "28079", surface_area: 80)
    assert_in_delta 5.2, est.ipv_adjustment_pct, 0.1
    assert_equal "T3 2025", est.ipv_quarter
  end

  test "shows negative IPV pct when prices have fallen" do
    ipv = FakeIpvPort.new({ factor: 0.95, quarter: "T2 2025" })
    est = use_case(ipv_port: ipv).call(municipality_code: "28079", surface_area: 80)
    assert est.ipv_adjustment_pct < 0
  end

  test "gracefully ignores IPV when port returns nil" do
    ipv = FakeIpvPort.new(nil)
    est = use_case(ipv_port: ipv).call(municipality_code: "28079", surface_area: 80)
    assert_equal (80 * 1800.0).round, est.sale_mid
    assert_nil est.ipv_adjustment_pct
  end

  test "skips IPV when province code has no CCAA mapping" do
    called = false
    ipv = Object.new
    ipv.define_singleton_method(:adjustment_factor) do |**|
      called = true
      { factor: 2.0, quarter: "T1 2099" }
    end
    est = UseCases::EstimatePropertyPrice.new(
      mitma_port: FakeRepo.new(mitma_data),
      serpavi_port: FakeRepo.new(serpavi_data),
      ipv_port: ipv
    ).call(municipality_code: "99999", surface_area: 80)

    assert_equal false, called
    assert_equal (80 * 1800.0).round, est.sale_mid
    assert_nil est.ipv_adjustment_pct
  end

  test "coerces string surface_area to numeric" do
    est = use_case.call(municipality_code: "28079", surface_area: "80")
    assert_equal (80 * 1800.0).round, est.sale_mid
  end

  test "forwards municipality_name to MITMA repository" do
    spy = SpyMitmaRepo.new(mitma_data)
    uc = UseCases::EstimatePropertyPrice.new(
      mitma_port: spy,
      serpavi_port: FakeRepo.new(serpavi_data)
    )
    uc.call(municipality_code: "28079", surface_area: 80, municipality_name: "MADRID CIUDAD")
    assert_equal 1, spy.calls.size
    assert_equal "28079", spy.calls.first[:code]
    assert_equal "MADRID CIUDAD", spy.calls.first[:municipality_name]
  end

  test "rent range falls back to margin when only P25 is present" do
    partial = { price_per_sqm: 10.0, price_p25: 7.5, price_p75: nil,
                year: 2023, municipality_name: "MADRID" }
    est = use_case(serpavi: partial).call(municipality_code: "28079", surface_area: 80)
    mid = (80 * 10.0).round
    assert_equal (mid * (1 - FALLBACK_MARGIN)).round, est.rent_min
    assert_equal (mid * (1 + FALLBACK_MARGIN)).round, est.rent_max
  end

  test "rent range falls back to margin when only P75 is present" do
    partial = { price_per_sqm: 10.0, price_p25: nil, price_p75: 13.0,
                year: 2023, municipality_name: "MADRID" }
    est = use_case(serpavi: partial).call(municipality_code: "28079", surface_area: 80)
    mid = (80 * 10.0).round
    assert_equal (mid * (1 - FALLBACK_MARGIN)).round, est.rent_min
    assert_equal (mid * (1 + FALLBACK_MARGIN)).round, est.rent_max
  end

  test "ipv_adjustment_pct is nil when no ipv_port provided" do
    est = use_case.call(municipality_code: "28079", surface_area: 80)
    assert_nil est.ipv_adjustment_pct
    assert_nil est.ipv_quarter
  end
end
