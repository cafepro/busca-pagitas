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

  test "price_history_for returns yearly series ordered by year" do
    SerpaviPrice.create!(province_code: "33", municipality_code: "33024",
                         municipality_name: "GIJON", year: 2021, price_per_sqm: 7.0)
    SerpaviPrice.create!(province_code: "33", municipality_code: "33024",
                         municipality_name: "GIJON", year: 2023, price_per_sqm: 8.5)

    hist = @repo.price_history_for("33024")
    assert_equal [ 2021, 2023 ], hist.pluck(:year)
    assert_equal [ 7.0, 8.5 ], hist.pluck(:price_per_sqm)
  end

  test "price_history_for skips rows with nil price_per_sqm" do
    SerpaviPrice.create!(province_code: "33", municipality_code: "33024",
                         municipality_name: "GIJON", year: 2022, price_per_sqm: nil)
    SerpaviPrice.create!(province_code: "33", municipality_code: "33024",
                         municipality_name: "GIJON", year: 2023, price_per_sqm: 8.0)

    hist = @repo.price_history_for("33024")
    assert_equal [ 2023 ], hist.pluck(:year)
  end

  test "latest_price_for returns nil when serpavi_prices table is missing" do
    fake = Object.new
    def fake.order(*) = self
    def fake.pick(*) = raise ActiveRecord::StatementInvalid, "Could not find table 'serpavi_prices'"

    SerpaviPrice.stub(:where, fake) do
      assert_nil @repo.latest_price_for("33024")
    end
  end

  test "price_history_for returns empty array when serpavi_prices table is missing" do
    tail = Object.new
    def tail.order(*) = self
    def tail.pluck(*) = raise ActiveRecord::StatementInvalid, "Could not find table 'serpavi_prices'"

    where_chain = Object.new
    def where_chain.not(*_a, **_k) = @tail
    where_chain.instance_variable_set(:@tail, tail)

    root = Object.new
    def root.where(*_a, **_k) = @where_chain
    root.instance_variable_set(:@where_chain, where_chain)

    SerpaviPrice.stub(:where, root) do
      assert_equal [], @repo.price_history_for("33024")
    end
  end

  test "re-raises StatementInvalid when error is not about serpavi_prices" do
    fake = Object.new
    def fake.order(*) = self
    def fake.pick(*) = raise ActiveRecord::StatementInvalid, "near \"FROM\": syntax error"

    SerpaviPrice.stub(:where, fake) do
      assert_raises(ActiveRecord::StatementInvalid) { @repo.latest_price_for("33024") }
    end
  end
end
