# Environment Variables

Consolidated reference for all environment variables across frontend, backend, and Supabase edge functions.

**Templates:** [.env.example](../../.env.example), [backend/.env.example](../../backend/.env.example)

**Never commit** `.env`, `backend/.env`, or files containing `service_role` keys.

---

## Frontend (Vite) — root `.env`

Set on **local dev** and **Vercel** project settings. All prefixed with `VITE_` (exposed to browser).

| Variable | Required | Purpose | Security |
|----------|----------|---------|----------|
| `VITE_SUPABASE_URL` | **Yes** | Supabase project URL | Public |
| `VITE_SUPABASE_ANON_KEY` | **Yes** | Supabase anon key (RLS-bound) | Public |
| `VITE_AI_API_URL` | For AI | FastAPI base URL (no trailing slash). Dev: `http://localhost:8000`. Prod: often omitted — Vercel proxies `/__ai` | Public |
| `VITE_IMGBB_API_KEY` | For images | imgBB API key for report/sector image uploads | Public (client upload) |
| `VITE_EMAILJS_PUBLIC_KEY` | For payments | EmailJS public key | Public |
| `VITE_EMAILJS_SERVICE_ID` | For payments | EmailJS service ID | Public |
| `VITE_EMAILJS_TEMPLATE_ID` | For payments | Template for new payment notification | Public |
| `VITE_EMAILJS_TEMPLATE_PAYMENT_RESPONSE` | For payments | Template for approve/reject emails | Public |
| `VITE_EMAILJS_TEMPLATE_APPROVED` | Optional | Legacy fallback template | Public |
| `VITE_EMAILJS_TEMPLATE_REJECTED` | Optional | Legacy fallback template | Public |
| `VITE_EMAILJS_ADMIN_EMAILS` | For payments | Comma-separated admin notification emails | Public |
| `VITE_SITE_URL` | Recommended | Base URL for links in payment emails | Public |
| `VITE_GA_MEASUREMENT_ID` | Optional | Google Analytics 4 measurement ID | Public |
| `VITE_GA_ADMIN_EMBED_URL` | Optional | Looker Studio embed URL for admin traffic chart | Public |
| `VITE_USE_PDF_EDGE_STREAM` | Optional | Set `true` to use edge function for PDF streaming | Public |
| `VITE_SUPABASE_STORAGE_QUOTA_BYTES` | Optional | Storage quota for admin meter (default 1 GiB) | Public |

---

## Backend (FastAPI) — `backend/.env`

Set on **local dev** and **Railway** service variables. **Not** prefixed with `VITE_`.

| Variable | Required | Purpose | Security |
|----------|----------|---------|----------|
| `ALLOWED_ORIGINS` | **Yes** | Comma-separated CORS origins (Vercel URL + localhost) | Server |
| `SUPABASE_URL` | **Yes** | Supabase project URL (JWKS + DB) | Server |
| `SUPABASE_SERVICE_ROLE_KEY` | **Yes** | Bypasses RLS for RAG/ingest | **Secret** |
| `SUPABASE_JWT_SECRET` | **Yes** | JWT Secret for HS256 fallback verify | **Secret** |
| `GROQ_API_KEY` | For chat | Groq LLM API key | **Secret** |
| `GOOGLE_API_KEY` | For RAG | Gemini embeddings (not chat) | **Secret** |
| `WEB_SEARCH_ENABLED` | Optional | Enable DuckDuckGo fallback (`true`/`false`) | Server |
| `TAVILY_API_KEY` | Optional | Tavily web search (higher accuracy) | **Secret** |
| `GROQ_CHAT_MODEL` | Optional | LLM model override (default: `llama-3.3-70b-versatile`) | Server |
| `WEB_SEARCH_MAX_RESULTS` | Optional | Max web results (default: 6) | Server |
| `GEMINI_EMBEDDING_MODEL` | Optional | Embedding model (default: `models/gemini-embedding-001`) | Server |
| `EMBEDDING_DIMENSIONS` | Optional | Vector dimensions (default: 1536) | Server |
| `RAG_TOP_K` | Optional | Chunks retrieved per query (default: 8) | Server |

Railway paste template: `backend/railway-variables.example.env` (gitignored paste file may exist locally).

---

## Supabase edge function secrets

Set in Supabase Dashboard → Edge Functions → Secrets (not in repo).

### `payment-notify`

| Secret | Purpose |
|--------|---------|
| `SUPABASE_URL` | Project URL |
| `SUPABASE_ANON_KEY` | Optional internal calls |
| `SUPABASE_SERVICE_ROLE_KEY` | DB access for payment data |
| `SITE_URL` | Links in emails |
| `MAILJET_API_KEY` | Mailjet API key |
| `MAILJET_SECRET_KEY` | Mailjet secret |
| `MAILJET_FROM_EMAIL` | Sender address |
| `MAILJET_FROM_NAME` | Sender name |

### `report-pdf-stream`

| Secret | Purpose |
|--------|---------|
| `SUPABASE_URL` | Project URL |
| `SUPABASE_SERVICE_ROLE_KEY` | Storage access |

Both functions have `verify_jwt = false` in [supabase/config.toml](../../supabase/config.toml) — JWT verified inside function code.

---

## Where to set each variable

| Environment | Frontend `VITE_*` | Backend vars | Edge secrets |
|-------------|-------------------|--------------|--------------|
| Local dev | Root `.env` | `backend/.env` | `supabase/.env.local` for local serve |
| Vercel | Project Settings → Environment Variables | N/A | N/A |
| Railway | N/A | Service → Variables | N/A |
| Supabase | N/A | N/A | Dashboard → Edge Functions → Secrets |

---

## Dev proxy note

When `VITE_AI_API_URL=http://localhost:8000`, the frontend calls `/__ai/v1/chat` which Vite proxies to the backend ([vite.config.js](../../vite.config.js)). You do not need CORS on localhost if using the proxy.

In production, [vercel.json](../../vercel.json) rewrites `/__ai/*` to Railway — frontend can omit `VITE_AI_API_URL` if using relative `/__ai` paths (see [src/lib/aiApi.js](../../src/lib/aiApi.js)).

---

## Security checklist for new team

- [ ] `.env` and `backend/.env` are in `.gitignore`
- [ ] `service_role` key only on Railway and Supabase secrets
- [ ] Vercel has only `VITE_*` variables (no server secrets)
- [ ] Rotate keys if they were ever committed or shared in chat
- [ ] EmailJS runs in browser — acceptable for notifications but not for sensitive ops

---

## Related docs

- [01-getting-started.md](01-getting-started.md) — local setup
- [07-deployment.md](07-deployment.md) — production env checklist
- [../features/emailjs/emailjs-payment-setup.md](../features/emailjs/emailjs-payment-setup.md)
