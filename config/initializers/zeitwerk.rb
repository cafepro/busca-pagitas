# Hexagonal architecture namespace configuration.
# Each of these directories is added to Zeitwerk with an explicit namespace module,
# so that app/domain/property.rb defines Domain::Property (not just Property),
# app/use_cases/search_properties.rb defines UseCases::SearchProperties, etc.

module Domain; end
module UseCases; end
module Adapters; end

Rails.autoloaders.main.push_dir(Rails.root.join("app/domain"),    namespace: Domain)
Rails.autoloaders.main.push_dir(Rails.root.join("app/use_cases"), namespace: UseCases)
Rails.autoloaders.main.push_dir(Rails.root.join("app/adapters"),  namespace: Adapters)
