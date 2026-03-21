# frozen_string_literal: true

# Solid Queue / Solid Cache / Solid Cable usan SQLite propios (database.yml) con
# db/*_schema.rb en lugar de db/*_migrate/. `db:prepare` solo migra `db/migrate`.
#
# Usamos DatabaseTasks.with_temporary_connection (Rails 8) en lugar de
# `connected_to(database: …)` (ya no existe) y en lugar de `db:schema:load:queue`
# (dependencias frágiles con test:purge).
namespace :db do
  desc "Carga queue/cache/cable schema en sus SQLite si aún no existen las tablas (p. ej. Docker/Kamal)"
  task ensure_solid_schemas: :environment do
    tasks = ActiveRecord::Tasks::DatabaseTasks

    [
      { name: "queue", schema: "queue_schema.rb", check_table: "solid_queue_jobs" },
      { name: "cache", schema: "cache_schema.rb", check_table: "solid_cache_entries" },
      { name: "cable", schema: "cable_schema.rb", check_table: "solid_cable_messages" }
    ].each do |defn|
      db_config = ActiveRecord::Base.configurations.configs_for(env_name: Rails.env, name: defn[:name])
      next unless db_config

      path = Rails.root.join("db", defn[:schema])
      raise "Falta #{path}" unless path.file?

      tasks.with_temporary_connection(db_config) do |conn|
        next if conn.table_exists?(defn[:check_table])

        tasks.load_schema(db_config, :ruby, path.to_s)
        $stdout.puts "[db:ensure_solid_schemas] Cargado #{defn[:schema]} → #{defn[:name]}"
      end
    end
  end
end
