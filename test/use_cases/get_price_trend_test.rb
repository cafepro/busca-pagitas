# frozen_string_literal: true

require "test_helper"

class UseCases::GetPriceTrendTest < ActiveSupport::TestCase
  class FakeMitma
    def initialize(rows) = @rows = rows
    def price_history_for(_code, municipality_name: nil) = @rows
  end

  class FakeSerpavi
    def initialize(rows) = @rows = rows
    def price_history_for(_code) = @rows
  end

  def use_case(mitma_rows:, serpavi_rows:)
    UseCases::GetPriceTrend.new(
      mitma_port:   FakeMitma.new(mitma_rows),
      serpavi_port: FakeSerpavi.new(serpavi_rows)
    )
  end

  test "returns nil when both series are empty" do
    uc = use_case(mitma_rows: [], serpavi_rows: [])
    assert_nil uc.call(municipality_code: "28079")
  end

  test "returns nil when all points are older than YEARS_TO_SHOW" do
    old_year = Date.today.year - UseCases::GetPriceTrend::YEARS_TO_SHOW - 1
    mitma  = [ { year: old_year, quarter: 4, price_per_sqm: 1000.0 } ]
    serpavi = [ { year: old_year, price_per_sqm: 5.0 } ]
    assert_nil use_case(mitma_rows: mitma, serpavi_rows: serpavi).call(municipality_code: "28079")
  end

  test "builds sale labels as year and quarter" do
    y = Date.today.year
    mitma = [ { year: y, quarter: 2, price_per_sqm: 2000.0 } ]
    out = use_case(mitma_rows: mitma, serpavi_rows: []).call(municipality_code: "28079")
    assert_equal "#{y} T2", out[:sale].first[:label]
    assert_equal 2000.0, out[:sale].first[:price_per_sqm]
    assert_equal [], out[:rent]
  end

  test "builds rent labels as year string" do
    y = Date.today.year
    serpavi = [ { year: y, price_per_sqm: 9.5 } ]
    out = use_case(mitma_rows: [], serpavi_rows: serpavi).call(municipality_code: "33024")
    assert_equal y.to_s, out[:rent].first[:label]
    assert_equal 9.5, out[:rent].first[:price_per_sqm]
    assert_equal [], out[:sale]
  end

  test "forwards municipality_name to MITMA port" do
    spy = Object.new
    received = []
    spy.define_singleton_method(:price_history_for) do |code, municipality_name: nil|
      received << [ code, municipality_name ]
      []
    end
    serpavi = [ { year: Date.today.year, price_per_sqm: 1.0 } ]
    uc = UseCases::GetPriceTrend.new(mitma_port: spy, serpavi_port: FakeSerpavi.new(serpavi))
    uc.call(municipality_code: "28079", municipality_name: "MADRID")
    assert_equal [ [ "28079", "MADRID" ] ], received
  end
end
