# Database and Supabase

PostgreSQL on Supabase with Row Level Security (RLS), pgvector for RAG, and Storage buckets for PDFs and receipts.

Setup guide: [../deployment/supabase-setup.md](../deployment/supabase-setup.md).

---

## Extensions

| Extension | Purpose |
|-----------|---------|
| `pgcrypto` | `gen_random_uuid()` |
| `vector` | `report_chunks.embedding` (1536-dim) for semantic search |

Enable in Dashboard → Database → Extensions before running migrations.

---

## Migrations

### Fresh install (recommended)

Use the **single consolidated schema file**:

```text
supabase/full-schema/researcha_complete_schema.sql
```

1. Enable extensions: `pgcrypto`, `vector`
2. Supabase Dashboard → **SQL Editor** → paste the entire file → Run once

See [../../supabase/full-schema/README.md](../../supabase/full-schema/README.md).

### Incremental history (archive)

The original 21 timestamped files live in `supabase/migrations/archive/` for git history only. Do not run them if you already applied the complete schema.

| # | File | Purpose |
|---|------|---------|
| 1 | `20260408120000_researcha_initial.sql` | Core schema: profiles, sectors, reports, entitlements, AI tables, RLS |
| 2 | `20260521100000_report_pdf_storage.sql` | `report-pdfs` storage bucket + policies |
| 3 | `20260522120000_fix_org_members_rls_recursion.sql` | Fix RLS recursion on `organization_members` |
| 4 | `20260523140000_admin_storage_usage_rpc.sql` | Storage usage RPC for admin meter |
| 5 | `20260524120000_report_images_sector_icons.sql` | `report_images` table, sector icon fields |
| 6 | `20260525100000_reports_thumbnail_image.sql` | `reports.thumbnail_image_url` |
| 7 | `20260526120000_blog_posts_cover_sources_storage.sql` | Blog cover/sources, `blog-sources` bucket |
| 8 | `20260527120000_payments_rib_receipts.sql` | `payment_requests`, sector pricing, `payment-receipts` bucket, `bank_rib` settings |
| 9 | `20260528100000_usage_events_analytics_notes_and_index.sql` | Analytics index on `usage_events` |
| 10 | `20260528130000_user_subscription_and_account_rls.sql` | Cancel subscription/account RPCs |
| 11 | `20260528150000_admin_storage_inventory.sql` | Admin storage inventory RPC |
| 12 | `20260528160000_fix_admin_storage_inventory_path.sql` | Path fix for storage inventory |
| 13 | `20260528170000_popular_reports_by_sales.sql` | `popular_reports_by_sales()` RPC |
| 14 | `20260528180000_corporate_messages.sql` | Corporate inquiry inbox table |
| 15 | `20260528190000_payment_notifications.sql` | `in_app_notifications` table |
| 16 | `20260529100000_payment_notify_staff_rpc.sql` | `list_payment_notify_staff()` for EmailJS |
| 17 | `20260529120000_payment_sector_bundle.sql` | Multi-sector `sector_bundle` payment kind |
| 18 | `20260530120000_fix_sector_cancel_expiry.sql` | Sector subscription cancel expiry fix |
| 19 | `20260531120000_rag_match_chunks.sql` | HNSW index + `match_report_chunks()` RPC |
| 20 | `20260531130000_fix_match_report_chunks_service_role.sql` | Service-role access fix for RAG RPC |
| 21 | `20260531140000_ai_platform_settings.sql` | `ai_settings` / `ai_user_limits` seeds |

Archive paths: `supabase/migrations/archive/`.

---

## Enumerations

| Enum | Values |
|------|--------|
| `app_role` | `user`, `editor`, `admin` |
| `plan_tier` | `simple`, `premium`, `corporate` |
| `report_status` | `draft`, `review`, `published`, `archived` |
| `entitlement_source` | `purchase`, `subscription`, `admin_grant`, `promo` |
| `blog_post_status` | `draft`, `scheduled`, `published`, `archived` |
| `import_job_status` | `pending`, `processing`, `completed`, `failed` |
| `subscription_status` | `active`, `past_due`, `canceled`, `trialing`, `incomplete` |

---

## Tables by domain

### Identity & organizations

| Table | Purpose |
|-------|---------|
| `profiles` | 1:1 with `auth.users` — name, locale, `app_role`, org link |
| `organizations` | Corporate orgs (seats, billing email) |
| `organization_members` | Org membership and roles |

### Catalogue

| Table | Purpose |
|-------|---------|
| `sectors` | Industry sectors — slug, pricing, icons, publish flag |
| `reports` | Market reports — sector, status, preview %, price |
| `report_assets` | PDF paths — `preview` vs `full_pdf` |
| `report_images` | Gallery images (imgBB URLs) |
| `blog_posts` | Blog/veille content |

### Commerce & access

