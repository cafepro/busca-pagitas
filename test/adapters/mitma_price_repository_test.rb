require "test_helper"

class Adapters::MitmaPriceRepositoryTest < ActiveSupport::TestCase
  setup do
    MitmaPrice.delete_all
    @repo = Adapters::MitmaPriceRepository.new
  end

  test "returns nil when no data exists for municipality" do
    assert_nil @repo.latest_price_for("99999")
  end

  test "returns latest price for a known municipality code" do
    MitmaPrice.create!(province_code: "28", municipality_code: "28079",
                       municipality_name: "MADRID", year: 2024, quarter: 2,
                       price_per_sqm: 3500.0)

    result = @repo.latest_price_for("28079")
    assert_equal 3500.0, result[:price_per_sqm].to_f
    assert_equal 2024,   result[:year]
    assert_equal 2,      result[:quarter]
    assert_equal "MADRID", result[:municipality_name]
  end

  test "returns the most recent quarter when multiple records exist" do
    MitmaPrice.create!(province_code: "28", municipality_code: "28079",
                       municipality_name: "MADRID", year: 2023, quarter: 4, price_per_sqm: 3200.0)
    MitmaPrice.create!(province_code: "28", municipality_code: "28079",
                       municipality_name: "MADRID", year: 2024, quarter: 2, price_per_sqm: 3500.0)

    result = @repo.latest_price_for("28079")
    assert_equal 3500.0, result[:price_per_sqm].to_f
    assert_equal 2024,   result[:year]
  end

  test "does not return data for a different municipality" do
    MitmaPrice.create!(province_code: "28", municipality_code: "28079",
                       municipality_name: "MADRID", year: 2024, quarter: 1, price_per_sqm: 3500.0)

    assert_nil @repo.latest_price_for("33024")
  end
end
