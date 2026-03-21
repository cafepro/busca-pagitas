class MitmaPrice < ApplicationRecord
  validates :province_code, :municipality_code, :municipality_name, :year, :quarter, presence: true
  validates :price_per_sqm, numericality: { greater_than: 0 }, allow_nil: true
end
