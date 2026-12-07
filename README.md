# Water Fountain Location Finder: Database

The PostgreSQL 18 database for the Water Fountain Location Finder, run with Docker Compose. It stores drinking fountain locations in Belfast, their opening hours and their current status.

## Contents

- [Quick start](#quick-start)
- [Connection details](#connection-details)
- [Project layout](#project-layout)
- [Data model](#data-model)
- [How the scripts run](#how-the-scripts-run)
- [Common tasks](#common-tasks)
- [Troubleshooting](#troubleshooting)

## Quick start

Requires Docker with the Compose plugin.

```bash
docker compose up -d
docker compose logs -f db
```

On a healthy first start you'll see the `initdb` scripts run, then `database system is ready to accept connections`, then `startup: running ...` lines for each startup script. Wait for those before stopping the container.

## Connection details

| Setting  | Value       |
| -------- | ----------- |
| Host     | `localhost` |
| Port     | `5433`      |
| Database | `appdb`     |
| Username | `postgres`  |
| Password | `secret`    |

The container listens on `5432` internally, but it is published on **5433** on your machine to avoid clashing with a local Postgres install.

Connection string for the backend's `.env`:

```
DATABASE_URL=postgresql://postgres:secret@localhost:5433/appdb
```

In pgAdmin, register a server with the values above and use `appdb` as the maintenance database. If pgAdmin runs as another container in the same compose file, use host `db` and port `5432` instead.

> These credentials are for local development only. Change them before deploying anywhere.

## Project layout

```
.
├── docker-compose.yml
├── custom-entrypoint.sh      # runs the startup scripts on every start
├── .gitattributes            # forces LF line endings for .sh and .sql
├── initdb/                   # run once, on a fresh volume
│   └── create.sql            # schema + seed data
└── startup/                  # run on every start (searched recursively)
    ├── views/creates/        # CREATE OR REPLACE VIEW ...
    └── functions/creates/    # CREATE OR REPLACE FUNCTION ...
```

## Data model

Everything lives in the `fountains` schema.

**`fountains.status`** (lookup table)

| Column   | Type    | Notes                    |
| -------- | ------- | ------------------------ |
| `id`     | int     | Primary key (identity)   |
| `status` | varchar | Not null                 |

Seeded values: `1` Ok, `2` Permanently Closed, `3` Under Maintenance, `4` Damaged.

**`fountains.details`**

| Column          | Type    | Notes                                          |
| --------------- | ------- | ---------------------------------------------- |
| `id`            | int     | Primary key (identity)                         |
| `name`          | varchar |                                                |
| `opening_hours` | varchar | Free text, e.g. `7:30am-4:30pm`                |
| `location`      | varchar | Coordinates as `latitude, longitude`           |
| `address`       | varchar |                                                |
| `status`        | int     | Foreign key to `fountains.status(id)`          |

**`fountains.fountain_details`** (view)

Joins `details` to `status` so each row carries the status label.

| Column          | Meaning                              |
| --------------- | ------------------------------------ |
| `id`            | Fountain id                          |
| `name`          | Fountain name                        |
| `opening_hours` | Opening hours                        |
| `location`      | `latitude, longitude`                |
| `address`       | Street address                       |
| `status_id`     | Numeric status id                    |
| `status`        | Status label (e.g. `Ok`, `Damaged`)  |

```sql
SELECT * FROM fountains.fountain_details;
```

**`fountains.update_fountain_status(p_fountain_id int, p_status_id int)`** (function)

Updates a fountain's status and returns the updated row from the view. It returns no rows if the fountain id doesn't exist, and raises a foreign key error (`23503`) if the status id doesn't exist.

```sql
SELECT * FROM fountains.update_fountain_status(1, 3);
```

## Seed data

The database is seeded with 11 fountains in Belfast: Ormeau Park (2), Belfast City Hall (2), CS Lewis Square, Sir Thomas and Lady Dixon Park, Woodvale Park, the Cave Hill Adventurous Playground, Musgrave Park Bowling Pavilion, the Thompson Memorial Fountain and Queen's Students' Union.

The seed data was compiled from Belfast City Council documents and map listings, so treat it as a starting point rather than an authoritative record:

- Statuses haven't been verified on the ground.
- Coordinates locate the place (for parks, roughly the centre), not the fountain itself, so fountains in the same park share a coordinate.
- Park hours are the winter schedule and change seasonally.

## How the scripts run

### `initdb/` (run once)

Mounted at `/docker-entrypoint-initdb.d`. The official Postgres image runs these only when the data directory is empty, in alphabetical order. Use them for the schema and seed data.

Changes here only take effect on a fresh volume (see [Resetting the database](#resetting-the-database)).

### `startup/` (run every start)

Mounted at `/docker-entrypoint-startup.d` and run by `custom-entrypoint.sh` once Postgres is accepting connections. The script finds every `.sql` and `.sh` file in any subfolder and runs them in alphabetical order of the **full path**.

Rules for startup scripts:

- **Make them idempotent.** They run on every boot, so use `CREATE OR REPLACE VIEW`, `CREATE OR REPLACE FUNCTION`, `IF NOT EXISTS`, and similar.
- **A failing script stops the container** (`ON_ERROR_STOP=1`). Check `docker compose logs db` for the `ERROR:` line.
- **Order is by path.** Prefix folders or files with numbers if one depends on another.
- **`CREATE OR REPLACE VIEW` can't remove, rename or reorder columns**, and `CREATE OR REPLACE FUNCTION` can't change a return type. Add a `DROP ... IF EXISTS` above the create statement when you make that kind of change.

Because `startup/` is re-applied on every start, you can edit a view or function and run `docker compose restart db` to pick up the change without losing data.

## Common tasks

```bash
# Start / stop (keeps data)
docker compose up -d
docker compose down

# Open a psql shell
docker compose exec db psql -U postgres -d appdb

# List the view and function
docker compose exec db psql -U postgres -d appdb -c "\dv fountains.*" -c "\df fountains.*"

# Re-apply the startup scripts
docker compose restart db

# Follow logs
docker compose logs -f db

# Back up / restore
docker compose exec db pg_dump -U postgres appdb > backup.sql
docker compose exec -T db psql -U postgres -d appdb < backup.sql
```

### Resetting the database

This **deletes all data** and re-runs the `initdb/` scripts:

```bash
docker compose down -v
docker compose up -d
```

## Troubleshooting

**`ECONNREFUSED` on port 5432 from the backend**
The container is published on 5433. Check `DATABASE_URL` uses `localhost:5433` and that the backend can find its `.env` file (`dotenv` looks in the folder the process starts from).

**The view or function doesn't exist**
Check `docker compose logs db | grep startup`. You should see `startup: running ...` for each file. If not, confirm the files are under `startup/`, end in `.sql`, and that `docker compose config` shows the `custom-entrypoint.sh` entrypoint.

**`\r: command not found` or similar errors in the entrypoint**
The script has Windows (CRLF) line endings. The `.gitattributes` in this repo forces LF for `.sh` and `.sql` files. If you still see the error after pulling, re-checkout the file:

```bash
git rm --cached -r .
git reset --hard
```

**Init