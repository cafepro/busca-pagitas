# frozen_string_literal: true

# Solid Queue / Solid Cache / Solid Cable use separate SQLite files (database.yml) with
# db/*_schema.rb instead of db/*_migrate/. `db:prepare` only runs `db/migrate`.
#
# Uses DatabaseTasks.with_temporary_connection (Rails 8) instead of
# `connected_to(database: …)` (removed) and instead of `db:schema:load:queue`
# (fragile dependencies with test:purge).
namespace :db do
  desc "Load queue/cache/cable schema into their SQLite DBs if core tables are missing (e.g. Docker/Kamal)"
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
      raise "Missing schema file: #{path}" unless path.file?

      tasks.with_temporary_connection(db_config) do |conn|
        next if conn.table_exists?(defn[:check_table])

        tasks.load_schema(db_config, :ruby, path.to_s)
        $stdout.puts "[db:ensure_solid_schemas] Loaded #{defn[:schema]} → #{defn[:name]}"
      end
    end
  end
end
