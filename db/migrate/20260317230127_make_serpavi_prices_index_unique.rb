class MakeSerpaviPricesIndexUnique < ActiveRecord::Migration[8.0]
  def change
    remove_index :serpavi_prices, name: "index_serpavi_prices_on_municipality_code_and_year"
    add_index :serpavi_prices, %i[municipality_code year], unique: true,
              name: "index_serpavi_prices_on_municipality_code_and_year"
  end
end
