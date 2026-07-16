# Researcha AI API (FastAPI)

Railway deploys this folder as the **root directory** of a **Web** service.

Full backend documentation: [../docs/handover/04-backend.md](../docs/handover/04-backend.md)

## Local run

```bash
cd backend
python -m venv .venv
.venv\Scripts\activate          # Windows
# source .venv/bin/activate     # macOS / Linux
pip install -r requirements.txt
copy .env.example .env          # fill variables
uvicorn app.main:app --reload --host 0.0.0.0 --port 8000
```

- Health: http://localhost:8000/health
- RAG chat: `POST /v1/chat` (Bearer Supabase user JWT, SSE stream)
- Ingest: `POST /v1/reports/{report_id}/ingest` (staff JWT)
- Interactive docs: http://localhost:8000/docs

## Deploy (Railway)

1. Service **Root Directory** → `backend` (**required**)
2. Variables: see [../docs/handover/06-environment-variables.md](../docs/handover/06-environment-variables.md)
3. Deploy guide: [../docs/deployment/railway-deploy.md](../docs/deployment/railway-deploy.md)

Set `ALLOWED_ORIGINS` to your Vercel URL(s), e.g. `https://yourapp.vercel.app,http://localhost:5173`.

## Related docs

- [../docs/features/pdf-ingest-rag-pipeline.md](../docs/features/pdf-ingest-rag-pipeline.md)
- [../docs/deployment/fastapi-rag-railway-plan.md](../docs/deployment/fastapi-rag-railway-plan.md)
- [../docs/deployment/architecture-ai-backend.md](../docs/deployment/architecture-ai-backend.md)
