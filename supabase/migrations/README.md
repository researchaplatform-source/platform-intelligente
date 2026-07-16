# Migrations

## Fresh install (recommended for new projects)

Use the single consolidated file:

**[../full-schema/researcha_complete_schema.sql](../full-schema/researcha_complete_schema.sql)**

See [../full-schema/README.md](../full-schema/README.md) for instructions.

## Incremental history (archive)

The original 21 timestamped migrations are in **[archive/](archive/)**. These were used during iterative development. Do not run them if you already applied `researcha_complete_schema.sql`.

## Supabase CLI

For CLI-based workflows on a **new** project, paste the full schema in SQL Editor or run via psql. The `migrations/` folder no longer contains active migration files — only the archive.
