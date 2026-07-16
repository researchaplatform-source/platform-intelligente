# Architecture

High-level system design for Researcha — a monorepo with three deploy targets.

---

## System diagram

```mermaid
flowchart TB
    subgraph vercel [Vercel_SPA]
        ReactApp[React_Vite_SPA]
    end
    subgraph supabase [Supabase]
        Auth[GoTrue_Auth]
        DB[(Postgres_pgvector)]
        Storage[Storage_Buckets]
        EdgeFn[Edge_Functions]
    end
    subgraph railway [Railway_FastAPI]
        RAG[RAG_Chat]
        Ingest[PDF_Ingest]
    end
    ReactApp -->|anon_key_RLS| Auth
    ReactApp -->|anon_key_RLS| DB
    ReactApp --> Storage
    ReactApp --> EdgeFn
    ReactApp -->|"/__ai_Bearer_JWT"| RAG
    RAG --> DB
    Ingest --> DB
```

---

## Monorepo layout

```text
researcha-app/
├── src/                 React SPA (Vercel root)
├── backend/             FastAPI service (Railway root = backend/)
├── supabase/
│   ├── migrations/      21 SQL migrations
│   ├── functions/       Edge functions (report-pdf-stream, payment-notify)
│   └── seed/            Optional mock data
├── docs/                Documentation hub
├── context/             Design tokens (aem-design-tokens.json)
├── vercel.json          SPA rewrites + /__ai proxy to Railway
└── vite.config.js       Dev proxies: /__ai, /__imgbb
```

**Why monorepo:** One product, shared releases. Vercel deploys repo root; Railway deploys `backend/` only.

---

## Request paths

### Browser → Supabase (direct)

The SPA uses the **anon key** + user JWT. Row Level Security (RLS) enforces access:

- Public: published sectors, reports metadata, blog posts
- Authenticated: own profile, subscriptions, entitlements, payment requests
- Staff (`editor` / `admin`): admin tables, moderation queues

Files: [src/lib/supabaseClient.js](../../src/lib/supabaseClient.js), [src/context/AuthContext.jsx](../../src/context/AuthContext.jsx)

### Browser → FastAPI (via proxy)

AI chat and PDF ingest go through FastAPI, not direct Supabase writes for RAG:

- Dev: Vite proxy `/__ai` → `VITE_AI_API_URL`
- Prod: Vercel rewrite `/__ai/*` → Railway domain ([vercel.json](../../vercel.json))

The SPA sends `Authorization: Bearer <supabase_access_token>`. FastAPI verifies JWT (JWKS ES256 or HS256 fallback) and loads entitlements server-side.

Files: [src/lib/aiApi.js](../../src/lib/aiApi.js), [src/lib/supabaseSession.js](../../src/lib/supabaseSession.js), [backend/app/core/auth.py](../../backend/app/core/auth.py)

### Browser → Edge functions

Optional paths:

- `report-pdf-stream` — entitled full PDF streaming (enable with `VITE_USE_PDF_EDGE_STREAM`)
- `payment-notify` — Mailjet emails on payment events (server-triggered)

---

## Authentication flow

```mermaid
sequenceDiagram
    participant User
    participant SPA
    participant Supabase
    participant FastAPI

    User->>SPA: Login email/password
    SPA->>Supabase: signInWithPassword
    Supabase-->>SPA: session + access JWT
    SPA->>Supabase: load profiles + subscriptions
    Note over SPA: AuthContext exposes session, profile, isAdmin

    User->>SPA: Send AI message
    SPA->>FastAPI: POST /v1/chat Bearer JWT
    FastAPI->>Supabase: verify JWT, load entitlements
    FastAPI-->>SPA: SSE stream or JSON answer
```

**Route guards:**

| Guard | File | Rule |
|-------|------|------|
| `RequireAuth` | [src/components/auth/RequireAuth.jsx](../../src/components/auth/RequireAuth.jsx) | Redirect to `/login` if no session |
| `RequireAdmin` | [src/components/auth/RequireAdmin.jsx](../../src/components/auth/RequireAdmin.jsx) | Wait for profile load; require `profile.app_role === 'admin'` |

