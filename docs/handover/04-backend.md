# Backend (FastAPI)

The Researcha AI API runs on **Railway** with root directory `backend/`. It handles RAG chat, PDF ingest, and admin AI statistics.

Local run: see [backend/README.md](../../backend/README.md) and [01-getting-started.md](01-getting-started.md).

Interactive API docs: `{AI_API_URL}/docs` (Swagger UI).

---

## Entry point

[backend/app/main.py](../../backend/app/main.py):

- FastAPI title: `Researcha AI API` v0.2.0
- CORS: `ALLOWED_ORIGINS` + regex for `localhost:*` and `*.vercel.app`
- Routers: `ingest`, `rag`, `admin_ai`
- Health: `GET /health`

---

## API reference

### Public

| Method | Path | Response |
|--------|------|----------|
| `GET` | `/` | API info message |
| `GET` | `/health` | `{"status":"ok","service":"researcha-ai"}` |

### Ingest ([backend/app/api/ingest.py](../../backend/app/api/ingest.py))

| Method | Path | Auth | Purpose |
|--------|------|------|---------|
| `GET` | `/v1/ingest/health` | Public | Embeddings + Supabase config status |
| `GET` | `/v1/auth/check` | Staff JWT | Verify token; returns `user_id`, `app_role` |
| `GET` | `/v1/reports/{report_id}/ingest/status` | Staff JWT | Ingest job status for a report |
| `POST` | `/v1/reports/{report_id}/ingest` | Staff JWT | Extract PDF → chunk → embed → `report_chunks` |

Staff = `profiles.app_role` in `('editor', 'admin')`.

### RAG chat ([backend/app/api/rag.py](../../backend/app/api/rag.py))

| Method | Path | Auth | Purpose |
|--------|------|------|---------|
| `POST` | `/v1/chat` | User JWT | RAG answer — JSON (`stream=false`) or SSE (`stream=true`) |
| `GET` | `/v1/chat/limits` | User JWT | Monthly message quota for user's plan tier |
| `GET` | `/v1/chat/health` | Public | Groq, embeddings, web search, Supabase status |

**Chat request body:**

```json
{
  "message": "What is the market size?",
  "history": [{"role": "user", "content": "..."}, {"role": "assistant", "content": "..."}],
  "stream": true
}
```

**SSE events:** `token`, `done` (with sources), `error`.

**Error codes:** 401 (invalid JWT), 429 (quota exceeded), 503 (missing keys or chat disabled), 502 (LLM failure).

### Admin AI ([backend/app/api/admin_ai.py](../../backend/app/api/admin_ai.py))

| Method | Path | Auth | Purpose |
|--------|------|------|---------|
| `GET` | `/v1/admin/ai/overview` | Staff JWT | Conversations, messages, chunks, monthly usage stats |

---

## Services map

| Service file | Responsibility |
|--------------|----------------|
| [rag.py](../../backend/app/services/rag.py) | Orchestrate RAG: embed query → match chunks → Groq answer; web fallback |
| [groq_chat.py](../../backend/app/services/groq_chat.py) | OpenAI-compatible calls to Groq (`llama-3.3-70b-versatile`) |
| [embeddings.py](../../backend/app/services/embeddings.py) | Google Gemini embeddings (1536 dimensions) |
| [pdf_pipeline.py](../../backend/app/services/pdf_pipeline.py) | End-to-end PDF ingest orchestration |
| [pdf_extract.py](../../backend/app/services/pdf_extract.py) | Text extraction from PDF bytes |
| [chunking.py](../../backend/app/services/chunking.py) | Split text into RAG chunks |
| [web_search.py](../../backend/app/services/web_search.py) | DuckDuckGo / optional Tavily when user has no entitled reports |
| [ai_quota.py](../../backend/app/services/ai_quota.py) | Enforce monthly message limits per plan tier |
| [ai_runtime_settings.py](../../backend/app/services/ai_runtime_settings.py) | Load `platform_settings.ai_settings` from Supabase |
| [ai_prompts.py](../../backend/app/services/ai_prompts.py) | System prompts for report vs web modes |
| [supabase_db.py](../../backend/app/services/supabase_db.py) | Service-role DB access, entitlements, `match_report_chunks` RPC |

---

## RAG pipeline

