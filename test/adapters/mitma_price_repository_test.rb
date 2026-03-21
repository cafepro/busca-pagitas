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

  test "latest_price_for returns nil when mitma_prices table is missing" do
    fake = Object.new
    def fake.order(*) = self
    def fake.pick(*) = raise ActiveRecord::StatementInvalid, "Could not find table 'mitma_prices'"

    MitmaPrice.stub(:where, fake) do
      assert_nil @repo.latest_price_for("28079")
    end
  end

  test "price_history_for returns empty array when mitma_prices table is missing" do
    fake = Object.new
    def fake.order(*) = self
    def fake.pluck(*) = raise ActiveRecord::StatementInvalid, "Could not find table 'mitma_prices'"

    MitmaPrice.stub(:where, fake) do
      assert_equal [], @repo.price_history_for("28079")
    end
  end

  test "re-raises StatementInvalid when error is not about mitma_prices" do
    fake = Object.new
    def fake.order(*) = self
    def fake.pick(*) = raise ActiveRecord::StatementInvalid, "syntax error near \"FROM\""

    MitmaPrice.stub(:where, fake) do
      assert_raises(ActiveRecord::StatementInvalid) { @repo.latest_price_for("28079") }
    end
  end

  test "price_history_for prefers price_old over price_per_sqm when present" do
    MitmaPrice.create!(province_code: "28", municipality_code: "28079",
                       municipality_name: "MADRID", year: 2024, quarter: 1,
                       price_per_sqm: 3000.0, price_old: 2500.0, price_new: 3200.0)

    hist = @repo.price_history_for("28079")
    assert_equal 1, hist.size
    assert_equal 2024, hist.first[:year]
    assert_equal 1, hist.first[:quarter]
    assert_equal 2500.0, hist.first[:price_per_sqm]
  end

  test "price_history_for falls back to price_per_sqm when price_old is nil" do
    MitmaPrice.create!(province_code: "28", municipality_code: "28079",
                       municipality_name: "MADRID", year: 2024, quarter: 1,
                       price_per_sqm: 3000.0, price_old: nil, price_new: nil)

    hist = @repo.price_history_for("28079")
    assert_equal 3000.0, hist.first[:price_per_sqm]
  end

  test "latest_price_for falls back to province and normalized municipality name" do
    # DB allows null INE code for name-only MITMA rows; model validations still require a value for create!.
    row = MitmaPrice.new(province_code: "33", municipality_code: nil,
                         municipality_name: "GIJÓN", year: 2024, quarter: 3,
                         price_per_sqm: 2100.0, price_old: 1900.0)
    row.save(validate: false)

    result = @repo.latest_price_for("33024", municipality_name: "Gijon")
    assert_not_nil result
    assert_equal 1900.0, result[:price_old].to_f
    assert_equal "GIJÓN", result[:municipality_name]
  end
end
