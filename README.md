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

- [rbenv](https://github.com/rbenv/rbenv) (recomendado para gestionar versiones de Ruby)
- Ruby 3.3+ (ver `.ruby-version`)
- SQLite 3

## Setup

### 1. Instalar Ruby con rbenv

```bash
# Instalar rbenv y ruby-build (macOS con Homebrew)
brew install rbenv ruby-build

# Añadir rbenv al shell (añadir también al ~/.zshrc o ~/.bashrc)
eval "$(rbenv init -)"

# Instalar la versión de Ruby del proyecto
rbenv install
```

### 2. Instalar dependencias y preparar la base de datos

```bash
# Instalar las gemas
bundle install

# Crear las tablas de la base de datos
bin/rails db:migrate

# Importar los datos de precios de referencia (descarga Excel de MITMA/SERPAVI)
bin/rails price_data:import_all
```

### 3. Arrancar el servidor

```bash
bin/dev
```

El servidor estará disponible en `http://localhost:3000`. El comando `bin/dev` arranca en paralelo el servidor Rails y el watcher de Tailwind CSS (definido en `Procfile.dev`).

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

## Notes

- Protected cadastral data (official assessed value, ownership) is **not** accessible via the public API and is therefore not shown.
- Price estimates are **indicative only** and do not constitute an official appraisal.
- The BDNS subsidy filter uses parallel HTTP requests to check open deadlines; expired calls are automatically excluded.
