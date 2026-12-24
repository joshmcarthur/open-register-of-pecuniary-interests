# ORPI — Open Register of Pecuniary Interests

ORPI is a Ruby on Rails 8 application that ingests the Register of Pecuniary and Other Specified Interests and publishes a searchable interface showing MPs, their roles, and declared interests. It also includes tooling to extract structured data from source PDFs using RubyLLM and imports it into the database.

## Features

- **Browse political entities:** Index and detail pages for MPs in `New Zealand Parliament`.
- **Interests by category:** Interests stored against 14 standard categories via `InterestCategory`.
- **Search and filtering:** Interest and political entity listing endpoints with filters.
- **Image enrichment:** Fetch profile images for MPs from Wikimedia using `WikimediaImageService` tasks.
- **Embeddings and similarity:** Uses `sqlite-vec` and `neighbor` gems to support vector search (see `EmbeddingService`).
- **PWA bits:** Manifest and service worker endpoints are present.

## Tech stack

- Ruby 3.4.x (Dockerfile uses `ARG RUBY_VERSION=3.4.3`)
- Rails 8.0.x (`~> 8.0.2.1`)
- SQLite (application and vector extensions via `sqlite3` and `sqlite-vec`)
- Tailwind CSS (via `tailwindcss-rails` and `cssbundling-rails`)
- Turbo/Stimulus (Hotwire)
- RubyLLM (Gemini/Anthropic) for PDF → JSONL extraction
- Solid Queue/Cache/Cable
- Puma + Thruster

## Getting started (local dev)

1. Prerequisites

   - Ruby 3.4.x and Bundler, Node.js (to build JS/CSS), SQLite installed locally
   - Or use Docker for production-like builds
   - Environment variables for RubyLLM if you intend to run PDF serialization: `GEMINI_API_KEY`, `ANTHROPIC_API_KEY`

2. Install dependencies

```bash
bundle install
npm install
```

3. Database setup

```bash
bin/rails db:setup
```

This creates the SQLite database and loads schema. Seed data for categories/jurisdictions lives in `db/seeds/` and is loaded by `db:seed`.

4. Start the app (Procfile.dev)
   In one terminal:

```bash
bin/rails server
```

In others:

```bash
npm run build -- --watch
npm run build:css
```

Alternatively, use the included process file:

```bash
bin/dev
```

`Procfile.dev` defines: web, js, css.

## Environment configuration

RubyLLM initializer (`config/initializers/ruby_llm.rb`) requires:

- `GEMINI_API_KEY`
- `ANTHROPIC_API_KEY`
  Optional:
- `DEFAULT_CHAT_MODEL` (defaults to `gemini-2.5-flash`)
  When building assets in Docker, dummy keys are injected only for compile-time: `SECRET_KEY_BASE_DUMMY=1 GEMINI_API_KEY=1 ANTHROPIC_API_KEY=1`.

## Data model overview

- `PoliticalEntity` — MP/individual.
- `Jurisdiction` — currently `New Zealand Parliament`.
- `PoliticalEntityJurisdiction` — joins entity to jurisdiction with `role`, `electorate`, `affiliation`.
- `InterestCategory` — the 14 categories (1–14).
- `Interest` — individual interest records, linked to `PoliticalEntityJurisdiction` and `InterestCategory`, includes `source_page_numbers` and `source`.
- `Source` — describes the register/year.

## Keeping registers up to date

An agent prepares each register as a draft over MCP, and a person reviews and publishes it. The skill in `.claude/skills/update-register` explains the job to the agent.

1. Set `ORPI_MCP_TOKEN` (`openssl rand -hex 32`) and `ORPI_REVIEW_PASSWORD` (12 characters or more) on the server. Each part stays switched off until its variable is set.
2. Connect Claude Code:

```bash
claude mcp add --transport http orpi https://<host>/mcp --header "Authorization: Bearer <token>"
```

3. Ask it to update a council's register.
4. Review the draft at `/register-drafts`. The user name is `reviewer`.

What the server enforces:

