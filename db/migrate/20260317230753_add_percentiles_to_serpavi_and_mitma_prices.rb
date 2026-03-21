class AddPercentilesToSerpaviAndMitmaPrices < ActiveRecord::Migration[8.0]
  def change
    # SERPAVI: P25 and P75 of rent €/m²/month for the municipality
    add_column :serpavi_prices, :price_p25, :decimal, precision: 10, scale: 2
    add_column :serpavi_prices, :price_p75, :decimal, precision: 10, scale: 2

    # MITMA: separate appraisal values for new (≤5 years) and old (>5 years) housing.
    # new > old in most markets; together they give a natural price spread.
    add_column :mitma_prices, :price_new, :decimal, precision: 10, scale: 2
    add_column :mitma_prices, :price_old, :decimal, precision: 10, scale: 2
  end
end
