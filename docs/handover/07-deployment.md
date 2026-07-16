# Deployment

Unified checklist for deploying Researcha to Vercel (frontend), Railway (FastAPI), and Supabase (database + edge functions).

---

## Pre-deploy checklist

- [ ] Complete schema applied (`supabase/full-schema/researcha_complete_schema.sql`)
- [ ] Extensions enabled: `pgcrypto`, `vector`
- [ ] At least one admin user promoted (`profiles.app_role = 'admin'`)
- [ ] Storage buckets exist: `report-pdfs`, `payment-receipts`, `blog-sources`
- [ ] Edge functions deployed (if using): `report-pdf-stream`, `payment-notify`
- [ ] Bank RIB configured in admin settings (for checkout)
- [ ] Environment variables set on all three platforms (see [06-environment-variables.md](06-environment-variables.md))

---

## Supabase

### Apply schema

```bash
# Paste supabase/full-schema/researcha_complete_schema.sql in SQL Editor
# Or:
psql "$DATABASE_URL" -f supabase/full-schema/researcha_complete_schema.sql
```

Or run migrations manually in SQL Editor — see [05-database-and-supabase.md](05-database-and-supabase.md).

Full setup: [../deployment/supabase-setup.md](../deployment/supabase-setup.md).

### Deploy edge functions

```bash
supabase functions deploy report-pdf-stream
supabase functions deploy payment-notify
```

Set secrets in Dashboard → Edge Functions. See [../features/payment-notifications-setup.md](../features/payment-notifications-setup.md).

### Promote admin

After first production signup:

```sql
UPDATE public.profiles SET app_role = 'admin' WHERE id = '<uuid>';
```

---

## Railway (FastAPI backend)

### Critical settings

| Setting | Value |
|---------|-------|
| **Root Directory** | `backend` |
| **Health check** | `/health` |
| **Public domain** | Generate in Networking tab |

Wrong root directory is the #1 cause of "Application failed to respond" (Railway builds Vite instead of FastAPI).

Detail: [../deployment/railway-deploy.md](../deployment/railway-deploy.md).

### Variables

Copy from `backend/railway-variables.example.env` or paste file into Railway → Variables → Raw Editor:

```
SUPABASE_URL=
SUPABASE_SERVICE_ROLE_KEY=
SUPABASE_JWT_SECRET=
GROQ_API_KEY=
GOOGLE_API_KEY=
ALLOWED_ORIGINS=https://your-app.vercel.app,http://localhost:5173
WEB_SEARCH_ENABLED=true
```

### Verify

```bash
curl https://YOUR-DOMAIN.up.railway.app/health
# {"status":"ok","service":"researcha-ai"}
```

Also test:

- `GET /v1/chat/health` — Groq and embeddings flags
- `GET /v1/ingest/health` — Supabase and embeddings flags
- Sign in on frontend → send AI message

Production domain in use: `https://platformeintellegente-production.up.railway.app`

---

## Vercel (React frontend)

### Build settings

| Setting | Value |
|---------|-------|
| Framework | Vite |
| Build command | `npm run build` |
| Output directory | `dist` |
| Root directory | repo root (default) |

### Environment variables

Set all required `VITE_*` vars — see [06-environment-variables.md](06-environment-variables.md).

Minimum:

```
VITE_SUPABASE_URL=
VITE_SUPABASE_ANON_KEY=
VITE_SITE_URL=https://your-app.vercel.app
```

Optional AI (if not using `/__ai` proxy only):

```
VITE_AI_API_URL=https://platformeintellegente-production.up.railway.app
```

### AI proxy ([vercel.json](../../vercel.json))

Production rewrites `/__ai/*` to Railway — frontend can call `/__ai/v1/chat` without CORS configuration on the client.

```json
{
  "rewrites": [
    {
      "source": "/__ai/:path*",
      "destination": "https://platformeintellegente-production.up.railway.app/:path*"
    },
    { "source": "/(.*)", "destination": "/index.html" }
  ]
}
```

Update the Railway URL in `vercel.json` if the domain changes.

---

## Post-deploy verification

| # | Test | How |
|---|------|-----|
| 1 | Frontend loads | Visit production URL |
| 2 | Supabase connected | Catalogue pages show data |
| 3 | Auth works | Sign up, login, session persists |
| 4 | Admin access | `/admin` after role promotion |
| 5 | AI health | `GET /__ai/v1/chat/health` from browser network tab |
| 6 | AI chat | Sign in → `/ai` → send message |
| 7 | Checkout | `/checkout` shows RIB from platform settings |
| 8 | PDF read | Entitled user opens `/reports/:id/read` |
| 9 | Payment flow | Submit test payment → appears in `/admin/payments` |
| 10 | Ingest (staff) | Admin triggers PDF ingest → chunks in `report_chunks` |

---

## Deployment order (recommended)

```mermaid
flowchart LR
    A[Supabase_migrations] --> B[Railway_backend]
    B --> C[Vercel_frontend]
    C --> D[Edge_functions]
    D --> E[Smoke_tests]
```

1. Supabase — schema and buckets first
2. Railway — backend with Supabase keys
3. Vercel — frontend with Supabase anon key + site URL
4. Edge functions — payment emails, optional PDF stream
5. Smoke tests — full user journey

---

## Rollback notes

| Component | Rollback |
|-----------|----------|
| Vercel | Redeploy previous deployment in dashboard |
| Railway | Redeploy previous deployment |
| Supabase migrations | No automatic rollback — write reverse migration if needed |
| Edge functions | `supabase functions deploy` previous version from git |

---

## Monitoring

| Signal | Where |
|--------|-------|
| Frontend errors | Vercel logs, browser console |
| API errors | Railway deployment logs |
| DB errors | Supabase → Logs → Postgres |
| Auth issues | Supabase → Authentication → Logs |
| AI usage | Admin → `/admin/ai`, `ai_messages` table |

Optional: GA4 via `VITE_GA_MEASUREMENT_ID`, Looker embed via `VITE_GA_ADMIN_EMBED_URL`.

---

## Related docs

- [../deployment/railway-deploy.md](../deployment/railway-deploy.md)
- [../deployment/supabase-setup.md](../deployment/supabase-setup.md)
- [../deployment/architecture-ai-backend.md](../deployment/architecture-ai-backend.md)
- [06-environment-variables.md](06-environment-variables.md)
