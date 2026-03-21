# Catastro Plus

A Ruby on Rails web application that aggregates Spanish government public data to give citizens a comprehensive overview of any property: cadastral details, estimated market prices, and available housing subsidies — all from a single search.

## Features

- **Search by address** — find all cadastral units at a given street and number, with client-side filtering by floor and door
- **Search by cadastral reference (RC)** — look up any property directly using its 20-character reference code
- **Cadastral data** — reference code, address, built surface area, primary use, construction year, staircase, postal code, and participation coefficient, sourced from the Catastro public API
- **Price estimates** — indicative sale and rental prices based on official MITMA and SERPAVI datasets, dynamically adjusted with the INE Housing Price Index (IPV)
- **Price trend charts** — historical sale and rental price evolution over the last 15 years, rendered with ApexCharts
- **Housing subsidies** — active grant calls from the BDNS (Base de Datos Nacional de Subvenciones) filtered by province and municipality, with lazy-loaded detail panels via Turbo Frames
- **Street name autocomplete** — powered by the Catastro `ObtenerCallejero` endpoint with server-side caching

## Architecture

The project follows a **hexagonal architecture** pattern:

```
app/
├── controllers/       # Thin Rails controllers (orchestration only)
├── domain/            # Immutable value objects (Property, Subsidy, PriceEstimate…)
├── use_cases/         # Application logic (SearchProperties, EstimatePropertyPrice…)
├── adapters/          # External API clients (CatastroApiAdapter, BdnsApiAdapter…)
├── models/            # ActiveRecord models for price data (MitmaPrice, SerpaviPrice)
└── javascript/
    └── controllers/   # Stimulus controllers (address-form, results-filter, clipboard…)
```

Business logic lives exclusively in use cases and adapters. Controllers and models are kept thin. All user-facing strings are centralised in `config/locales/es.yml`.

## Tech Stack

| Layer | Technology |
|---|---|
| Framework | Ruby on Rails 8 |
| Language | Ruby 3.3 |
| Database | SQLite (via Litestack) |
| Frontend | Hotwire (Turbo + Stimulus), Tailwind CSS v4 |
| HTTP client | Faraday |
| Charts | ApexCharts |
| Dropdowns | Tom Select |
| Pagination | Kaminari |
| Testing | Minitest + WebMock |
| Deployment | Kamal |

## Data Sources