```mermaid
sequenceDiagram
    participant SPA
    participant FastAPI
    participant Supabase
    participant Gemini
    participant Groq

    SPA->>FastAPI: POST /v1/chat Bearer JWT
    FastAPI->>Supabase: Verify JWT, get allowed report IDs
    FastAPI->>FastAPI: assert_user_can_chat quota
    alt User has entitled reports
        FastAPI->>Gemini: Embed user message
        FastAPI->>Supabase: match_report_chunks RPC
        Supabase-->>FastAPI: Top-K chunks
        FastAPI->>Groq: Generate answer with context
    else No entitled reports
        FastAPI->>FastAPI: web_search fallback
        FastAPI->>Groq: Generate answer from web results
    end
    FastAPI-->>SPA: SSE tokens or JSON answer + sources
```

**Paywall rule:** Chunk retrieval is scoped to reports the user is entitled to. Unentitled users get web-search mode only (if enabled).

Detail: [../features/pdf-ingest-rag-pipeline.md](../features/pdf-ingest-rag-pipeline.md).

---

## PDF ingest pipeline

```mermaid
sequenceDiagram
    participant Admin
    participant SPA
    participant FastAPI
    participant Supabase
    participant Gemini

    Admin->>SPA: Upload PDF in admin report editor
    SPA->>Supabase: Store PDF in report-pdfs bucket
    Admin->>SPA: Trigger ingest
    SPA->>FastAPI: POST /v1/reports/{id}/ingest Bearer JWT
    FastAPI->>Supabase: Download PDF via service role
    FastAPI->>FastAPI: Extract text, chunk
    FastAPI->>Gemini: Embed each chunk
    FastAPI->>Supabase: Upsert report_chunks rows
    FastAPI-->>SPA: chunks_written count
```

Requires `GOOGLE_API_KEY` (embeddings) and `SUPABASE_SERVICE_ROLE_KEY`.

---

## Authentication ([backend/app/core/auth.py](../../backend/app/core/auth.py))

1. Extract Bearer token from `Authorization` header
2. Verify via Supabase JWKS (ES256) when `SUPABASE_URL` is set
3. Fallback: HS256 with `SUPABASE_JWT_SECRET`
4. Load `profiles.app_role` from database
5. `require_user` — any authenticated user
6. `require_staff` — `editor` or `admin`

**401 troubleshooting:** Sign out/in on frontend; confirm JWT secret matches Supabase dashboard. See [../deployment/railway-deploy.md](../deployment/railway-deploy.md).

---

## Configuration ([backend/app/core/config.py](../../backend/app/core/config.py))

Loaded from `backend/.env`. Key settings:

| Variable | Required for | Default |
|----------|--------------|---------|
| `SUPABASE_URL` | JWT verify, DB | — |
| `SUPABASE_SERVICE_ROLE_KEY` | RAG, ingest | — |
| `SUPABASE_JWT_SECRET` | HS256 fallback | — |
| `GROQ_API_KEY` | Chat answers | — |
| `GOOGLE_API_KEY` | Embeddings | — |
| `ALLOWED_ORIGINS` | CORS | — |
| `WEB_SEARCH_ENABLED` | Web fallback | `true` |
| `TAVILY_API_KEY` | Better web search | optional |
| `GROQ_CHAT_MODEL` | LLM model | `llama-3.3-70b-versatile` |
| `RAG_TOP_K` | Chunks retrieved | `8` |
| `EMBEDDING_DIMENSIONS` | Vector size | `1536` |

Full list: [06-environment-variables.md](06-environment-variables.md).

---

## Deployment artifacts

| File | Purpose |
|------|---------|
| [backend/Dockerfile](../../backend/Dockerfile) | Container image |
| [backend/railway.toml](../../backend/railway.toml) | Railway build config |
| [backend/Procfile](../../backend/Procfile) | Process definition |
| [backend/start.sh](../../backend/start.sh) | Startup script |
| [backend/requirements.txt](../../backend/requirements.txt) | Python dependencies |

**Critical:** Railway service **Root Directory** must be `backend`.

---

## Frontend integration

[src/lib/aiApi.js](../../src/lib/aiApi.js) calls the API:

- Dev: `/__ai/v1/chat` (Vite proxy)
- Prod: `/__ai/v1/chat` (Vercel rewrite to Railway)

Token from [src/lib/supabaseSession.js](../../src/lib/supabaseSession.js).

Admin ingest triggered from [src/lib/adminReportPdf.js](../../src/lib/adminReportPdf.js).

---

## Related docs

- [../deployment/railway-deploy.md](../deployment/railway-deploy.md)
- [../deployment/architecture-ai-backend.md](../deployment/architecture-ai-backend.md)
- [../deployment/fastapi-rag-railway-plan.md](../deployment/fastapi-rag-railway-plan.md)
- [../features/pdf-ingest-rag-pipeline.md](../features/pdf-ingest-rag-pipeline.md)
