# Researcha — Documentation Hub

**Researcha** is a B2B market intelligence platform (sector reports, subscriptions, manual bank-transfer payments, paywall-aware AI assistant). This folder is the single entry point for the team taking over the project.

**Start here:** [handover/01-getting-started.md](handover/01-getting-started.md)

---

## Quick navigation

| I need to… | Go to |
|------------|-------|
| Set up locally | [handover/01-getting-started.md](handover/01-getting-started.md) |
| Understand the stack | [handover/02-architecture.md](handover/02-architecture.md) |
| Work on the React app | [handover/03-frontend.md](handover/03-frontend.md) |
| Work on FastAPI / RAG | [handover/04-backend.md](handover/04-backend.md) |
| Understand the database | [handover/05-database-and-supabase.md](handover/05-database-and-supabase.md) |
| Configure env vars | [handover/06-environment-variables.md](handover/06-environment-variables.md) |
| Deploy to production | [handover/07-deployment.md](handover/07-deployment.md) |
| Find a page or route | [handover/08-routes-and-pages.md](handover/08-routes-and-pages.md) |
| Trace a business flow | [handover/09-feature-flows.md](handover/09-feature-flows.md) |
| See what's missing | [handover/10-known-gaps-and-backlog.md](handover/10-known-gaps-and-backlog.md) |

---

## Repository map

```text
researcha-app/                 Git root (monorepo)
├── src/                       React 19 SPA (Vite, MUI, Tailwind)
├── backend/                   FastAPI AI service (Railway)
├── supabase/                  Migrations, edge functions, seed
│   ├── full-schema/           Single-file complete schema (fresh installs)
│   └── migrations/archive/    Historical incremental SQL (21 files)
├── docs/                      All documentation (this folder)
├── context/                   Design tokens + pointer to docs/
└── package.json               Frontend dependencies & scripts
```

```mermaid
flowchart LR
    subgraph client [Browser]
        SPA[React_SPA]
    end
    subgraph vercel [Vercel]
        SPA
    end
    subgraph supabase [Supabase]
        Auth[Auth_RLS]
        DB[(Postgres_pgvector)]
        Storage[Storage]
        Edge[Edge_Functions]
    end
    subgraph railway [Railway]
        API[FastAPI_RAG]
    end
    SPA --> Auth
    SPA --> DB
    SPA --> Storage
    SPA --> Edge
    SPA -->|"/__ai"| API
    API --> DB
```

---

## Handover guides (`docs/handover/`)

| # | Document | Contents |
|---|----------|----------|
| 01 | [getting-started.md](handover/01-getting-started.md) | Local setup, smoke tests |
| 02 | [architecture.md](handover/02-architecture.md) | Full-stack design, auth, entitlements |
| 03 | [frontend.md](handover/03-frontend.md) | Pages, components, lib module map |
| 04 | [backend.md](handover/04-backend.md) | FastAPI routes, services, RAG pipeline |
| 05 | [database-and-supabase.md](handover/05-database-and-supabase.md) | Schema, migrations, RLS, RPCs |
| 06 | [environment-variables.md](handover/06-environment-variables.md) | All env vars in one place |
| 07 | [deployment.md](handover/07-deployment.md) | Vercel + Railway + Supabase checklist |
| 08 | [routes-and-pages.md](handover/08-routes-and-pages.md) | Route table from `src/App.jsx` |
| 09 | [feature-flows.md](handover/09-feature-flows.md) | Auth, payments, AI, ingest flows |
| 10 | [known-gaps-and-backlog.md](handover/10-known-gaps-and-backlog.md) | Open work, stale doc notes |

---

## Feature guides (`docs/features/`)

| Topic | Document |
|-------|----------|
| Manual RIB payments | [payments-rib-flow.md](features/payments-rib-flow.md) |
| Payment notifications | [payment-notifications-setup.md](features/payment-notifications-setup.md) |
| PDF ingest & RAG | [pdf-ingest-rag-pipeline.md](features/pdf-ingest-rag-pipeline.md) |
| Report PDF storage | [supabase-report-pdfs-setup.md](features/supabase-report-pdfs-setup.md) |
| imgBB image uploads | [imgbb-uploads-setup.md](features/imgbb-uploads-setup.md) |
| EmailJS (browser) | [emailjs/](features/emailjs/) |

---

## Deployment (`docs/deployment/`)

| Topic | Document |
|-------|----------|
| Supabase setup | [supabase-setup.md](deployment/supabase-setup.md) |
| Railway (FastAPI) | [railway-deploy.md](deployment/railway-deploy.md) |
| AI backend architecture | [architecture-ai-backend.md](deployment/architecture-ai-backend.md) |
| RAG performance notes | [fastapi-rag-railway-plan.md](deployment/fastapi-rag-railway-plan.md) |

---

## Product & design (`docs/product/`, `docs/design/`)

| Topic | Document |
|-------|----------|
| Platform overview (EN + full spec) | [platform-overview.md](product/platform-overview.md) |
| Product spec summary | [product-spec-summary.md](product/product-spec-summary.md) |
| Dashboard & admin specs | [dashboard-admin-specs.md](product/dashboard-admin-specs.md) |
| Design system v2 | [design-system-v2.md](design/design-system-v2.md) |
| Design audit | [design-audit-2026-04.md](design/design-audit-2026-04.md) |
| Frontend design TODO | [frontend-design-todo.md](design/frontend-design-todo.md) |
| Design tokens (JSON) | [../context/aem-design-tokens.json](../context/aem-design-tokens.json) |

---

## Live services (production)

| Service | URL / notes |
|---------|-------------|
| Frontend | Vercel deployment (SPA) |
| AI API | `https://platformeintellegente-production.up.railway.app` (proxied as `/__ai` in [vercel.json](../vercel.json)) |
| Supabase | Project URL from dashboard → `VITE_SUPABASE_URL` |
| FastAPI docs | `{AI_API_URL}/docs` when backend is running |

---

## Environment variables (summary)

See [handover/06-environment-variables.md](handover/06-environment-variables.md) for the full table.

| Where | Key examples |
|-------|--------------|
| Root `.env` (Vite) | `VITE_SUPABASE_URL`, `VITE_SUPABASE_ANON_KEY`, `VITE_AI_API_URL`, `VITE_IMGBB_API_KEY`, `VITE_EMAILJS_*` |
| `backend/.env` (Railway) | `SUPABASE_URL`, `SUPABASE_SERVICE_ROLE_KEY`, `GROQ_API_KEY`, `GOOGLE_API_KEY`, `ALLOWED_ORIGINS` |
| Supabase secrets | Mailjet keys for `payment-notify` edge function |

**Never commit** `.env`, `backend/.env`, or `service_role` keys.
