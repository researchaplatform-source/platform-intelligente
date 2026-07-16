# Getting Started

This guide walks a new developer through a local Researcha setup from a fresh clone.

---

## Prerequisites

| Tool | Version | Purpose |
|------|---------|---------|
| Node.js | 18+ | Frontend (Vite) |
| npm | 9+ | Package manager |
| Python | 3.11+ | Backend (FastAPI) |
| Supabase CLI | optional | edge functions local serve |
| Git | any | Clone repo |

You also need access to:

- A **Supabase project** (URL + anon key minimum)
- **Groq API key** (AI chat — optional for catalogue-only work)
- **Google AI API key** (embeddings / RAG — optional unless testing AI)
- **imgBB API key** (report images — optional)

---

## 1. Clone and install frontend

```bash
git clone <repo-url>
cd researcha-app
npm install
cp .env.example .env
```

Edit `.env` with at minimum:

```env
VITE_SUPABASE_URL=https://xxxx.supabase.co
VITE_SUPABASE_ANON_KEY=eyJ...
```

Optional for full feature testing:

```env
VITE_AI_API_URL=http://localhost:8000
VITE_IMGBB_API_KEY=...
VITE_EMAILJS_PUBLIC_KEY=...
VITE_EMAILJS_SERVICE_ID=...
VITE_EMAILJS_TEMPLATE_ID=...
VITE_SITE_URL=http://localhost:5173
```

Restart the dev server after any `.env` change.

---

## 2. Supabase setup

### Enable extensions

In Supabase Dashboard → **Database → Extensions**, enable:

- `pgcrypto` (usually on by default)
- `vector` (required for RAG / `report_chunks`)

### Apply schema

**Recommended (new project):** paste the full file in Supabase SQL Editor:

```text
supabase/full-schema/researcha_complete_schema.sql
```

See [../../supabase/full-schema/README.md](../../supabase/full-schema/README.md).

Alternatively, with [Supabase CLI](https://supabase.com/docs/guides/cli): run the same file via `psql` after linking the project.

### Create first admin

1. Start the app (`npm run dev`) and sign up at `/signup`.
2. Supabase Dashboard → **Authentication → Users** → copy your UUID.
3. SQL Editor:

```sql
UPDATE public.profiles
SET app_role = 'admin'
WHERE id = 'YOUR-USER-UUID';
```

4. Sign out and sign in again. Visit `/admin/login` or `/admin`.

---

## 3. Backend (FastAPI) — optional but needed for AI

```bash
cd backend
python -m venv .venv
.venv\Scripts\activate          # Windows
# source .venv/bin/activate     # macOS / Linux
pip install -r requirements.txt
copy .env.example .env          # Windows
```

Fill `backend/.env`:

```env
ALLOWED_ORIGINS=http://localhost:5173,http://localhost:5174
SUPABASE_URL=https://xxxx.supabase.co
SUPABASE_SERVICE_ROLE_KEY=...
SUPABASE_JWT_SECRET=...         # JWT Secret from Supabase API settings
GROQ_API_KEY=...
GOOGLE_API_KEY=...
```

Start the API:

```bash
uvicorn app.main:app --reload --host 0.0.0.0 --port 8000
```

Verify:

- http://localhost:8000/health → `{"status":"ok","service":"researcha-ai"}`
- http://localhost:8000/docs → OpenAPI UI

In root `.env`, set `VITE_AI_API_URL=http://localhost:8000`. Vite proxies `/__ai` to this URL in dev ([vite.config.js](../../vite.config.js)), avoiding CORS issues.

---

## 4. Start frontend

```bash
# from repo root
npm run dev
```

Open http://localhost:5173.

Dev proxies:

| Path | Target | Purpose |
|------|--------|---------|
| `/__ai/*` | `VITE_AI_API_URL` | FastAPI chat & ingest |
| `/__imgbb/*` | api.imgbb.com | Image uploads (CORS bypass) |

---

## 5. Smoke-test checklist

Run through these after setup:

| # | Test | Expected |
|---|------|----------|
| 1 | Home page loads | `/` renders sectors and reports teasers |
| 2 | Catalogue | `/reports` and `/sectors` list data from Supabase |
| 3 | Sign up / login | `/signup` → `/login` → session persists on refresh |
| 4 | Admin access | `/admin` loads after promoting `app_role = 'admin'` |
| 5 | AI health | `GET /__ai/v1/chat/health` or backend `/v1/chat/health` returns `groq: true` |
| 6 | Checkout RIB | `/checkout` shows bank details (configure in `/admin/settings` first) |
| 7 | Report detail | `/reports/:id` loads; preview PDF if uploaded |
| 8 | AI chat | `/ai` — sign in, send a message (needs backend + keys) |

---

## 6. Seed data (optional)

If the catalogue is empty, run seed SQL from:

- `supabase/seed/mock_sectors_reports.sql`
- `supabase/seed/mock_full_database.sql`

Via Supabase SQL Editor or `supabase db seed` if configured.

---

## Common issues

| Problem | Fix |
|---------|-----|
| Blank app / Supabase errors | Check `VITE_SUPABASE_URL` and `VITE_SUPABASE_ANON_KEY`; restart dev server |
| `subscriptions` API 500 | Apply migration `20260522120000_fix_org_members_rls_recursion.sql` |
| AI chat 401 | Sign out/in; verify `SUPABASE_JWT_SECRET` on backend matches Supabase dashboard |
| AI chat 503 | Set `GROQ_API_KEY` on backend; for RAG also set `GOOGLE_API_KEY` |
| Admin redirects to login | Wait for profile load; confirm `app_role = 'admin'` in `profiles` table |
| CORS on AI in production | Set `ALLOWED_ORIGINS` on Railway; Vercel uses `/__ai` proxy ([vercel.json](../../vercel.json)) |

---

## Next steps

- [02-architecture.md](02-architecture.md) — how the pieces fit together
- [03-frontend.md](03-frontend.md) — React codebase map
- [09-feature-flows.md](09-feature-flows.md) — trace auth, payments, and RAG end-to-end