Staff roles: `editor` (content) and `admin` (full platform). Checked via `profiles.app_role`, not JWT metadata alone.

---

## Entitlement model

Access to full report content is gated by `user_report_entitlements`:

| Source | Meaning |
|--------|---------|
| `purchase` | One-off report or sector payment approved |
| `subscription` | Active platform or sector subscription |
| `admin_grant` | Manual grant by staff |
| `promo` | Promotion (schema exists; UI not built) |

**Report-level:** row with `report_id` set.  
**Sector-level:** row with `sector_id` set — grants access to all reports in that sector.

RLS helper `has_report_entitlement(report_id)` is used for:

- `report_assets` (full PDF paths)
- `report_chunks` (RAG vectors — no leakage to unentitled users)

The AI backend calls `get_allowed_report_ids()` before RAG retrieval — **paywall-aware RAG**.

---

## Secrets boundaries

| Secret | Where it lives | Never in |
|--------|----------------|----------|
| `VITE_SUPABASE_ANON_KEY` | Frontend `.env`, Vercel | — (public by design; RLS protects data) |
| `SUPABASE_SERVICE_ROLE_KEY` | Railway backend, Supabase edge secrets | Browser, git |
| `GROQ_API_KEY`, `GOOGLE_API_KEY` | Railway backend only | Browser |
| `VITE_IMGBB_API_KEY` | Frontend (imgBB is client-side upload) | — |
| `VITE_EMAILJS_*` | Frontend (browser email — documented tradeoff) | — |
| Mailjet keys | Supabase edge function secrets | Browser |

---

## Data planes

| Plane | Technology | Responsibility |
|-------|------------|----------------|
| Catalogue | Postgres + RLS | Sectors, reports, blog, pricing |
| Commerce | Postgres + Storage | Payment requests, receipts, entitlements |
| Content delivery | Supabase Storage + react-pdf | Preview and full PDFs |
| AI / RAG | pgvector + FastAPI | Chunk storage, semantic search, Groq answers |
| Analytics | GA4 (client) + usage_events table | Page views, future product analytics |
| Notifications | in_app_notifications + EmailJS/Mailjet | Payment status, staff alerts |

---

## Frontend architecture

- **Router:** react-router-dom v7, flat route table in [src/App.jsx](../../src/App.jsx)
- **UI:** MUI 7 components + Tailwind 4 utility classes
- **Motion:** Framer Motion via `SiteMotionShell` page transitions
- **State:** React context for auth; page-local state; Supabase as source of truth
- **i18n:** i18next EN/FR — partial coverage (see [03-frontend.md](03-frontend.md))

---

## Backend architecture

FastAPI app in [backend/app/main.py](../../backend/app/main.py):

| Router | Prefix | Purpose |
|--------|--------|---------|
| `ingest` | `/v1` | PDF → chunks (staff) |
| `rag` | `/v1` | Chat, limits, health |
| `admin_ai` | `/v1/admin` | AI usage overview (staff) |

Services layer in `backend/app/services/` — see [04-backend.md](04-backend.md).

---

## Deployment topology

| Component | Host | Build |
|-----------|------|-------|
| React SPA | Vercel | `npm run build` |
| FastAPI | Railway | `backend/Dockerfile` |
| Database | Supabase | `supabase/full-schema/researcha_complete_schema.sql` |
| Edge functions | Supabase | `supabase functions deploy` |

Full checklist: [07-deployment.md](07-deployment.md).

---

## Non-production folders

| Path | Note |
|------|------|
| `researcha design pages and html code/` | Static HTML prototypes — not routed by React |
| `FORINTERNS/` | Simplified learning fork — may drift from main app |

---

## Related docs

- [04-backend.md](04-backend.md) — API and RAG pipeline detail
- [05-database-and-supabase.md](05-database-and-supabase.md) — schema and RLS
- [../deployment/architecture-ai-backend.md](../deployment/architecture-ai-backend.md) — AI service design rationale