| Data | Source |
|---|---|
| Cadastral properties | [Sede Electrónica del Catastro](https://www.catastro.hacienda.gob.es) — public JSON REST API |
| Sale prices | [MITMA](https://www.mitma.gob.es) — quarterly appraisal data imported from Excel |
| Rental reference prices | [SERPAVI](https://www.mivau.gob.es/vivienda/alquila-bien-es-tu-derecho/serpavi) — annual P25/P50/P75 data imported from Excel |
| Price index adjustment | [INE IPV](https://www.ine.es) — Housing Price Index via `servicios.ine.es/wstempus` |
| Subsidies | [BDNS](https://www.infosubvenciones.es) — public REST API |

## Requirements

- [rbenv](https://github.com/rbenv/rbenv) (recommended for Ruby version management)
- Ruby 3.3+ (see `.ruby-version`)
- SQLite 3

## Setup

### 1. Install Ruby with rbenv

```bash
# Install rbenv and ruby-build (macOS with Homebrew)
brew install rbenv ruby-build

# Initialise rbenv in the shell (also add to ~/.zshrc or ~/.bashrc)
eval "$(rbenv init -)"

# Install the Ruby version from the project
rbenv install
```

### 2. Install dependencies and prepare the database

```bash
bundle install

bin/rails db:migrate

# Import reference price data (downloads MITMA/SERPAVI Excel sources)
bin/rails price_data:import_all
```

### 3. Start the app

```bash
bin/dev
```

Open `http://localhost:3000`. `bin/dev` runs the Rails server, Tailwind watcher, and **`bin/jobs`** (Solid Queue) in parallel (see `Procfile.dev`). After pulling changes, run `bin/rails db:prepare` so the **development** `queue` SQLite exists.

## Running Tests

```bash
bin/rails test
```

## Deployment

The project is configured for deployment with [Kamal](https://kamal-deploy.org). Update `config/deploy.yml` with your server IP, registry credentials, and domain before deploying.

```bash
bin/kamal deploy
```

### 502 Bad Gateway after deploy

Common cause: **HTTP-only proxy** (`proxy.ssl: false`) while Rails had `force_ssl` enabled, so the app answered with redirects to `https://` and Kamal’s health checks failed. This project sets `RAILS_FORCE_SSL` / `RAILS_ASSUME_SSL` to `false` in `config/deploy.yml` for that setup. When you enable `ssl: true` and a real certificate, set both env vars to `true` (or remove the `false` entries and default them to `true` in `config/environments/production.rb`).

To debug: `bin/kamal app logs -n 200` and `bin/kamal details`.

If logs show **`Could not find table 'solid_queue_recurring_tasks'`** and Puma exits: `bin/docker-entrypoint` loads those schemas after `db:prepare` (with `DISABLE_DATABASE_ENVIRONMENT_CHECK=1`, required in production). `config/database.yml` must define **queue/cache/cable for `test`** too, or `db:schema:load:queue` fails with a `TypeError` (Rails runs `db:test:purge:queue` first).

Manual fix on the server:

`bin/kamal app exec -r web -- env DISABLE_DATABASE_ENVIRONMENT_CHECK=1 bin/rails db:schema:load:queue` (repeat for `cache` / `cable` if needed).

### Price data import (MITMA + SERPAVI)

The app uses **Solid Queue** (Rails 8 default, SQLite-backed) for background work — **no Sidekiq/Redis** required.

- **`price_data:import_all`** runs MITMA **synchronously**, then **enqueues** `ImportSerpaviJob` so SERPAVI is imported in **chunked jobs** (`ImportSerpaviChunkJob`) that chain until the spreadsheet is done. This avoids long `kamal app exec` sessions and spreads CPU/RAM over many short jobs.
- **`price_data:import_serpavi`** still runs a **full synchronous** SERPAVI import (useful locally or for debugging).
- **`price_data:enqueue_import_serpavi`** only enqueues `ImportSerpaviJob` (file must exist or download runs inside the job).

Workers: with **`SOLID_QUEUE_IN_PUMA=true`** (this project’s `deploy.yml`), Solid Queue runs inside the **web** container. For heavy loads you can run a dedicated process with **`bin/jobs`** instead.

Tune chunk size (municipality rows processed per job, default **35**):

```bash
bin/kamal app exec -r web -- env SERPAVI_IMPORT_MUNICIPALITIES_PER_JOB=25 bin/rails price_data:import_all
```

Tune SQLite upsert batch size inside each chunk (default **400**):

```bash
bin/kamal app exec -r web -- env PRICE_IMPORT_SERPAVI_BATCH=200 bin/rails price_data:enqueue_import_serpavi
```

Force **inline** SERPAVI after MITMA (old behaviour, one long process):

```bash
bin/kamal app exec -r web -- env PRICE_IMPORT_SYNC_SERPAVI=1 bin/rails price_data:import_all
```

**Re-running is safe:** importers use `upsert` / `upsert_all` with unique keys (MITMA: province + municipality name + year + quarter; SERPAVI: municipality code + year). Retries and overlapping runs **update** rows instead of duplicating them.

### Price import fails with Docker exit `137`

Exit code **137** (128 + 9) usually means the container was **SIGKILL**’d, often by the Linux **OOM killer** while loading the large MITMA `.xls` in memory (Roo).

Suggested mitigations:

1. Run **MITMA alone** first: `bin/kamal app exec -r web bin/rails price_data:import_mitma`, then use **`import_all`** (async SERPAVI) or **`enqueue_import_serpavi`**.
2. Add **swap** (e.g. 2–4 GB) or more RAM.
3. Reduce MITMA batch size: `PRICE_IMPORT_MITMA_BATCH=200`.
4. Optional: `MALLOC_ARENA_MAX=2` to lower glibc allocator spikes.

## Contributing

- **Documentation** (this README, etc.) and **code comments** are in **English**.
- **UI copy** for this app is Spanish via `config/locales/es.yml`.

## Notes

- Protected cadastral data (official assessed value, ownership) is **not** accessible via the public API and is therefore not shown.
- Price estimates are **indicative only** and do not constitute an official appraisal.
- The BDNS subsidy filter uses parallel HTTP requests to check open deadlines; expired calls are automatically excluded.
