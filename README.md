# Researcha

B2B market intelligence platform by **AEM Consulting** — curated sector reports, sector subscriptions, manual bank-transfer (RIB) payments, secure PDF viewing, and a paywall-aware AI assistant (RAG).

## Stack

| Layer | Technology | Deploy |
|-------|------------|--------|
| Frontend | React 19, Vite 7, MUI 7, Tailwind 4 | Vercel |
| Backend | FastAPI, Groq, Gemini embeddings | Railway (`backend/`) |
| Data | Supabase (Postgres, Auth, Storage, Edge Functions) | Supabase Cloud |

## Quick start

```bash
# Frontend
npm install
cp .env.example .env          # fill VITE_SUPABASE_* and other keys
npm run dev                   # http://localhost:5173

# Backend (optional — for AI chat & PDF ingest)
cd backend
python -m venv .venv
.venv\Scripts\activate        # Windows
pip install -r requirements.txt
copy .env.example .env        # fill Supabase + Groq + Google keys
uvicorn app.main:app --reload --port 8000
```

Apply Supabase migrations: `npx supabase db push` (after linking your project).

## Documentation

**All project documentation lives in [`docs/`](docs/README.md).**

New team members: start with [docs/handover/01-getting-started.md](docs/handover/01-getting-started.md).

## Repository layout

```text
src/           React SPA
backend/       FastAPI AI service
supabase/      Migrations & edge functions
docs/          Documentation hub
context/       Design tokens (see docs/ for guides)
```

## Scripts

| Command | Purpose |
|---------|---------|
| `npm run dev` | Start Vite dev server |
| `npm run build` | Production build |
| `npm run lint` | ESLint |
| `npm run functions:payment-notify` | Serve payment-notify edge function locally |
