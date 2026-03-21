class ChangeMitmaPricesForNameLookup < ActiveRecord::Migration[8.0]
  def change
    # MITMA source files do not carry INE municipality codes,
    # so we look up prices by (province_code, municipality_name, year, quarter).
    remove_index :mitma_prices, name: "index_mitma_prices_on_municipality_code_and_year_and_quarter"
    change_column_null :mitma_prices, :municipality_code, true

    add_index :mitma_prices,
      %i[province_code municipality_name year quarter],
      unique: true,
      name: "index_mitma_prices_on_province_name_year_quarter"
  end
end
