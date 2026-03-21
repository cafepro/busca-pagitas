Rails.application.routes.draw do
  get "up" => "rails/health#show", as: :rails_health_check

  root "searches#index"

  get  "municipalities",       to: "searches#municipalities"
  get  "street_suggestions",  to: "searches#street_suggestions"
  post "search",            to: "searches#search",    as: :search
  post "search_rc",         to: "searches#search_rc", as: :search_rc
  get  "results",           to: "searches#results",  as: :search_results
  get  "property/:id",      to: "searches#show",          as: :property
  get  "subsidy/:num_conv", to: "searches#subsidy_detail", as: :subsidy_detail
end
