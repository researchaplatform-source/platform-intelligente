# Researcha — Complete Supabase Schema

Single-file migration for **fresh Supabase projects**. Use this when onboarding a new team or standing up a clean database.

## File

| File | Purpose |
|------|---------|
| [researcha_complete_schema.sql](researcha_complete_schema.sql) | Full schema — all tables, RLS, storage, RPCs, seeds |

## Before running

1. Create a Supabase project at [supabase.com](https://supabase.com)
2. **Database → Extensions** — enable:
   - `pgcrypto`
   - `vector`
3. **SQL Editor → New query** — paste the entire contents of `researcha_complete_schema.sql`
4. Run once

Or with psql:

```bash
psql "$DATABASE_URL" -f supabase/full-schema/researcha_complete_schema.sql
```

## After running

1. Sign up once in the app
2. Promote your user to admin:

```sql
UPDATE public.profiles SET app_role = 'admin' WHERE id = 'YOUR-USER-UUID';
```

3. Deploy edge functions: `report-pdf-stream`, `payment-notify` (see [docs/deployment/supabase-setup.md](../../docs/deployment/supabase-setup.md))

## Incremental migrations (archive)

The original 21 timestamped migration files are preserved in:

```text
supabase/migrations/archive/
```

Use those only if you need migration history or are updating an **existing** database that was built incrementally. For new projects, use `researcha_complete_schema.sql` only.

## Regenerating this file

If you add new SQL under `supabase/migrations/archive/`, regenerate by concatenating all archive files in chronological order into `researcha_complete_schema.sql` (oldest first).

## Related docs

- [docs/handover/05-database-and-supabase.md](../../docs/handover/05-database-and-supabase.md)
- [docs/deployment/supabase-setup.md](../../docs/deployment/supabase-setup.md)