| Table | Purpose |
|-------|---------|
| `subscriptions` | Platform plan subscriptions |
| `purchases` | One-off purchase records |
| `invoices` | Billing invoices |
| `payment_events` | Webhook event log (Stripe-ready) |
| `payment_requests` | Manual RIB payment queue |
| `user_report_entitlements` | Report or sector access grants |
| `promotions` | Promo codes (schema only — UI not built) |

### Subscriber features

| Table | Purpose |
|-------|---------|
| `watchlist_items` | Saved reports (schema only — UI not built) |
| `user_search_history` | Search history (RGPD-aware design) |
| `usage_events` | Product analytics events |

### AI / RAG

| Table | Purpose |
|-------|---------|
| `report_chunks` | Text chunks + `vector(1536)` embeddings |
| `ai_conversations` | Chat sessions |
| `ai_messages` | Messages within conversations |

### Admin & ops

| Table | Purpose |
|-------|---------|
| `platform_settings` | Key-value config (bank RIB, AI settings) |
| `admin_audit_log` | Immutable admin action log |
| `import_jobs` | Bulk import jobs (schema only) |
| `corporate_messages` | Corporate inquiry form submissions |
| `in_app_notifications` | User notification feed |

---

## RLS helpers

Defined in initial migration; used across policies:

| Function | Returns true when |
|----------|-------------------|
| `is_staff()` | Current user's `app_role` is `editor` or `admin` |
| `is_admin()` | Current user's `app_role` is `admin` |
| `has_report_entitlement(report_id)` | User has report-level or sector-level entitlement |
| `user_is_org_member(org_id)` | User belongs to organization (fixes recursion) |

**General rules:**

- **Anon/authenticated:** read published catalogue metadata
- **Authenticated:** read/write own profile, entitlements, payment requests, notifications
- **Staff:** read/write admin tables, moderate payments, manage content
- **Full PDFs & RAG chunks:** only with entitlement or staff role

---

## Key RPCs and functions

| RPC | Purpose | Called by |
|-----|---------|-----------|
| `match_report_chunks(query_embedding, match_count, allowed_report_ids)` | Semantic search over entitled chunks | FastAPI RAG |
| `popular_reports_by_sales(limit)` | Best-selling reports | Homepage, catalogue |
| `cancel_my_platform_subscription()` | User cancels platform sub | Dashboard settings |
| `cancel_my_sector_access(sector_id)` | User cancels sector sub | Dashboard settings |
| `list_payment_notify_staff()` | Staff emails for payment alerts | EmailJS / edge function |
| Admin storage RPCs | Used vs quota bytes | Admin sidebar meter |

---

## Storage buckets

| Bucket | Access | Purpose |
|--------|--------|---------|
| `report-pdfs` | Entitlement-gated read | Preview and full report PDFs |
| `payment-receipts` | Owner + staff read | Bank transfer receipt uploads |
| `blog-sources` | Staff write | Blog attachment files |

Setup: [../features/supabase-report-pdfs-setup.md](../features/supabase-report-pdfs-setup.md).

Optional edge streaming: `supabase/functions/report-pdf-stream/` — enable with `VITE_USE_PDF_EDGE_STREAM=true`.

---

## Edge functions

| Function | JWT | Purpose |
|----------|-----|---------|
| `report-pdf-stream` | Verified inside | Stream entitled full PDF via service role |
| `payment-notify` | Verified inside | Mailjet emails on payment created/reviewed |

Deploy:

```bash
supabase functions deploy report-pdf-stream payment-notify
```

Secrets (Supabase dashboard): `SUPABASE_URL`, `SUPABASE_SERVICE_ROLE_KEY`, Mailjet keys, `SITE_URL`.

Local test: `npm run functions:payment-notify`

---

## Seed data

Optional mock data in `supabase/seed/`:

- `mock_sectors_reports.sql`
- `mock_full_database.sql`

Run via SQL Editor if catalogue is empty after setup.

---

## Auth integration

Supabase Auth manages users. On signup, a trigger creates a `profiles` row (see initial migration).

Promote admin:

```sql
UPDATE public.profiles SET app_role = 'admin' WHERE id = '<uuid>';
```

Editors use `app_role = 'editor'` for content without full platform settings access.

---

## Client access pattern

| Client | Key | RLS |
|--------|-----|-----|
| React SPA | anon + user JWT | Enforced |
| FastAPI | service_role | Bypasses RLS — server-side only |
| Edge functions | service_role | Bypasses RLS — server-side only |

**Never expose `service_role` in the browser.**

---

## Related docs

- [../deployment/supabase-setup.md](../deployment/supabase-setup.md)
- [../features/payments-rib-flow.md](../features/payments-rib-flow.md)
- [../features/pdf-ingest-rag-pipeline.md](../features/pdf-ingest-rag-pipeline.md)
