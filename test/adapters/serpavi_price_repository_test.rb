require "test_helper"

class Adapters::SerpaviPriceRepositoryTest < ActiveSupport::TestCase
  setup do
    SerpaviPrice.delete_all
    @repo = Adapters::SerpaviPriceRepository.new
  end

  test "returns nil when no data exists for municipality" do
    assert_nil @repo.latest_price_for("99999")
  end

  test "returns latest rental price for a known municipality code" do
    SerpaviPrice.create!(province_code: "33", municipality_code: "33024",
                         municipality_name: "GIJON", year: 2023, price_per_sqm: 8.5)

    result = @repo.latest_price_for("33024")
    assert_equal 8.5,    result[:price_per_sqm].to_f
    assert_equal 2023,   result[:year]
    assert_equal "GIJON", result[:municipality_name]
  end

  test "returns the most recent year when multiple records exist" do
    SerpaviPrice.create!(province_code: "33", municipality_code: "33024",
                         municipality_name: "GIJON", year: 2021, price_per_sqm: 7.0)
    SerpaviPrice.create!(province_code: "33", municipality_code: "33024",
                         municipality_name: "GIJON", year: 2023, price_per_sqm: 8.5)

    result = @repo.latest_price_for("33024")
    assert_equal 8.5, result[:price_per_sqm].to_f
    assert_equal 2023, result[:year]
  end
end
