class CreateMitmaPrices < ActiveRecord::Migration[8.0]
  def change
    create_table :mitma_prices do |t|
      t.string :province_code, null: false
      t.string :municipality_code, null: false
      t.string :municipality_name, null: false
      t.integer :year, null: false
      t.integer :quarter, null: false
      t.decimal :price_per_sqm, precision: 10, scale: 2
      t.integer :transaction_count

      t.timestamps
    end

    add_index :mitma_prices, [ :municipality_code, :year, :quarter ]
  end
end
