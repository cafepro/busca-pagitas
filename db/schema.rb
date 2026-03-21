# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[8.0].define(version: 2026_03_17_230753) do
  create_table "mitma_prices", force: :cascade do |t|
    t.string "province_code", null: false
    t.string "municipality_code"
    t.string "municipality_name", null: false
    t.integer "year", null: false
    t.integer "quarter", null: false
    t.decimal "price_per_sqm", precision: 10, scale: 2
    t.integer "transaction_count"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.decimal "price_new", precision: 10, scale: 2
    t.decimal "price_old", precision: 10, scale: 2
    t.index ["province_code", "municipality_name", "year", "quarter"], name: "index_mitma_prices_on_province_name_year_quarter", unique: true
  end

  create_table "serpavi_prices", force: :cascade do |t|
    t.string "province_code", null: false
    t.string "municipality_code", null: false
    t.string "municipality_name", null: false
    t.integer "year", null: false
    t.decimal "price_per_sqm", precision: 10, scale: 2
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.decimal "price_p25", precision: 10, scale: 2
    t.decimal "price_p75", precision: 10, scale: 2
    t.index ["municipality_code", "year"], name: "index_serpavi_prices_on_municipality_code_and_year", unique: true
  end
end