- Every interest needs a source, and the page or sheet it is on. Sources can be PDFs, web pages, spreadsheets or Word files. A copy is stored, and its text is searched for the interest's exact wording.
- The agent can't publish, or decide that two people with the same name are the same person.
- An updated register for the same year replaces the earlier version, but only for the people in it. Earlier years stay as they were.

Reading sources needs poppler (`brew install poppler`) and `unzip`. Both are in the Docker image.

The rake tasks below do the same job from a JSONL file, without a review page.

## Importing data

1. Extract a source PDF into JSONL (`import:serialize`). This calls the model once per person.

```bash
KEEP=true rake "import:serialize[tmp/2026.pdf]"
```

- `KEEP=true` keeps finished people if some fail, so running it again only retries the failures
- `DELAY=2` sleeps between requests, in seconds
- Writes `2026.jsonl` (one person per line) and `2026_lookup.json` (name to page numbers)

2. Check the JSONL against the PDF's own text (`import:check`, needs `pdftotext` from poppler). It lists wording that isn't in the PDF and people who were skipped.

```bash
rake "import:check[2026.jsonl,tmp/2026.pdf]"
```

3. See what would change (`import:plan`). This changes nothing.

```bash
export JSONL_FILE=2026.jsonl SOURCE_YEAR=2026 JURISDICTION=new-zealand-parliament ROLE=member
export SOURCE_NAME="2026 Register of Pecuniary and Other Specified Interests"
export SOURCE_URL=https://www.parliament.nz/...
REPORT=tmp/2026_plan.md rake import:plan
```

4. Import it (`import:json`, same settings). It runs in one transaction, and refuses to run while the plan lists a problem. Running it twice adds nothing.

```bash
rake import:json
```

If a name is already used in another jurisdiction, the plan asks who it is. Put the answers in a JSON file and set `DECISIONS=tmp/decisions.json`:

```json
{ "Jane Smith": 12, "John Brown": "new" }
```

A number links to that `PoliticalEntity` id, and `"new"` creates a separate person with the same name.

## Enriching images

Fetch images for all entities from Wikimedia:

```bash
rake political_entities:fetch_images
```

Fetch for a specific entity:

```bash
rake "political_entities:fetch_image[Full Name]"
```

List metadata for attached images:

```bash
rake political_entities:show_image_metadata
```

## Running tests

```bash
bin/rails test
```

System tests require a browser driver (Selenium/Chromium) if present.

## Routes of interest

- `GET /` — Home
- `GET /interests` — Interests index and filters
- `GET /political-entities` — Political entities index
- `GET /political-entities/:id` — Political entity detail
- `GET /political-entities/:id/export` — Per-entity export
- `GET /comparison` — Comparison page
- `GET /manifest` and `GET /service-worker` — PWA endpoints

## Production build and run (Docker)

This repository includes a multi-stage Dockerfile intended for production images.

Build:

```bash
docker build -t orpi .
```

Run (requires Rails master key and DB volume if you want persistence):

```bash
docker run -d \
  -p 80:80 \
  -e GEMINI_API_KEY=(your API key) \
  -e ANTHROPIC_API_KEY=(your API key) \
  -e RAILS_SECRET_KEY_BASE=(your secret key) \
  --name orpi orpi
```

The container uses `/rails/bin/docker-entrypoint` to prepare the database and starts via Thruster.

## Configuration notes

- Vector search requires `sqlite-vec` (installed via gem) and uses `neighbor` in code. Ensure your SQLite has the extension available in production.
- Asset compilation uses Propshaft, JS bundling, and Tailwind. For production, assets are precompiled during the image build.

## Troubleshooting

- "GEMINI_API_KEY/ANTHROPIC_API_KEY missing": set them in your shell or `.env` when running `import:serialize`.
- Unknown category: sections are matched on `InterestCategory` key or label. If neither matches, the import is blocked until the JSONL is fixed.
- If images fail to fetch, the Wikimedia service may not have a suitable page; try a different name variant.

# License

This project is licensed under the AGPL-3.0 license. See the [LICENSE](LICENSE) file for details.
